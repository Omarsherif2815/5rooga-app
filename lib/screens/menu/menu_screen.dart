import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../logic/money.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/venues_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/avatar_stack.dart';
import '../../widgets/dish_photo.dart';
import '../../widgets/flip_digits.dart';
import '../../widgets/receipt.dart';
import '../../widgets/live_outing.dart';

/// What [lines] (dish id → quantity) cost at [venue].
Money _linesTotal(Venue venue, Map<String, int> lines) => Money.sum([
  for (final e in lines.entries) venue.menuItem(e.key).price * e.value,
]);

/// Ordering from the venue's menu, with photos: tap a dish to add it for
/// yourself or to share with the table, then review and confirm.
///
/// Before the outing it is ordering ahead; once the place is booked
/// (`confirmed`) it is ordering at the table, and confirming adds the
/// dishes to the bill. Every change is kept as a cart draft
/// (`OutingsProvider.saveDraft`), so leaving the menu doesn't lose it.
class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // The outing id comes in as the route's arguments (see router.dart).
    final outingId = ModalRoute.of(context)!.settings.arguments! as String;
    // Built only while the outing is loaded (a spinner, or "no longer
    // available", otherwise).
    return LiveOuting(
      outingId: outingId,
      title: 'Menu',
      builder: (_) => _MenuPage(outingId: outingId),
    );
  }
}

class _MenuPage extends StatefulWidget {
  const _MenuPage({required this.outingId});

  final String outingId;

  @override
  State<_MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<_MenuPage> {
  late final Map<String, int> _own;
  late final Map<String, int> _shared;

  /// Shared dish id → the other people it is shared with. A shared dish
  /// missing here is for the whole table.
  late final Map<String, Set<String>> _sharedWith;
  final _sectionKeys = {for (final s in MenuSection.values) s: GlobalKey()};
  MenuSection? _selectedSection;

  String get _outingId => widget.outingId;

  @override
  void initState() {
    super.initState();
    // Start from the draft left last time, or else the order already saved.
    final outings = context.read<OutingsProvider>();
    final outing = outings.byId(_outingId);
    final me = outing.currentUserId;
    final draft = outings.loadDraft(_outingId);
    _own = {...?(draft?.own ?? outing.orders[me])};
    _shared = {...?(draft?.shared ?? outing.sharedOrders[me])};
    _sharedWith = {
      for (final e
          in (draft?.sharedWith ?? outing.sharedWith[me] ?? const {}).entries)
        e.key: {...e.value},
    };
    if (draft != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text("Your order from last time isn't confirmed yet."),
            ),
          );
      });
    }
  }

  /// Keeps the order as it is now, in case the user leaves the menu.
  void _saveDraft() => context.read<OutingsProvider>().saveDraft(
    _outingId,
    own: _own,
    shared: _shared,
    sharedWith: _sharedWith,
  );

  /// Ordering at the table: the place is booked, so the dishes go straight
  /// onto the bill.
  static bool _atTable(Outing outing) =>
      outing.status == OutingStatus.confirmed;

  /// The outing keeps the prices from when it was planned, but shows the
  /// venue's current photos, descriptions, labels and sold-out state.
  Venue _withLiveDetails(Venue planned) {
    final live = context
        .watch<VenuesProvider>()
        .venues
        .where((v) => v.id == planned.id)
        .firstOrNull;
    if (live == null) return planned;
    return planned.copyWith(
      menu: [
        for (final item in planned.menu)
          if (live.menu.where((m) => m.id == item.id).firstOrNull
              case final now?)
            item.copyWith(
              photoPath: now.photoPath,
              clearPhoto: now.photoPath == null,
              description: now.description,
              tags: now.tags,
              section: now.section,
              available: now.available,
            )
          else
            item.copyWith(available: false),
      ],
    );
  }

  int _count(Map<String, int> lines) => lines.values.fold(0, (a, b) => a + b);

  /// Adds [qty] to a line, up to `Outing.maxQuantity` (the most the
  /// database accepts). Returns false when not all of it fitted.
  /// A shared dish is shared with [group] (empty: the whole table).
  bool _add(
    String itemId,
    int qty, {
    required bool shared,
    Set<String> group = const {},
  }) {
    final lines = shared ? _shared : _own;
    final wanted = (lines[itemId] ?? 0) + qty;
    final kept = wanted > Outing.maxQuantity ? Outing.maxQuantity : wanted;
    setState(() {
      lines[itemId] = kept;
      if (shared && group.isEmpty) _sharedWith.remove(itemId);
      if (shared && group.isNotEmpty) _sharedWith[itemId] = {...group};
    });
    _saveDraft();
    return kept == wanted;
  }

  void _jumpTo(MenuSection section) {
    setState(() => _selectedSection = section);
    final target = _sectionKeys[section]?.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  /// How many people split the shared items: everyone going, as on the
  /// bill (`Outing.bill`).
  static int _sharers(Outing outing) {
    final going = outing.goingIds.length;
    return going < 1 ? 1 : going;
  }

  Future<void> _openDish(Outing outing, MenuItem item) async {
    final me = outing.currentUserId;
    final choice = await showModalBottomSheet<(int, bool, Set<String>)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      builder: (context) => _DishSheet(
        item: item,
        people: _sharers(outing),
        members: outing.goingMembers,
        others: [
          for (final m in outing.goingMembers)
            if (m.id != me) m,
        ],
        group: _sharedWith[item.id] ?? const {},
        mine: _own[item.id] ?? 0,
        shared: _shared[item.id] ?? 0,
      ),
    );
    if (choice == null || !mounted) return;
    final (qty, shared, group) = choice;
    final fitted = _add(item.id, qty, shared: shared, group: group);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            !fitted
                ? 'You can order up to ${Outing.maxQuantity} of '
                      '${item.name} ${shared ? 'to share' : 'for you'}.'
                : shared
                ? '${item.name} added to share.'
                : '${item.name} added for you.',
          ),
        ),
      );
  }

  Future<void> _review(Outing outing) async {
    final atTable = _atTable(outing);
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => _ReviewSheet(
          venue: outing.likelyVenue,
          heading: [
            outing.name,
            outing.likelyVenue.name,
            if (outing.date case final date?)
              '${Dates.short(date)} · ${Dates.time(date)}',
          ].join(' · '),
          // The deposit comes off later, so the estimate is before it.
          depositNote: outing.likelyVenue.needsDeposit && !atTable
              ? 'Before your ${outing.depositAmount.format()} deposit. '
              : '',
          sharers: (dishId) =>
              outing.sharersOf(outing.currentUserId, dishId, _sharedWith, true),
          sharedLabel: (dishId) =>
              outing.sharedLabel(outing.currentUserId, dishId, _sharedWith),
          own: _own,
          shared: _shared,
          othersPart: outing.sharedPartFromOthers(outing.currentUserId),
          onChange: (itemId, delta, {required bool shared}) {
            setState(() {
              final lines = shared ? _shared : _own;
              final next = (lines[itemId] ?? 0) + delta;
              if (next > Outing.maxQuantity) return;
              if (next <= 0) {
                lines.remove(itemId);
              } else {
                lines[itemId] = next;
              }
            });
            _saveDraft();
            setSheetState(() {});
          },
          confirmLabel: atTable ? 'Add to the bill' : 'Confirm my order',
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    context.read<OutingsProvider>().confirmMyOrder(
      _outingId,
      own: _own,
      shared: _shared,
      sharedWith: _sharedWith,
    );
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            atTable ? 'Added to the bill.' : 'Your order is saved.',
          ),
        ),
      );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final outing = context.watch<OutingsProvider>().byId(_outingId);
    final venue = _withLiveDetails(outing.likelyVenue);
    final me = outing.currentUserId;

    // What friends ordered, most popular first.
    final popularity = <String, List<String>>{};
    for (final m in outing.goingMembers) {
      if (m.id == me) continue;
      final lines = {...?outing.orders[m.id], ...?outing.sharedOrders[m.id]};
      for (final e in lines.entries) {
        if (e.value > 0) popularity.putIfAbsent(e.key, () => []).add(m.name);
      }
    }
    final popular =
        [
          for (final item in venue.menu)
            if (item.available && popularity.containsKey(item.id)) item,
        ]..sort(
          (a, b) =>
              popularity[b.id]!.length.compareTo(popularity[a.id]!.length),
        );

    final sections = [
      for (final s in MenuSection.values)
        if (venue.menu.any((m) => m.section == s)) s,
    ];
    final itemCount = _count(_own) + _count(_shared);
    final myPart =
        _linesTotal(outing.likelyVenue, _own) +
        Money.sum([
          for (final e in _shared.entries)
            Money(
              (outing.likelyVenue.menuItem(e.key).price * e.value).piastres ~/
                  outing.sharersOf(me, e.key, _sharedWith, true).length,
            ),
        ]);

    final md = context.matchDay;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${venue.name} menu'.toUpperCase(),
              semanticsLabel: '${venue.name} menu',
              style: context.amountStyle(24).copyWith(height: 1.1),
            ),
            Text(
              '${outing.name} · '
              '${_atTable(outing) ? 'add to the bill' : 'order ahead'}',
              style: context.text.bodyMedium?.copyWith(
                color: md.muted,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Row(
                children: [
                  for (final s in sections) ...[
                    _SectionChip(
                      section: s,
                      selected: _selectedSection == s,
                      onSelected: () => _jumpTo(s),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
          if (popular.isNotEmpty)
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    child: Text(
                      'Popular at your table',
                      style: context.text.titleMedium,
                    ),
                  ),
                  SizedBox(
                    height: 188,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: popular.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, i) => _PopularCard(
                        item: popular[i],
                        orderedBy: popularity[popular[i].id]!,
                        onTap: () => _openDish(outing, popular[i]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (final s in sections) ...[
            SliverToBoxAdapter(
              key: _sectionKeys[s],
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                child: Semantics(
                  header: true,
                  child: Text(
                    s.label.toUpperCase(),
                    semanticsLabel: s.label,
                    style: context.overline().copyWith(fontSize: 13),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (i, item)
                          in venue.menu
                              .where((m) => m.section == s)
                              .indexed) ...[
                        if (i > 0) Divider(color: md.line),
                        _DishRow(
                          item: item,
                          mine: _own[item.id] ?? 0,
                          shared: _shared[item.id] ?? 0,
                          onTap: item.available
                              ? () => _openDish(outing, item)
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
      bottomNavigationBar: _OrderBar(
        itemCount: itemCount,
        myPart: myPart,
        onReview: () => _review(outing),
      ),
    );
  }
}

/// A menu section filter chip: navy with amber text when selected.
class _SectionChip extends StatelessWidget {
  const _SectionChip({
    required this.section,
    required this.selected,
    required this.onSelected,
  });

  final MenuSection section;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return ChoiceChip(
      label: Text(section.label.toUpperCase(), semanticsLabel: section.label),
      labelStyle: context
          .amountStyle(
            14,
            color: selected ? md.amber : context.colors.onSurface,
            weight: FontWeight.w600,
          )
          .copyWith(letterSpacing: 14 * .06),
      selected: selected,
      showCheckmark: false,
      backgroundColor: context.colors.surfaceContainerLowest,
      selectedColor: md.scoreboard,
      side: BorderSide(color: selected ? md.scoreboard : md.line, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onSelected: (_) => onSelected(),
    );
  }
}

/// A big card for a dish friends ordered.
class _PopularCard extends StatelessWidget {
  const _PopularCard({
    required this.item,
    required this.orderedBy,
    required this.onTap,
  });

  final MenuItem item;
  final List<String> orderedBy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DishPhoto(item: item, height: 104, width: 160, radius: 0),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(item.price.format(), style: context.amountStyle(15)),
                    Text(
                      orderedBy.join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium?.copyWith(
                        color: context.matchDay.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dish's label with its icon, e.g. a leaf for "Vegetarian".
class _Tag extends StatelessWidget {
  const _Tag(this.tag);

  final DishTag tag;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final (IconData icon, Color color) = switch (tag) {
      DishTag.vegetarian => (Icons.eco_outlined, md.ok),
      DishTag.spicy => (Icons.local_fire_department_outlined, md.warn),
      DishTag.goodToShare => (Icons.group_outlined, md.muted),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 3),
        Text(
          tag.label,
          style: context.text.bodyMedium?.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: color,
          ),
        ),
      ],
    );
  }
}

/// One dish in a section list: photo, name, description, labels, price,
/// and what's already in your order (or an add button).
class _DishRow extends StatelessWidget {
  const _DishRow({
    required this.item,
    required this.mine,
    required this.shared,
    required this.onTap,
  });

  final MenuItem item;
  final int mine;
  final int shared;

  /// Null when the dish is sold out.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final onTap = this.onTap;
    final inOrder = [
      if (mine > 0) '$mine for you',
      if (shared > 0) '$shared shared',
    ].join(' · ');

    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Opacity(
          opacity: item.available ? 1 : .7,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                DishPhoto(item: item, width: 64, height: 64),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name.toUpperCase(),
                        semanticsLabel: item.name,
                        style: context.amountStyle(18).copyWith(height: 1.05),
                      ),
                      if (item.description.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyMedium?.copyWith(
                            color: md.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 2,
                              children: [
                                if (!item.available)
                                  const _SoldOutChip()
                                else if (inOrder.isNotEmpty)
                                  _InOrderChip(inOrder)
                                else
                                  for (final t in item.tags) _Tag(t),
                              ],
                            ),
                          ),
                          Text(
                            item.price.format(),
                            style: context.amountStyle(
                              18,
                              color: item.available ? null : md.muted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 12),
                  IconButton.outlined(
                    tooltip: 'Add ${item.name}',
                    onPressed: onTap,
                    color: context.colors.primary,
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      side: BorderSide(
                        color: context.colors.outline,
                        width: 1.5,
                      ),
                    ),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Sold out today", never colour alone: icon and words.
class _SoldOutChip extends StatelessWidget {
  const _SoldOutChip();

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return _SmallChip(
      icon: Icons.block,
      text: 'Sold out today',
      background: md.fill,
      foreground: md.muted,
    );
  }
}

/// What of this dish is already in your order, e.g. "1 for you".
class _InOrderChip extends StatelessWidget {
  const _InOrderChip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return _SmallChip(
      icon: Icons.check,
      text: text,
      background: context.colors.primaryContainer,
      foreground: context.colors.onPrimaryContainer,
    );
  }
}

class _SmallChip extends StatelessWidget {
  const _SmallChip({
    required this.icon,
    required this.text,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsetsDirectional.only(start: 6, end: 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 4),
          Text(
            text,
            style: context
                .amountStyle(13, color: foreground, weight: FontWeight.w600)
                .copyWith(letterSpacing: 13 * .04, height: 1),
          ),
        ],
      ),
    );
  }
}

/// The navy bar at the bottom: your part so far, and a way to review it.
class _OrderBar extends StatelessWidget {
  const _OrderBar({
    required this.itemCount,
    required this.myPart,
    required this.onReview,
  });

  final int itemCount;
  final Money myPart;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final muted = context.amountStyle(18, color: md.scoreboardMuted);
    return ColoredBox(
      color: md.scoreboard,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: itemCount == 0
                ? SizedBox(
                    key: const ValueKey('empty'),
                    height: 52,
                    child: Center(
                      child: Text(
                        'Tap a dish to add it to your order.',
                        style: context.text.bodyMedium?.copyWith(
                          color: md.scoreboardMuted,
                        ),
                      ),
                    ),
                  )
                : Row(
                    key: const ValueKey('bar'),
                    children: [
                      Expanded(
                        child: Semantics(
                          label:
                              '$itemCount ${itemCount == 1 ? 'item' : 'items'}'
                              ' · ${myPart.format()}',
                          container: true,
                          child: ExcludeSemantics(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'YOUR PART · BEFORE SERVICE & VAT',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.overline(
                                    color: md.scoreboardMuted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Text('≈ ', style: muted),
                                    FlipDigits(
                                      myPart.formatNumber(),
                                      size: FlipSize.s,
                                      unit: 'EGP',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: md.amber,
                          foregroundColor: MatchDayColors.ink,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                        ),
                        onPressed: onReview,
                        child: const Text('Review'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// −, the number, + on a navy pill (amber number).
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.label,
    required this.onMinus,
    required this.onPlus,
    this.minusTooltip = 'One less',
    this.plusTooltip = 'One more',
  });

  final int value;

  /// What screen readers say for the number, e.g. "2 Mixed grill".
  final String label;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final String minusTooltip;
  final String plusTooltip;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: md.scoreboard,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: minusTooltip,
            color: md.onScoreboard,
            disabledColor: md.scoreboardMuted.withValues(alpha: .5),
            onPressed: onMinus,
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 22,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              semanticsLabel: label,
              style: context.amountStyle(18, color: md.amber),
            ),
          ),
          IconButton(
            tooltip: plusTooltip,
            color: md.onScoreboard,
            disabledColor: md.scoreboardMuted.withValues(alpha: .5),
            onPressed: onPlus,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}

/// Dish details: photo, description, labels, for me or to share, how
/// many.
class _DishSheet extends StatefulWidget {
  const _DishSheet({
    required this.item,
    required this.people,
    required this.members,
    required this.others,
    required this.group,
    required this.mine,
    required this.shared,
  });

  final MenuItem item;

  /// Everyone going (the whole table).
  final int people;
  final List<Member> members;

  /// The others going, who can be picked to share with.
  final List<Member> others;

  /// Who this dish is already shared with (empty: the whole table).
  final Set<String> group;
  final int mine;
  final int shared;

  @override
  State<_DishSheet> createState() => _DishSheetState();
}

class _DishSheetState extends State<_DishSheet> {
  var _qty = 1;
  var _toShare = false;

  /// The people picked to share with; empty means the whole table.
  late final Set<String> _with = {...widget.group};

  /// How many split it: the people picked plus you, or everyone.
  int get _ways => _with.isEmpty ? widget.people : _with.length + 1;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final item = widget.item;
    final already = [
      if (widget.mine > 0) '${widget.mine} for you',
      if (widget.shared > 0) '${widget.shared} shared',
    ].join(' and ');
    final each = Money((item.price * _qty).piastres ~/ _ways).piastres;
    // Whole pounds, rounded, as an estimate.
    final eachPounds = Money.egp((each + 50) ~/ 100);
    final muted = context.text.bodyMedium?.copyWith(color: md.muted);

    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      children: [
        Stack(
          children: [
            DishPhoto(
              item: item,
              height: 180,
              width: double.infinity,
              radius: 0,
            ),
            PositionedDirectional(
              top: 12,
              end: 12,
              child: IconButton.filled(
                tooltip: 'Close',
                style: IconButton.styleFrom(
                  backgroundColor: md.paper.withValues(alpha: .92),
                  foregroundColor: MatchDayColors.ink,
                ),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      item.name.toUpperCase(),
                      semanticsLabel: item.name,
                      style: context.amountStyle(30).copyWith(height: 1),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    item.price.formatNumber(),
                    semanticsLabel: item.price.format(),
                    style: context.amountStyle(34).copyWith(height: 1),
                  ),
                ],
              ),
              if (item.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(item.description, style: muted),
              ],
              if (item.tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final t in item.tags)
                      Chip(
                        label: Text(t.label),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  selectedBackgroundColor: md.scoreboard,
                  selectedForegroundColor: md.amber,
                  textStyle: context
                      .amountStyle(14, weight: FontWeight.w600)
                      .copyWith(letterSpacing: 14 * .06),
                ),
                segments: const [
                  ButtonSegment(value: false, label: Text('For me')),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.group_outlined),
                    label: Text('Share'),
                  ),
                ],
                selected: {_toShare},
                onSelectionChanged: (s) => setState(() => _toShare = s.first),
              ),
              if (_toShare) ...[
                const SizedBox(height: 12),
                Text('Share with', style: context.text.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    FilterChip(
                      label: const Text('Everyone'),
                      selected: _with.isEmpty,
                      onSelected: (_) => setState(_with.clear),
                    ),
                    for (final m in widget.others)
                      FilterChip(
                        label: Text(m.name),
                        selected: _with.contains(m.id),
                        onSelected: (on) => setState(() {
                          if (on) {
                            _with.add(m.id);
                          } else {
                            _with.remove(m.id);
                          }
                          // Everyone picked is the whole table.
                          if (_with.length == widget.others.length) {
                            _with.clear();
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        AvatarStack(
                          members: _with.isEmpty
                              ? widget.members
                              : [
                                  for (final m in widget.members)
                                    if (_with.contains(m.id) ||
                                        !widget.others.contains(m))
                                      m,
                                ],
                          size: 30,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Split $_ways ways',
                            style: context.text.bodyMedium,
                          ),
                        ),
                        Text(
                          '≈ ${eachPounds.format()} each',
                          style: context.amountStyle(16),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${_with.isEmpty ? 'Split equally between all ${widget.people} people' : 'Split equally between you and the people you picked'}'
                  ' once they accept. Until someone accepts, you pay '
                  'their part.',
                  style: muted?.copyWith(fontSize: 12),
                ),
              ],
              if (already.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Already in your order: $already.',
                  style: muted?.copyWith(fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  _Stepper(
                    value: _qty,
                    label: '$_qty ${item.name}',
                    onMinus: _qty > 1 ? () => setState(() => _qty--) : null,
                    onPlus: _qty < Outing.maxQuantity
                        ? () => setState(() => _qty++)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, (
                        _qty,
                        _toShare,
                        _toShare ? {..._with} : <String>{},
                      )),
                      child: Text(
                        !_toShare
                            ? 'Add for me'
                            : _with.isEmpty
                            ? 'Add to the table'
                            : 'Add to share',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Your order before confirming: change amounts, see an estimate on a
/// receipt.
class _ReviewSheet extends StatelessWidget {
  const _ReviewSheet({
    required this.venue,
    required this.heading,
    required this.depositNote,
    required this.sharers,
    required this.sharedLabel,
    required this.own,
    required this.shared,
    this.othersPart = Money.zero,
    required this.onChange,
    required this.confirmLabel,
  });

  /// "Confirm my order", or "Add to the bill" at the table.
  final String confirmLabel;
  final Venue venue;

  /// "Friday dinner · Café Nile · Thu 12 Nov · 8:00 PM".
  final String heading;

  /// "Before your 200 EGP deposit. ", or empty.
  final String depositNote;

  /// Who splits one of your shared dishes (you included).
  final List<String> Function(String dishId) sharers;

  /// "Shared with Sara, Ali", or "Shared" for the whole table.
  final String Function(String dishId) sharedLabel;
  final Map<String, int> own;
  final Map<String, int> shared;

  /// Your part of the shared dishes the others added for you too.
  final Money othersPart;
  final void Function(String itemId, int delta, {required bool shared})
  onChange;

  /// Whole pounds, rounded, from piastres.
  static Money _pounds(int piastres) => Money.egp((piastres + 50) ~/ 100);

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final ownTotal = _linesTotal(venue, own);
    Money partOf(String dishId, int qty) => Money(
      (venue.menuItem(dishId).price * qty).piastres ~/ sharers(dishId).length,
    );
    final sharedPart =
        Money.sum([for (final e in shared.entries) partOf(e.key, e.value)]) +
        othersPart;
    final items = (ownTotal + sharedPart).piastres;
    // Service 12% on the items, then VAT 14% on items + service.
    final service = items * 12 ~/ 100;
    final vat = (items + service) * 14 ~/ 100;
    final withTax = items * 112 * 114 ~/ 10000;
    final estimate = _pounds(withTax);
    final empty = own.isEmpty && shared.isEmpty;

    List<Widget> lines(Map<String, int> map, {required bool isShared}) => [
      for (final e in map.entries)
        if (e.value > 0)
          _ReviewLine(
            item: venue.menuItem(e.key),
            qty: e.value,
            detail: isShared
                ? '${sharedLabel(e.key)} · '
                      '${(venue.menuItem(e.key).price * e.value).formatNumber()}'
                      ' ÷ ${sharers(e.key).length}'
                : 'Just you',
            amount: isShared
                ? partOf(e.key, e.value)
                : venue.menuItem(e.key).price * e.value,
            onMinus: () => onChange(e.key, -1, shared: isShared),
            onPlus: e.value < Outing.maxQuantity
                ? () => onChange(e.key, 1, shared: isShared)
                : null,
          ),
    ];
    final rows = [
      ...lines(own, isShared: false),
      ...lines(shared, isShared: true),
    ];

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Semantics(
          header: true,
          child: Text(
            'YOUR ORDER',
            semanticsLabel: 'Your order',
            style: context.amountStyle(30).copyWith(height: 1),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          heading.toUpperCase(),
          semanticsLabel: heading,
          style: context.overline(),
        ),
        const SizedBox(height: 14),
        if (empty)
          Text(
            'Nothing yet. Close this and tap a dish to add it.',
            style: context.text.bodyMedium,
          )
        else
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) Divider(color: md.line),
                    rows[i],
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 14),
        Receipt(
          lines: [
            ReceiptLine('Your dishes', ownTotal.format()),
            if (shared.isNotEmpty)
              ReceiptLine('Your part of shared dishes', sharedPart.format()),
            ReceiptLine('Service 12%', '≈ ${_pounds(service).format()}'),
            ReceiptLine('VAT 14%', '≈ ${_pounds(vat).format()}'),
          ],
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Divider(color: Receipt.ink.withValues(alpha: .15)),
            ),
            MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'About, with service and VAT',
                      style: context.text.bodyLarge?.copyWith(
                        color: Receipt.ink,
                      ),
                    ),
                  ),
                  Text(
                    '≈ ${estimate.format()}',
                    style: context.amountStyle(28, color: Receipt.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${depositNote}The exact split comes when the bill closes.',
              style: context.text.bodyMedium?.copyWith(
                fontSize: 12,
                color: Receipt.ink.withValues(alpha: .75),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: empty ? null : () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => Navigator.pop(context),
          child: const Text('Add more dishes'),
        ),
      ],
    );
  }
}

class _ReviewLine extends StatelessWidget {
  const _ReviewLine({
    required this.item,
    required this.qty,
    required this.detail,
    required this.amount,
    required this.onMinus,
    required this.onPlus,
  });

  final MenuItem item;
  final int qty;

  /// "Just you", or "Shared · 240 ÷ 4".
  final String detail;

  /// Your part of this line.
  final Money amount;
  final VoidCallback onMinus;

  /// Null when the line is at `Outing.maxQuantity`.
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: context.text.bodyLarge),
                Text(
                  '$detail · ${amount.format()}',
                  style: context.text.bodyMedium?.copyWith(
                    color: context.matchDay.muted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _Stepper(
            value: qty,
            label: '$qty ${item.name}',
            minusTooltip: 'Remove one ${item.name}',
            plusTooltip: 'Add one ${item.name}',
            onMinus: onMinus,
            onPlus: onPlus,
          ),
        ],
      ),
    );
  }
}

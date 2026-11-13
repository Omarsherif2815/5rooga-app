import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../logic/money.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/venues_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/dish_photo.dart';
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
  bool _add(String itemId, int qty, {required bool shared}) {
    final lines = shared ? _shared : _own;
    final wanted = (lines[itemId] ?? 0) + qty;
    final kept = wanted > Outing.maxQuantity ? Outing.maxQuantity : wanted;
    setState(() => lines[itemId] = kept);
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
    final choice = await showModalBottomSheet<(int, bool)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => _DishSheet(
        item: item,
        people: _sharers(outing),
        mine: _own[item.id] ?? 0,
        shared: _shared[item.id] ?? 0,
      ),
    );
    if (choice == null || !mounted) return;
    final (qty, shared) = choice;
    final fitted = _add(item.id, qty, shared: shared);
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
          people: _sharers(outing),
          own: _own,
          shared: _shared,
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
        Money(
          _linesTotal(outing.likelyVenue, _shared).piastres ~/ _sharers(outing),
        );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(venue.name),
            Text(
              '${outing.name} · '
              '${_atTable(outing) ? 'add to the bill' : 'order ahead'}',
              style: context.text.bodySmall,
            ),
          ],
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.sm,
                AppSpacing.screen,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  for (final s in sections) ...[
                    ChoiceChip(
                      avatar: Icon(sectionIcon(s), size: 18),
                      label: Text(s.label),
                      selected: _selectedSection == s,
                      showCheckmark: false,
                      onSelected: (_) => _jumpTo(s),
                    ),
                    const SizedBox(width: AppSpacing.sm),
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
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screen,
                      AppSpacing.sm,
                      AppSpacing.screen,
                      AppSpacing.sm,
                    ),
                    child: Text(
                      'Popular at your table',
                      style: context.text.titleMedium,
                    ),
                  ),
                  SizedBox(
                    height: 188,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.screen,
                      ),
                      itemCount: popular.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(width: AppSpacing.md),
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
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.xl,
                  AppSpacing.screen,
                  AppSpacing.sm,
                ),
                child: Text(s.label, style: context.text.titleMedium),
              ),
            ),
            SliverList.list(
              children: [
                for (final item in venue.menu.where((m) => m.section == s))
                  _DishRow(
                    item: item,
                    mine: _own[item.id] ?? 0,
                    shared: _shared[item.id] ?? 0,
                    onTap: item.available
                        ? () => _openDish(outing, item)
                        : null,
                  ),
              ],
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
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
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DishPhoto(item: item, height: 104, width: 160, radius: 0),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyLarge,
                    ),
                    AmountText(item.price, size: 13),
                    const SizedBox(height: 2),
                    Text(
                      orderedBy.join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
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

/// One dish in a section list.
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
    final inOrder = [
      if (mine > 0) '$mine for you',
      if (shared > 0) '$shared shared',
    ].join(' · ');
    final details = [for (final t in item.tags) t.label].join(' · ');

    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screen,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DishPhoto(item: item, width: 84, height: 84),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: context.text.bodyLarge),
                    if (item.description.isNotEmpty)
                      Text(
                        item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        style: context.text.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        AmountText(item.price),
                        const Spacer(),
                        if (!item.available)
                          Text(
                            'Sold out today',
                            style: context.text.bodySmall?.copyWith(
                              color: context.appColors.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else if (inOrder.isNotEmpty)
                          Text(
                            inOrder,
                            style: context.text.bodySmall?.copyWith(
                              color: context.colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else
                          Icon(
                            Icons.add_circle_outline,
                            color: context.colors.primary,
                          ),
                      ],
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

/// The bar at the bottom: what's in your order, and a way to review it.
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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: itemCount == 0
                ? SizedBox(
                    key: const ValueKey('empty'),
                    height: AppSizes.buttonHeight,
                    child: Center(
                      child: Text(
                        'Tap a dish to add it to your order.',
                        style: context.text.bodyMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : FilledButton(
                    key: const ValueKey('bar'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                    ),
                    onPressed: onReview,
                    child: Row(
                      children: [
                        Text(
                          '$itemCount ${itemCount == 1 ? 'item' : 'items'} · '
                          '${myPart.format()}',
                        ),
                        const Spacer(),
                        const Text('Review order'),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Dish details: photo, description, labels, how many, and who it's for.
class _DishSheet extends StatefulWidget {
  const _DishSheet({
    required this.item,
    required this.people,
    required this.mine,
    required this.shared,
  });

  final MenuItem item;
  final int people;
  final int mine;
  final int shared;

  @override
  State<_DishSheet> createState() => _DishSheetState();
}

class _DishSheetState extends State<_DishSheet> {
  var _qty = 1;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final already = [
      if (widget.mine > 0) '${widget.mine} for you',
      if (widget.shared > 0) '${widget.shared} shared',
    ].join(' and ');

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        AppSpacing.xl,
      ),
      children: [
        DishPhoto(
          item: item,
          height: 200,
          width: double.infinity,
          radius: AppRadius.card,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(item.name, style: context.text.headlineSmall),
        if (item.description.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            item.description,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
        if (item.tags.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final t in item.tags)
                Chip(
                  label: Text(t.label),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            AmountText(item.price, size: 20),
            const Spacer(),
            IconButton(
              tooltip: 'One less',
              onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            SizedBox(
              width: 32,
              child: Text(
                '$_qty',
                textAlign: TextAlign.center,
                semanticsLabel: '$_qty ${item.name}',
                style: context.amountStyle(18),
              ),
            ),
            IconButton(
              tooltip: 'One more',
              onPressed: _qty < Outing.maxQuantity
                  ? () => setState(() => _qty++)
                  : null,
              icon: Icon(
                Icons.add_circle,
                color: _qty < Outing.maxQuantity
                    ? context.colors.primary
                    : null,
              ),
            ),
          ],
        ),
        if (already.isNotEmpty)
          Text(
            'Already in your order: $already.',
            style: context.text.bodySmall,
          ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
          ),
          onPressed: () => Navigator.pop(context, (_qty, false)),
          child: const Text('Add for me'),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
          ),
          onPressed: () => Navigator.pop(context, (_qty, true)),
          child: const Text('Share with the table'),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Shared dishes are split equally between all '
          '${widget.people} people.',
          textAlign: TextAlign.center,
          style: context.text.bodySmall,
        ),
      ],
    );
  }
}

/// Your order before confirming: change amounts, see an estimate.
class _ReviewSheet extends StatelessWidget {
  const _ReviewSheet({
    required this.venue,
    required this.people,
    required this.own,
    required this.shared,
    required this.onChange,
    required this.confirmLabel,
  });

  /// "Confirm my order", or "Add to the bill" at the table.
  final String confirmLabel;
  final Venue venue;
  final int people;
  final Map<String, int> own;
  final Map<String, int> shared;
  final void Function(String itemId, int delta, {required bool shared})
  onChange;

  @override
  Widget build(BuildContext context) {
    final ownTotal = _linesTotal(venue, own);
    final sharedPart = Money(_linesTotal(venue, shared).piastres ~/ people);
    // Service 12% on the items, then VAT 14% on items + service.
    final withTax = (ownTotal + sharedPart).piastres * 112 * 114 ~/ 10000;
    final estimate = Money.egp((withTax + 50) ~/ 100);
    final empty = own.isEmpty && shared.isEmpty;

    Widget lines(Map<String, int> map, {required bool isShared}) => Column(
      children: [
        for (final e in map.entries)
          if (e.value > 0)
            _ReviewLine(
              item: venue.menuItem(e.key),
              qty: e.value,
              onMinus: () => onChange(e.key, -1, shared: isShared),
              onPlus: e.value < Outing.maxQuantity
                  ? () => onChange(e.key, 1, shared: isShared)
                  : null,
            ),
      ],
    );

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        AppSpacing.xl,
      ),
      children: [
        Text('Your order', style: context.text.titleLarge),
        const SizedBox(height: AppSpacing.md),
        if (own.values.any((q) => q > 0)) ...[
          Text('For you'.toUpperCase(), style: context.text.labelSmall),
          lines(own, isShared: false),
        ],
        if (shared.values.any((q) => q > 0)) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'To share · split $people ways'.toUpperCase(),
            style: context.text.labelSmall,
          ),
          lines(shared, isShared: true),
        ],
        if (empty)
          Text(
            'Nothing yet. Close this and tap a dish to add it.',
            style: context.text.bodyMedium,
          ),
        const Divider(height: AppSpacing.xl),
        _Total(label: 'Your items', amount: ownTotal),
        if (shared.isNotEmpty)
          _Total(label: 'Your part of shared items', amount: sharedPart),
        _Total(
          label: 'About, with service and VAT',
          amount: estimate,
          prefix: '≈ ',
          strong: true,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'The exact amount is on the bill, rounded to whole pounds.',
          style: context.text.bodySmall,
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
          ),
          onPressed: empty ? null : () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}

class _ReviewLine extends StatelessWidget {
  const _ReviewLine({
    required this.item,
    required this.qty,
    required this.onMinus,
    required this.onPlus,
  });

  final MenuItem item;
  final int qty;
  final VoidCallback onMinus;

  /// Null when the line is at `Outing.maxQuantity`.
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        DishPhoto(item: item, width: 40, height: 40, radius: AppRadius.small),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.name, style: context.text.bodyLarge),
              AmountText(
                item.price * qty,
                size: 13,
                color: context.colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Remove one ${item.name}',
          onPressed: onMinus,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 24,
          child: Text(
            '$qty',
            textAlign: TextAlign.center,
            style: context.amountStyle(16),
          ),
        ),
        IconButton(
          tooltip: 'Add one ${item.name}',
          onPressed: onPlus,
          icon: Icon(
            Icons.add_circle,
            color: onPlus == null ? null : context.colors.primary,
          ),
        ),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({
    required this.label,
    required this.amount,
    this.prefix = '',
    this.strong = false,
  });

  final String label;
  final Money amount;
  final String prefix;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: strong
                    ? context.text.bodyLarge
                    : context.text.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
              ),
            ),
            Text(
              '$prefix${amount.format()}',
              style: context.amountStyle(
                strong ? 17 : 15,
                color: strong ? context.colors.primary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

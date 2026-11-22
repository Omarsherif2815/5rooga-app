import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../logic/hours.dart';
import '../../models/models.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_theme.dart';
import '../../widgets/scoreboard_panel.dart';
import '../../widgets/venue_icon.dart';
import 'explore_screen.dart';

/// One place in detail: a cover with its name and whether it's open, the
/// "match facts" (today's hours, what to pay before booking, the average
/// dish, the menu size), how booking works, the week's hours and the menu
/// by section, with "Plan an outing here" at the bottom.
///
/// The venue id comes as the route's arguments (String). An id that isn't
/// among the venues shows a "not found" message; while the first load is
/// still running it shows a spinner instead.
class VenueScreen extends StatelessWidget {
  const VenueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final id = ModalRoute.of(context)?.settings.arguments as String?;
    final provider = context.watch<VenuesProvider>();
    final venue = id == null ? null : provider.tryById(id);

    if (venue == null) {
      final firstLoad =
          provider.loadError == null && (provider.loading || !provider.loaded);
      return Scaffold(
        appBar: AppBar(title: const Text('Place')),
        body: firstLoad ? const _Loading() : const _NotFound(),
      );
    }

    final km = provider.distanceKm(venue);
    final sections = [
      for (final s in MenuSection.values)
        if (venue.menu.any((m) => m.section == s)) s,
    ];

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Cover(venue: venue, km: km),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MatchFacts(venue: venue),
                const SizedBox(height: 16),
                _Overline('How booking works'),
                _RulesGroup(venue: venue),
                if (venue.hours != null) ...[
                  const SizedBox(height: 16),
                  _Overline('Working hours'),
                  _HoursGroup(venue: venue),
                ],
                const SizedBox(height: 16),
                _Overline('From the menu'),
                if (sections.isEmpty)
                  Text(
                    'This place has no menu in the app.',
                    style: context.text.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                for (final s in sections) ...[
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      top: 8,
                      bottom: 6,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(s.label, style: context.text.titleMedium),
                    ),
                  ),
                  _Group(
                    children: [
                      for (final item in venue.menu.where(
                        (m) => m.section == s,
                      ))
                        _DishRow(item: item),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () => Navigator.pushNamed(
              context,
              Routes.newOuting,
              arguments: venue.id,
            ),
            child: Text(
              'Plan an outing here',
              semanticsLabel: 'Plan an outing at ${venue.name}',
            ),
          ),
        ),
      ),
    );
  }
}

/// The 250 dp cover: the photo (or a plain placeholder), a dark shade, the
/// back button, and on top of it whether it's open, the name in big caps
/// and what/where it is.
class _Cover extends StatelessWidget {
  const _Cover({required this.venue, this.km});

  // Fixed colours from the design: white text on the shaded photo, the
  // "Open now" chip, the placeholder gradients and the light back button.
  static const _white = Color(0xFFFFFFFF);
  static const _openBg = Color(0xFF7FD3A3);
  static const _openFg = Color(0xFF0B1A12);
  static const _closedBg = Color(0xFFF2A094);
  static const _shade = Color(0xFF0A0F14);

  final Venue venue;
  final double? km;

  @override
  Widget build(BuildContext context) {
    final photo = venue.photoUrl;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final km = this.km;
    final open = venue.hours == null ? null : venue.isOpen(DateTime.now());
    final top = MediaQuery.paddingOf(context).top;

    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: dark
              ? const [Color(0xFF25313C), Color(0xFF1D2730)]
              : const [Color(0xFFD6D1C7), Color(0xFFC8C1B4)],
        ),
      ),
      child: Align(
        alignment: const Alignment(0, -.3),
        child: Icon(
          venueIcon(venue.kind),
          size: 56,
          color: context.colors.onSurfaceVariant,
        ),
      ),
    );

    return SizedBox(
      height: 250 + top,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: photo != null && photo.startsWith('https://')
                ? Image.network(
                    photo,
                    fit: BoxFit.cover,
                    // The placeholder when it can't be loaded (e.g. offline).
                    errorBuilder: (context, error, stack) => placeholder,
                  )
                : placeholder,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [.35, 1],
                colors: [
                  _shade.withValues(alpha: 0),
                  _shade.withValues(alpha: .78),
                ],
              ),
            ),
          ),
          PositionedDirectional(
            top: top + 10,
            start: 10,
            child: IconButton(
              tooltip: 'Back',
              style: IconButton.styleFrom(
                backgroundColor: _white.withValues(alpha: .92),
                foregroundColor: MatchDayColors.ink,
                minimumSize: const Size(48, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const BackButtonIcon(),
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
          PositionedDirectional(
            start: 20,
            end: 20,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (open != null)
                  Container(
                    height: 26,
                    padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 9, 0),
                    decoration: BoxDecoration(
                      color: open ? _openBg : _closedBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule,
                          size: 16,
                          color: open ? _openFg : MatchDayColors.ink,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          open ? 'OPEN NOW' : 'CLOSED',
                          semanticsLabel: open ? 'Open now' : 'Closed',
                          style: context
                              .amountStyle(
                                13,
                                weight: FontWeight.w600,
                                color: open ? _openFg : MatchDayColors.ink,
                              )
                              .copyWith(letterSpacing: .8),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                Semantics(
                  header: true,
                  child: Text(
                    venue.name.toUpperCase(),
                    semanticsLabel: venue.name,
                    style: context
                        .amountStyle(50, color: _white)
                        .copyWith(height: .92),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${venue.kind.label} · ${venue.area}'
                  ' · ${priceLabels[venue.priceLevel]}',
                  style: context.text.bodyMedium?.copyWith(
                    color: _white.withValues(alpha: .9),
                  ),
                ),
                if (km != null)
                  Text(
                    '${formatKm(km)} away',
                    style: context.text.bodyMedium?.copyWith(
                      color: _white.withValues(alpha: .9),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Match facts": today's hours, what to pay before booking, the average
/// dish and the menu size, on a navy board in a 2 × 2 grid.
class _MatchFacts extends StatelessWidget {
  const _MatchFacts({required this.venue});

  final Venue venue;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final now = DateTime.now();
    final hours = venue.hours;
    final today = hours?[dayKey(now)];
    final average = averageDish(venue);
    final count = venue.menu.length;

    final (beforeValue, beforeNote) = venue.needsDeposit
        ? (venue.deposit.format(), 'deposit per person')
        : venue.paysInFull
        ? ('Full', 'your pre-order share')
        : ('Nothing', 'pay at the venue');

    final facts = [
      _Fact(
        'Today',
        hours == null
            ? 'Not set'
            : today == null
            ? 'Closed'
            : '${shortTime(today.open)} – ${shortTime(today.close)}',
      ),
      _Fact(
        'Before booking',
        beforeValue,
        note: beforeNote,
        amber: venue.paysBefore,
      ),
      _Fact('Average', average == null ? '—' : '≈ ${average.format()}'),
      _Fact('Menu', count == 0 ? 'No menu' : '$count dishes'),
    ];

    Widget cell(int i) => Expanded(
      child: Container(
        decoration: BoxDecoration(
          border: BorderDirectional(
            end: i.isEven
                ? BorderSide(color: md.onScoreboard.withValues(alpha: .1))
                : BorderSide.none,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: facts[i],
      ),
    );

    return ScoreboardPanel(
      label: 'Match facts',
      value: venue.area,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [cell(0), cell(1)],
          ),
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [cell(2), cell(3)],
          ),
        ),
      ],
    );
  }
}

/// One fact on the [_MatchFacts] board: a caps label and a big value.
class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, {this.note, this.amber = false});

  final String label;
  final String value;
  final String? note;
  final bool amber;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final note = this.note;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            semanticsLabel: label,
            style: context.overline(color: md.scoreboardMuted),
          ),
          const SizedBox(height: 2),
          Text(
            value.toUpperCase(),
            semanticsLabel: value,
            style: context.amountStyle(
              20,
              color: amber ? md.amber : md.onScoreboard,
            ),
          ),
          if (note != null)
            Text(
              note,
              style: context.text.bodySmall?.copyWith(
                color: md.scoreboardMuted,
                fontSize: 12,
              ),
            ),
        ],
      ),
    );
  }
}

/// A caps section label ("FROM THE MENU").
class _Overline extends StatelessWidget {
  const _Overline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          semanticsLabel: text,
          style: context.overline(),
        ),
      ),
    );
  }
}

/// A white group card with 1 dp lines between its rows (the design's
/// .group / .row).
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const Divider(),
            child,
          ],
        ],
      ),
    );
  }
}

/// The working hours for each day.
class _HoursGroup extends StatelessWidget {
  const _HoursGroup({required this.venue});

  final Venue venue;

  @override
  Widget build(BuildContext context) {
    final secondary = context.text.bodyLarge?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return _Group(
      children: [
        for (final (i, day) in weekdayKeys.indexed)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Row(
              children: [
                Expanded(child: Text(Dates.weekdays[i], style: secondary)),
                Text(
                  venue.hours![day]?.label ?? 'Closed',
                  style: context.amountStyle(17, weight: FontWeight.w600),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// How booking works at this place: ordering ahead, the deposit, prices.
class _RulesGroup extends StatelessWidget {
  const _RulesGroup({required this.venue});

  final Venue venue;

  @override
  Widget build(BuildContext context) {
    final prices = [for (final m in venue.menu) m.price]
      ..sort((a, b) => a.compareTo(b));
    final rules = <(IconData, String)>[
      venue.needsPreorder
          ? (Icons.receipt_long_outlined, 'Everyone orders ahead in the app')
          : (Icons.storefront_outlined, 'Order when you get there'),
      (
        Icons.account_balance_wallet_outlined,
        venue.needsDeposit
            ? 'Deposit ${venue.deposit.format()} per person to book'
            : venue.paysInFull
            ? 'Pay in full before: everyone pays their pre-order share'
            : 'Pay at the venue',
      ),
      if (prices.isNotEmpty)
        (
          Icons.restaurant_menu_outlined,
          prices.first == prices.last
              ? 'Menu ${prices.first.format()}'
              : 'Menu from ${prices.first.format()} to ${prices.last.format()}',
        ),
      (Icons.percent, 'Bills add 12% service and 14% VAT'),
    ];

    return _Group(
      children: [
        for (final (icon, text) in rules)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Row(
              children: [
                Icon(icon, size: 20, color: context.colors.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: context.text.bodyMedium)),
              ],
            ),
          ),
      ],
    );
  }
}

/// One dish on the menu (to look at; ordering happens in an outing).
class _DishRow extends StatelessWidget {
  const _DishRow({required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final details = [for (final t in item.tags) t.label].join(' · ');
    final muted = context.colors.onSurfaceVariant;
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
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
                        style: context.text.bodyMedium?.copyWith(color: muted),
                      ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        style: context.text.bodyMedium?.copyWith(
                          color: muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    item.price.format(),
                    style: context.amountStyle(17, weight: FontWeight.w600),
                  ),
                  if (!item.available)
                    Text(
                      'Sold out today',
                      style: context.text.bodyMedium?.copyWith(
                        color: context.matchDay.warn,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            'Loading the place…',
            style: context.text.bodyLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// The id isn't among the venues (removed, or a wrong link).
class _NotFound extends StatelessWidget {
  const _NotFound();

  void _back(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed(Routes.explore);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.wrong_location_outlined,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              "We couldn't find this place",
              style: context.text.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'It may have been removed. Pick another place in Explore.',
              style: context.text.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _back(context),
              child: const Text('Back to Explore'),
            ),
          ],
        ),
      ),
    );
  }
}

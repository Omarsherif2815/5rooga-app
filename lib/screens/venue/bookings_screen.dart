import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/notifications_bell.dart';
import '../../widgets/state_message.dart';
import '../../widgets/status_chip.dart';
import 'my_venue.dart';

/// How many people in [o] are waiting for the venue to confirm their cash
/// or InstaPay transfer.
int cashPendingIn(Outing o) =>
    o.members.where((m) => o.statusOf(m.id).isPending).length;

/// The bookings at [venueId], soonest first. Under the `VenueShell` they
/// come from its `StreamProvider<List<Outing>>`; elsewhere (a page opened
/// on its own) straight from the [OutingsProvider].
List<Outing> bookingsOf(BuildContext context, String venueId) {
  final streamed = context.watch<List<Outing>?>();
  if (streamed == null) {
    return context.watch<OutingsProvider>().bookingsAt(venueId);
  }
  return [
    for (final o in streamed)
      if (o.venueId == venueId) o,
  ];
}

/// The filter chips above the list.
enum _Filter {
  upcoming('Upcoming'),
  fresh('New'),
  today('Today'),
  past('Past');

  const _Filter(this.label);
  final String label;

  static bool _isOver(Outing o) => switch (o.status) {
    OutingStatus.settled ||
    OutingStatus.cancelled ||
    OutingStatus.rejected => true,
    _ => false,
  };

  bool keeps(Outing o, DateTime now) => switch (this) {
    upcoming => !_isOver(o),
    fresh => o.status == OutingStatus.pendingVenue,
    today =>
      o.date != null &&
          o.date!.year == now.year &&
          o.date!.month == now.month &&
          o.date!.day == now.day,
    past => _isOver(o),
  };
}

/// The venue manager's list of bookings: a scoreboard header with the
/// numbers that need them, filters, and one card per booking.
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key, this.onFinishMenu});

  /// Opens the Menu tab (the empty list's "Finish your menu"). The button
  /// is hidden when null.
  final VoidCallback? onFinishMenu;

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  var _filter = _Filter.upcoming;

  @override
  Widget build(BuildContext context) {
    final venueId = myVenueId(context);
    final venue = context.watch<VenuesProvider>().tryById(venueId);
    final bookings = bookingsOf(context, venueId);
    final outings = context.watch<OutingsProvider>();
    final listError = outings.listError;
    if (venue == null) return const VenueNotLoaded(title: 'Bookings');

    final now = DateTime.now();
    final shown = [
      for (final o in bookings)
        if (_filter.keeps(o, now)) o,
    ];
    final loading = bookings.isEmpty && outings.listLoading;

    final Widget body;
    if (loading) {
      body = const LoadingMessage('Loading your bookings');
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.xl),
        children: [
          if (listError != null) ...[
            const SizedBox(height: AppSpacing.lg),
            VenueBanner(
              tone: VenueTone.error,
              icon: Icons.wifi_off,
              alert: true,
              text: listError,
              action: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: outings.retryList,
                icon: const Icon(Icons.refresh, size: 20),
                label: const Text('Retry'),
              ),
            ),
          ],
          if (bookings.isEmpty && listError == null) ...[
            const SizedBox(height: AppSpacing.lg),
            _EmptyCard(onFinishMenu: widget.onFinishMenu),
          ],
          if (bookings.isNotEmpty) ...[
            _FilterChips(
              selected: _filter,
              newCount: bookings
                  .where((o) => o.status == OutingStatus.pendingVenue)
                  .length,
              onSelect: (f) => setState(() => _filter = f),
            ),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: Text(
                  'No bookings here.',
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            for (final o in shown) ...[
              _BookingCard(outing: o),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ],
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(venue: venue, bookings: bookings, now: now),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// The navy header: venue, title, bell, and New / This week / Cash to
/// confirm.
class _Header extends StatelessWidget {
  const _Header({
    required this.venue,
    required this.bookings,
    required this.now,
  });

  final Venue venue;
  final List<Outing> bookings;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final today = DateTime(now.year, now.month, now.day);
    final weekEnd = today.add(const Duration(days: 7));
    final fresh = bookings
        .where((o) => o.status == OutingStatus.pendingVenue)
        .length;
    final thisWeek = bookings.where((o) {
      final d = o.date;
      return d != null && !d.isBefore(today) && d.isBefore(weekEnd);
    }).length;
    final cash = bookings.map(cashPendingIn).fold(0, (a, b) => a + b);

    return Container(
      color: md.scoreboard,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${venue.name} · ${venue.area}',
                          style: context.text.bodySmall?.copyWith(
                            fontSize: 12,
                            color: md.scoreboardMuted,
                          ),
                        ),
                        VenueTitle('Bookings', color: md.onScoreboard),
                      ],
                    ),
                  ),
                  Theme(
                    data: Theme.of(context).copyWith(
                      iconButtonTheme: IconButtonThemeData(
                        style: IconButton.styleFrom(
                          foregroundColor: md.onScoreboard,
                          backgroundColor: md.onScoreboard.withValues(
                            alpha: .08,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    child: const NotificationsBell(),
                  ),
                ],
              ),
            ),
            VenueKpiStrip(
              cells: [
                ('New', '$fresh', fresh > 0),
                ('This week', '$thisWeek', false),
                ('Cash to confirm', '$cash', false),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({
    required this.selected,
    required this.newCount,
    required this.onSelect,
  });

  final _Filter selected;
  final int newCount;
  final ValueChanged<_Filter> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Row(
        children: [
          for (final f in _Filter.values) ...[
            VenueFilterChip(
              label: f == _Filter.fresh ? '${f.label} · $newCount' : f.label,
              selected: f == selected,
              onTap: () => onSelect(f),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

/// The design's filter chip (`.fc`): 40 dp, condensed capitals; selected
/// is navy with amber text. Its touch area is 48 dp high.
class VenueFilterChip extends StatelessWidget {
  const VenueFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 48,
          child: Center(
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? md.scoreboard
                    : context.colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? md.scoreboard : md.line,
                  width: 1.5,
                ),
              ),
              child: Text(
                label.toUpperCase(),
                style: context.amountStyle(
                  14,
                  weight: FontWeight.w600,
                  color: selected ? md.amber : context.colors.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// No bookings yet: what helps groups pick the venue.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.onFinishMenu});

  final VoidCallback? onFinishMenu;

  @override
  Widget build(BuildContext context) {
    final onFinishMenu = this.onFinishMenu;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: context.colors.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.event_available_outlined,
                color: context.colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 10),
            const VenueTitle('No bookings yet', size: 30),
            const SizedBox(height: 10),
            Text(
              'Groups find you in Explore. A full menu, a cover photo and '
              'clear hours get you picked more often.',
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            if (onFinishMenu != null) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: onFinishMenu,
                icon: const Icon(Icons.restaurant_menu, size: 20),
                label: const Text('Finish your menu'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final date = outing.date;
    final cash = cashPendingIn(outing);
    final ordered = outing.ordersConfirmedCount;
    final people = outing.goingIds.length;
    final isNew = outing.status == OutingStatus.pendingVenue;
    final facts = [
      '$people people',
      ?outing.tableLabel,
      '$ordered of $people ordered',
      if (outing.likelyVenue.paysBefore)
        '${outing.depositsPaidCount} of $people deposits paid',
    ].join(' · ');
    final cashLabel =
        '$cash cash ${cash == 1 ? 'payment' : 'payments'} to confirm';

    return Material(
      color: context.colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isNew
            ? BorderSide(color: md.amber, width: 2)
            : BorderSide(color: md.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.pushNamed(
          context,
          Routes.manageBooking,
          arguments: outing.id,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DateBox(date: date),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            outing.name.toUpperCase(),
                            semanticsLabel: outing.name,
                            style: context
                                .amountStyle(19)
                                .copyWith(height: 1.05),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        isNew
                            ? const VenueTag('New', tone: VenueTone.amber)
                            : StatusChip(ChipStatus.forOuting(outing.status)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      facts.toUpperCase(),
                      semanticsLabel: facts,
                      style: context.amountStyle(
                        13,
                        weight: FontWeight.w600,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    if (isNew && outing.createdAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Sent ${Dates.short(outing.createdAt!)}, '
                        '${Dates.time(outing.createdAt!)}',
                        style: context.text.bodySmall?.copyWith(
                          fontSize: 12,
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (cash > 0) ...[
                      const SizedBox(height: 6),
                      VenueTag(
                        cashLabel,
                        tone: VenueTone.warn,
                        icon: Icons.payments_outlined,
                      ),
                    ],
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

/// The navy date box: weekday, day in amber, time.
class _DateBox extends StatelessWidget {
  const _DateBox({required this.date});

  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final date = this.date;
    final small = context.amountStyle(
      11,
      weight: FontWeight.w600,
      color: md.scoreboardMuted,
    );
    return Semantics(
      label: date == null
          ? 'Date to be decided'
          : '${Dates.short(date)}, ${Dates.time(date)}',
      excludeSemantics: true,
      child: Container(
        width: 54,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: md.scoreboard,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              date == null ? 'DATE' : Dates.weekdayShort(date).toUpperCase(),
              style: small,
            ),
            Text(
              date == null ? '?' : date.day.toString().padLeft(2, '0'),
              style: context.amountStyle(22, color: md.amber),
            ),
            Text(
              date == null ? 'TBD' : Dates.time(date),
              style: small,
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
  }
}

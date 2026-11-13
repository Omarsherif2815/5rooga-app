import 'package:flutter/material.dart';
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

/// The venue manager's list of bookings.
class BookingsScreen extends StatelessWidget {
  const BookingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final venueId = myVenueId(context);
    final venue = context.watch<VenuesProvider>().tryById(venueId);
    final bookings = bookingsOf(context, venueId);
    final outings = context.watch<OutingsProvider>();
    final listError = outings.listError;
    if (venue == null) return const VenueNotLoaded(title: 'Bookings');

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Bookings'),
            Text(
              '${venue.name} · venue manager',
              style: context.text.bodySmall,
            ),
          ],
        ),
        actions: const [NotificationsBell()],
      ),
      body: bookings.isEmpty && outings.listLoading
          ? const LoadingMessage('Loading your bookings')
          : bookings.isEmpty && listError != null
          ? Center(
              child: StateMessage(
                icon: Icons.cloud_off_outlined,
                title: listError,
                onRetry: outings.retryList,
              ),
            )
          : bookings.isEmpty
          ? const Center(
              child: StateMessage(
                icon: Icons.event_available_outlined,
                title: 'No bookings yet.',
                text: 'Groups that book your venue show up here.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.sm,
                AppSpacing.screen,
                AppSpacing.xl,
              ),
              children: [
                for (final o in bookings) ...[
                  _BookingCard(outing: o),
                  const SizedBox(height: AppSpacing.cardGap),
                ],
              ],
            ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final date = outing.date;
    final cash = cashPendingIn(outing);
    final ordered = outing.ordersConfirmedCount;
    final people = outing.goingIds.length;
    final chip = ChipStatus.forOuting(outing.status);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.pushNamed(
          context,
          Routes.manageBooking,
          arguments: outing.id,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(outing.name, style: context.text.titleMedium),
                  ),
                  StatusChip(chip),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                [
                  date == null ? 'Date to be decided' : Dates.short(date),
                  if (date != null) Dates.time(date),
                  '$people people',
                  ?outing.tableLabel,
                ].join(' · '),
                style: context.text.bodySmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '$ordered of $people ordered · '
                '${outing.depositsPaidCount} of $people deposits paid',
                style: context.text.bodyMedium,
              ),
              if (cash > 0) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      Icons.payments_outlined,
                      size: 18,
                      color: context.appColors.warning,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      '$cash cash ${cash == 1 ? 'payment' : 'payments'} '
                      'to confirm',
                      style: context.text.bodyMedium?.copyWith(
                        color: context.appColors.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

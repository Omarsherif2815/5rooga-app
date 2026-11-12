import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/status_chip.dart';

/// How many people in [o] are waiting for the venue to confirm their cash.
int cashPendingIn(Outing o) => o.members
    .where((m) => o.statusOf(m.id) == PaymentStatus.cashPending)
    .length;

/// The venue manager's list of bookings.
class BookingsScreen extends StatelessWidget {
  const BookingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final venue = context.watch<VenuesProvider>().byId(managedVenueId);
    final bookings = context.watch<OutingsProvider>().bookingsAt(
      managedVenueId,
    );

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
      ),
      body: bookings.isEmpty
          ? Center(
              child: Text(
                'No bookings yet.',
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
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
    final ordered = outing.ordersConfirmed.length;
    final people = outing.members.length;
    final chip = switch (outing.stage) {
      OutingStage.vote => ChipStatus.voting,
      OutingStage.order => ChipStatus.ordering,
      OutingStage.deposits => ChipStatus.deposits,
      OutingStage.booked => ChipStatus.booked,
      OutingStage.bill => ChipStatus.billOpen,
    };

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
                '${outing.depositsPaid.length} of $people deposits paid',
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

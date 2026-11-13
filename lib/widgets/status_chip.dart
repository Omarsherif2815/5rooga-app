import 'package:flutter/material.dart';

import '../models/outing.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// The statuses a [StatusChip] can show.
enum ChipStatus {
  paid('Paid'),
  notPaid('Not paid'),
  cashPending('Cash pending'),
  birthday('Birthday'),
  booked('Booked'),
  deposits('Deposits'),
  planned('Planned'),

  voting('Voting'),
  ordering('Ordering'),
  billOpen('Bill open'),

  /// Waiting for the venue to accept the booking.
  waiting('Waiting'),

  /// The venue turned the booking down.
  notAccepted('Not accepted'),
  settled('Settled'),
  cancelled('Cancelled'),

  /// An outing that is happening now. Shown with a small dot.
  live('Live');

  const ChipStatus(this.label);

  /// English label. Kept here so it is easy to translate later.
  final String label;

  /// The chip for an outing's stored [status].
  static ChipStatus forOuting(OutingStatus status) => switch (status) {
    OutingStatus.vote => voting,
    OutingStatus.order => ordering,
    OutingStatus.deposits => deposits,
    OutingStatus.pendingVenue => waiting,
    OutingStatus.rejected => notAccepted,
    OutingStatus.confirmed => booked,
    OutingStatus.billClosed => billOpen,
    OutingStatus.settled => settled,
    OutingStatus.cancelled => cancelled,
  };
}

/// A small 28 dp label with a coloured background. The text always says
/// the status, so colour is never the only signal.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final ChipStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final app = context.appColors;
    final (Color background, Color foreground) = switch (status) {
      ChipStatus.paid => (app.successContainer, app.onSuccessContainer),
      ChipStatus.notPaid => (app.warningContainer, app.onWarningContainer),
      ChipStatus.cashPending => (app.warningContainer, app.onWarningContainer),
      ChipStatus.birthday => (app.brassContainer, app.onBrassContainer),
      ChipStatus.booked => (app.successContainer, app.onSuccessContainer),
      ChipStatus.deposits => (app.warningContainer, app.onWarningContainer),
      // Planned has no fill, only an outline (see the Home design).
      ChipStatus.planned => (Colors.transparent, scheme.onSurface),
      ChipStatus.voting => (scheme.primaryContainer, scheme.onPrimaryContainer),
      ChipStatus.ordering => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      ChipStatus.billOpen => (app.brassContainer, app.onBrassContainer),
      ChipStatus.waiting => (app.warningContainer, app.onWarningContainer),
      ChipStatus.notAccepted => (scheme.surfaceContainer, scheme.error),
      ChipStatus.settled => (app.successContainer, app.onSuccessContainer),
      ChipStatus.cancelled => (
        scheme.surfaceContainer,
        scheme.onSurfaceVariant,
      ),
      ChipStatus.live => (app.successContainer, app.onSuccessContainer),
    };

    final label = Text(
      status.label,
      style: context.text.bodySmall?.copyWith(
        color: foreground,
        fontWeight: FontWeight.w600,
      ),
    );

    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: status == ChipStatus.planned
            ? Border.all(color: scheme.outline)
            : null,
      ),
      // widthFactor 1 keeps the chip as wide as its label.
      child: Center(
        widthFactor: 1,
        child: status == ChipStatus.live
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: app.success,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  label,
                ],
              )
            : label,
      ),
    );
  }
}

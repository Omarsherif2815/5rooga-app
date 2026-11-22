import 'package:flutter/material.dart';

import '../models/outing.dart';
import '../theme/app_theme.dart';

/// The colour families a [StatusChip] can use (the design's k-br, k-ok, ...).
enum _ChipKind { brand, ok, warn, error, neutral, amber, outline, live }

/// The statuses a [StatusChip] can show: an icon plus a word, never colour
/// alone.
enum ChipStatus {
  // Outing statuses.
  voting('Voting', Icons.how_to_vote_outlined, _ChipKind.brand),
  ordering('Ordering', Icons.restaurant_menu, _ChipKind.brand),
  deposits('Deposits', Icons.payments_outlined, _ChipKind.warn),

  /// Waiting for the venue to accept the booking.
  waiting('Waiting', Icons.hourglass_top, _ChipKind.neutral),

  /// The venue turned the booking down.
  notAccepted('Not accepted', Icons.block, _ChipKind.error),
  booked('Booked', Icons.event_available, _ChipKind.ok),
  billOpen('Bill open', Icons.receipt_long_outlined, _ChipKind.amber),
  settled('Settled', Icons.done_all, _ChipKind.ok),
  cancelled('Cancelled', Icons.cancel_outlined, _ChipKind.neutral),
  planned('Planned', Icons.event_note_outlined, _ChipKind.outline),

  // Payment statuses.
  notPaid('Not paid', Icons.radio_button_unchecked, _ChipKind.outline),
  cashPending('Cash pending', Icons.schedule, _ChipKind.warn),
  instapayPending('InstaPay pending', Icons.schedule, _ChipKind.warn),
  paidCard('Paid by card', Icons.credit_card, _ChipKind.ok),
  paidCash('Paid in cash', Icons.payments_outlined, _ChipKind.ok),
  paidInstapay('Paid by InstaPay', Icons.check_circle_outline, _ChipKind.ok),

  /// Paid, without saying how.
  paid('Paid', Icons.check_circle_outline, _ChipKind.ok),

  /// The venue gives this person money back: their deposit was bigger than
  /// their share (#38).
  owedBack('Gets money back', Icons.undo, _ChipKind.amber),

  /// An exception: this person pays 0.
  birthday('Birthday', Icons.cake_outlined, _ChipKind.amber),

  /// An outing that is happening now.
  live('Live', Icons.sensors, _ChipKind.live);

  const ChipStatus(this.label, this.icon, this._kind);

  /// English label. Kept here so it is easy to translate later. The chip
  /// shows it in capitals.
  final String label;
  final IconData icon;
  final _ChipKind _kind;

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

/// A 26 dp tinted chip: icon + word in condensed capitals, radius 6.
///
/// [onScoreboard] is the version for the navy scoreboard headers.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.onScoreboard = false});

  final ChipStatus status;
  final bool onScoreboard;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final md = context.matchDay;
    final dark = Theme.of(context).brightness == Brightness.dark;

    final (Color background, Color foreground) = onScoreboard
        ? (md.onScoreboard.withValues(alpha: .1), md.onScoreboard)
        : switch (status._kind) {
            _ChipKind.brand => (
              scheme.primaryContainer,
              scheme.onPrimaryContainer,
            ),
            _ChipKind.ok => (md.okTint, md.ok),
            _ChipKind.warn => (md.warnTint, md.warn),
            _ChipKind.error => (md.errTint, md.err),
            _ChipKind.neutral => (md.fill, md.muted),
            _ChipKind.amber => (md.amberTint, md.amberText),
            _ChipKind.outline => (
              scheme.surfaceContainerLowest,
              scheme.onSurface,
            ),
            _ChipKind.live =>
              dark
                  ? (const Color(0xFFEF8D80), const Color(0xFF1A0E0C))
                  : (const Color(0xFFC8402F), Colors.white),
          };

    return Container(
      height: 26,
      padding: const EdgeInsetsDirectional.only(start: 6, end: 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
        border: status._kind == _ChipKind.outline && !onScoreboard
            ? Border.all(color: scheme.outline, width: 1.5)
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 16, color: foreground),
          const SizedBox(width: 4),
          Text(
            status.label.toUpperCase(),
            semanticsLabel: status.label,
            style: context
                .amountStyle(13, color: foreground, weight: FontWeight.w600)
                .copyWith(letterSpacing: 13 * .06, height: 1),
          ),
        ],
      ),
    );
  }
}

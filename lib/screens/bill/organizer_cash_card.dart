import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/money.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/person_avatar.dart';

/// Live only, for the organizer of an outing whose venue has no manager on
/// 5rooga: the organizer acts as the venue, so they confirm the cash they
/// receive and, if needed, mark the bill as settled. Shows nothing in every
/// other case (the venue's manager does this on their own screens).
class OrganizerCashCard extends StatefulWidget {
  const OrganizerCashCard({super.key, required this.outing});

  final Outing outing;

  @override
  State<OrganizerCashCard> createState() => _OrganizerCashCardState();
}

class _OrganizerCashCardState extends State<OrganizerCashCard> {
  /// Whether the venue has a manager, read once.
  late final Future<bool> _hasManager = context
      .read<OutingsProvider>()
      .venueHasManager(widget.outing.id);

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    final outings = context.watch<OutingsProvider>();
    if (!outings.isLive ||
        !outing.isOrganizer ||
        outing.status != OutingStatus.billClosed) {
      return const SizedBox.shrink();
    }
    return FutureBuilder<bool>(
      future: _hasManager,
      builder: (context, snapshot) {
        // Hidden while loading, when it can't be read, or with a manager.
        if (snapshot.data != false) return const SizedBox.shrink();
        return _card(context, outing, outings);
      },
    );
  }

  Widget _card(BuildContext context, Outing outing, OutingsProvider outings) {
    final pending = [
      for (final s in outing.shares)
        if (outing.statusOf(s.personId) == PaymentStatus.cashPending) s,
    ];
    // Normally settled with the last cash; this is the retry if that failed.
    final canSettle = outing.everyonePaid;
    if (pending.isEmpty && !canSettle) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.cardGap),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Cash received', style: context.text.titleMedium),
              const SizedBox(height: 2),
              Text(
                "${outing.venueName} isn't on 5rooga, so you confirm the "
                'cash you receive.',
                style: context.text.bodySmall,
              ),
              for (final share in pending)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 56,
                  leading: PersonAvatar(
                    name: outing.member(share.personId).name,
                    colorIndex: outing.member(share.personId).colorIndex,
                  ),
                  title: Text(outing.displayName(share.personId)),
                  subtitle: Text('Cash · ${share.toPay.format()}'),
                  trailing: FilledButton.tonal(
                    onPressed: () => _confirmCash(
                      context,
                      outings,
                      share.personId,
                      share.toPay,
                    ),
                    child: Text(
                      'Confirm',
                      semanticsLabel:
                          'Confirm cash from ${outing.nameOf(share.personId)}',
                    ),
                  ),
                ),
              if (canSettle) ...[
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                  ),
                  onPressed: () => outings.settle(outing.id),
                  child: const Text('Mark as settled'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmCash(
    BuildContext context,
    OutingsProvider outings,
    String memberId,
    Money amount,
  ) async {
    final outing = widget.outing;
    final name = outing.nameOf(memberId);
    final ok = await showConfirmSheet(
      context,
      title: 'Cash from $name received?',
      lines: [('Amount', amount.format())],
      note: '$name\'s status changes to "Paid in cash" for everyone.',
      confirmLabel: 'Yes, received',
    );
    if (!ok) return;
    await outings.confirmCash(outing.id, memberId);
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../logic/split.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/flip_digits.dart';
import '../../widgets/live_outing.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/receipt.dart';
import '../../widgets/scoreboard_panel.dart';
import '../../widgets/split_bar.dart';
import '../../widgets/status_chip.dart';
import 'exceptions_sheet.dart';
import 'payment_panel.dart';
import 'share_breakdown_sheet.dart';

/// "The bill": what is left to pay, how it splits, and paying your share.
class BillScreen extends StatelessWidget {
  const BillScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // The outing id comes in as the route's arguments (see router.dart).
    final outingId = ModalRoute.of(context)!.settings.arguments! as String;
    // Built only while the outing is loaded (a spinner, or "no longer
    // available", otherwise).
    return LiveOuting(
      outingId: outingId,
      title: 'The bill',
      builder: (context) => _page(context, outingId),
    );
  }

  Widget _page(BuildContext context, String outingId) {
    final outings = context.watch<OutingsProvider>();
    final outing = outings.byId(outingId);
    final md = context.matchDay;
    // Once the bill is closed, everything here comes from its snapshot,
    // like what everyone pays (the live orders could still change).
    final closed = outing.closedBill;
    final split = closed == null
        ? splitBill(outing.bill)
        : BillSplit(
            subtotal: closed.subtotal,
            service: closed.service,
            vat: closed.vat,
            depositsPaid: closed.depositsPaid,
            shares: [for (final m in outing.members) ?closed.shares[m.id]],
          );
    // Live, the organizer closes the bill before anyone can pay (§2.3).
    final showClose =
        outing.isOrganizer &&
        outing.status == OutingStatus.confirmed &&
        !outings.paymentsOpen(outing);
    // "Full time" once the bill is closed.
    final fullTime =
        outing.status == OutingStatus.billClosed ||
        outing.status == OutingStatus.settled;
    final title = fullTime ? 'Full time · the bill' : 'The bill';

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        backgroundColor: md.scoreboard,
        foregroundColor: md.onScoreboard,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.toUpperCase(),
              semanticsLabel: title,
              style: context.amountStyle(24, color: md.onScoreboard),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${outing.name} · ${outing.venueName}',
              style: context.text.bodyMedium?.copyWith(
                color: md.scoreboardMuted,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Itemised bill',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => _showItems(context, outing),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        children: [
          _Header(outing: outing, split: split),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.screen,
              14,
              AppSpacing.screen,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showClose) ...[
                  _CloseBillCard(outing: outing, split: split),
                  const SizedBox(height: AppSpacing.md),
                ],
                _BillReceipt(outing: outing, split: split),
                const SizedBox(height: 10),
                _PeopleList(outing: outing, split: split),
                const SizedBox(height: AppSpacing.xs),
                _ListFooter(outing: outing),
                if (outing.exceptionsNote case final note?) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _AiNote(note: note),
                ],
              ],
            ),
          ),
        ],
      ),
      // Only people going have a share to pay.
      bottomNavigationBar: outing.isGoing
          ? PaymentPanel(outingId: outingId)
          : null,
    );
  }

  void _showItems(BuildContext context, Outing outing) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: context.colors.surfaceContainerLowest,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'ITEMISED BILL',
                  semanticsLabel: 'Itemised bill',
                  style: context.amountStyle(26),
                ),
              ),
              for (final item in outing.items)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  title: Text(item.name),
                  subtitle: Text(
                    !item.isShared
                        ? outing.displayName(item.ownerId!)
                        : outing.bill.sharersOf(item).length ==
                              outing.bill.personIds.length
                        ? 'Shared by everyone'
                        : 'Shared by ${[for (final id in outing.bill.sharersOf(item)) outing.displayName(id)].join(', ')}',
                  ),
                  trailing: AmountText(item.price, size: 17),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The navy header under the app bar: the big "left to pay" on flip
/// digits, the outing's status, and who is at the table.
class _Header extends StatelessWidget {
  const _Header({required this.outing, required this.split});

  final Outing outing;
  final BillSplit split;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    // Never a negative number: what the members still pay (#38).
    final left = split.toCollectTotal.format();
    final back = split.toGiveBackTotal;
    return Container(
      color: md.scoreboard,
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'LEFT TO PAY',
                  semanticsLabel: 'Left to pay',
                  style: context.overline(color: md.scoreboardMuted),
                ),
              ),
              StatusChip(ChipStatus.forOuting(outing.status)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: FlipDigits(
              left.replaceAll(' EGP', ''),
              size: FlipSize.l,
              unit: 'EGP',
              semanticsLabel: 'Left to pay $left',
            ),
          ),
          if (back.isPositive) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${outing.likelyVenue.name} gives back ${back.format()}',
              style: context.text.bodyMedium?.copyWith(color: md.amber),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            [
              '${split.shares.length} people',
              if (outing.date != null) Dates.short(outing.date!),
              ?outing.tableLabel,
            ].join(' · '),
            style: context.text.bodyMedium?.copyWith(color: md.scoreboardMuted),
          ),
        ],
      ),
    );
  }
}

/// For the organizer, before anyone can pay: closing the bill saves the
/// shares as they are now, and then everyone can pay their part.
class _CloseBillCard extends StatelessWidget {
  const _CloseBillCard({required this.outing, required this.split});

  final Outing outing;
  final BillSplit split;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final nothingOrdered = outing.items.isEmpty;
    return ScoreboardPanel(
      label: outing.name,
      value: 'Still playing',
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You close the bill at the final whistle',
                style: context.text.titleMedium?.copyWith(
                  color: md.onScoreboard,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                nothingOrdered
                    ? 'Nothing has been ordered yet.'
                    : 'The table so far is ${split.subtotal.format()} '
                          "before service and VAT. After closing, the shares "
                          "can't change and everyone can pay their part.",
                style: context.text.bodyMedium?.copyWith(
                  color: md.scoreboardMuted,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: md.amber,
                  foregroundColor: MatchDayColors.ink,
                  textStyle: context.amountStyle(15),
                ),
                onPressed: nothingOrdered ? null : () => _close(context),
                child: const Text('Close the bill now'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _close(BuildContext context) async {
    final outings = context.read<OutingsProvider>();
    final ok = await showConfirmSheet(
      context,
      title: 'Close the bill?',
      lines: [
        ('Total', split.total.format()),
        ('Left to pay', split.toCollectTotal.format()),
        if (split.toGiveBackTotal.isPositive)
          (
            '${outing.likelyVenue.name} gives back',
            split.toGiveBackTotal.format(),
          ),
      ],
      note: "The shares can't change after this.",
      confirmLabel: 'Close the bill',
    );
    if (!ok) return;
    await outings.closeBill(outing.id);
    if (!context.mounted) return;
    if (outings.tryById(outing.id)?.status != OutingStatus.billClosed) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Bill closed. Everyone can pay now.')),
      );
  }
}

/// The printed receipt: subtotal, service, VAT and deposits, with the split
/// bar under them.
class _BillReceipt extends StatelessWidget {
  const _BillReceipt({required this.outing, required this.split});

  final Outing outing;
  final BillSplit split;

  @override
  Widget build(BuildContext context) {
    final bill = outing.bill;
    return Receipt(
      lines: [
        ReceiptLine('Subtotal', split.subtotal.format()),
        ReceiptLine('Service ${bill.servicePercent}%', split.service.format()),
        ReceiptLine('VAT ${bill.vatPercent}%', split.vat.format()),
        if (split.depositsPaid.isPositive)
          ReceiptLine(
            outing.paysInFull ? 'Paid before' : 'Deposits paid',
            (-split.depositsPaid).format(),
          ),
      ],
      children: [
        const SizedBox(height: 6),
        SplitBar(
          segments: [
            for (final share in split.shares)
              SplitBarSegment(
                label: outing.displayName(share.personId),
                avatarName: outing.member(share.personId).name,
                amount: share.toPay,
                colorIndex: outing.member(share.personId).colorIndex,
              ),
          ],
        ),
      ],
    );
  }
}

/// One row per person: avatar, name, payment status and what they pay.
class _PeopleList extends StatelessWidget {
  const _PeopleList({required this.outing, required this.split});

  final Outing outing;
  final BillSplit split;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final rows = <Widget>[];
    for (final share in split.shares) {
      if (rows.isNotEmpty) rows.add(Divider(height: 1, color: md.line));
      rows.add(_PersonRow(outing: outing, share: share));
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: md.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: rows),
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.outing, required this.share});

  final Outing outing;
  final PersonShare share;

  @override
  Widget build(BuildContext context) {
    final member = outing.member(share.personId);
    final isMe = share.personId == outing.currentUserId;
    final Widget chip = share.isException
        ? _ReasonChip(
            reason: outing.exceptionReasons[share.personId] ?? 'Exception',
          )
        : share.owedBack.isPositive
        ? const StatusChip(ChipStatus.owedBack)
        : StatusChip(_chipFor(outing.statusOf(share.personId)));

    return MergeSemantics(
      child: InkWell(
        onTap: () => showShareBreakdown(
          context,
          outing: outing,
          personId: share.personId,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                PersonAvatar(
                  name: member.name,
                  colorIndex: member.colorIndex,
                  size: 30,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    outing.displayName(share.personId),
                    style: context.text.bodyLarge?.copyWith(
                      fontWeight: isMe ? FontWeight.w600 : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                chip,
                const SizedBox(width: AppSpacing.md),
                // Someone owed money back sees what they get, not a minus.
                AmountText(
                  share.owedBack.isPositive ? share.owedBack : share.toPay,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static ChipStatus _chipFor(PaymentStatus status) => switch (status) {
    PaymentStatus.notPaid => ChipStatus.notPaid,
    PaymentStatus.cashPending => ChipStatus.cashPending,
    PaymentStatus.instapayPending => ChipStatus.instapayPending,
    PaymentStatus.paidOnline => ChipStatus.paidCard,
    PaymentStatus.paidCash => ChipStatus.paidCash,
    PaymentStatus.paidInstapay => ChipStatus.paidInstapay,
  };
}

/// Why someone pays 0 ("Birthday", "Treat", "Guest"), in the amber chip
/// style of [StatusChip].
class _ReasonChip extends StatelessWidget {
  const _ReasonChip({required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    if (reason == ChipStatus.birthday.label) {
      return const StatusChip(ChipStatus.birthday);
    }
    final md = context.matchDay;
    return Container(
      height: 26,
      padding: const EdgeInsetsDirectional.only(start: 6, end: 9),
      decoration: BoxDecoration(
        color: md.amberTint,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.card_giftcard_outlined, size: 16, color: md.amberText),
          const SizedBox(width: 4),
          Text(
            reason.toUpperCase(),
            semanticsLabel: reason,
            style: context
                .amountStyle(13, color: md.amberText, weight: FontWeight.w600)
                .copyWith(letterSpacing: 13 * .06, height: 1),
          ),
        ],
      ),
    );
  }
}

/// "Tap a name..." and the "Who pays 0?" button.
class _ListFooter extends StatelessWidget {
  const _ListFooter({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final count = outing.exceptionReasons.length;
    final showExceptions = count > 0 || outing.canEditExceptions;
    return Row(
      children: [
        Expanded(
          child: Text(
            'Tap a name to see how it splits',
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        if (showExceptions)
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              textStyle: context.amountStyle(15),
            ),
            onPressed: () => showExceptionsSheet(context, outing),
            child: Text(count == 0 ? 'Who pays 0?' : 'Who pays 0? · $count'),
          ),
      ],
    );
  }
}

/// The AI's summary of who pays 0, when it came from the AI.
class _AiNote extends StatelessWidget {
  const _AiNote({required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: md.amberTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_outlined, size: 20, color: md.amberText),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'WHO PAYS 0 · AI',
                  semanticsLabel: 'Who pays 0, suggested by AI',
                  style: context.overline(color: md.amberText),
                ),
                const SizedBox(height: 2),
                Text(note, style: context.text.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

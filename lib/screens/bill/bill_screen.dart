import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../logic/money.dart';
import '../../logic/split.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/live_outing.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/split_bar.dart';
import '../../widgets/ticket_card.dart';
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

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('The bill'),
            Text(
              '${outing.name} · ${outing.venueName}',
              style: context.text.bodySmall,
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
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          if (showClose) ...[
            _CloseBillCard(outing: outing, split: split),
            const SizedBox(height: AppSpacing.cardGap),
          ],
          _SummaryTicket(outing: outing, split: split),
          if (outing.exceptionReasons.isNotEmpty ||
              outing.canEditExceptions) ...[
            const SizedBox(height: AppSpacing.cardGap),
            _ExceptionsCard(outing: outing),
          ],
          const SizedBox(height: AppSpacing.cardGap),
          _HowItSplitsCard(outing: outing, split: split),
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
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Text('Itemised bill', style: context.text.titleMedium),
              ),
              for (final item in outing.items)
                ListTile(
                  title: Text(item.name),
                  subtitle: Text(
                    item.isShared
                        ? 'Shared by everyone'
                        : outing.displayName(item.ownerId!),
                  ),
                  trailing: AmountText(item.price),
                ),
            ],
          ),
        ),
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
    final nothingOrdered = outing.items.isEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Close the bill', style: context.text.titleMedium),
            const SizedBox(height: 2),
            Text(
              nothingOrdered
                  ? 'Nothing has been ordered yet.'
                  : 'When everything is ordered, close the bill. The shares '
                        "below are saved and can't change, and everyone can "
                        'pay their part.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
              ),
              onPressed: nothingOrdered ? null : () => _close(context),
              child: const Text('Close the bill'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _close(BuildContext context) async {
    final outings = context.read<OutingsProvider>();
    final ok = await showConfirmSheet(
      context,
      title: 'Close the bill?',
      lines: [
        ('Total', split.total.format()),
        ('Left to pay', split.leftToPay.format()),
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

/// The ticket at the top: "Left to pay" above the cut, totals below.
class _SummaryTicket extends StatelessWidget {
  const _SummaryTicket({required this.outing, required this.split});

  final Outing outing;
  final BillSplit split;

  @override
  Widget build(BuildContext context) {
    final bill = outing.bill;
    return TicketCard(
      first: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg + 2,
          AppSpacing.xl,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Left to pay'.toUpperCase(), style: context.text.labelSmall),
            const SizedBox(height: AppSpacing.xs),
            Semantics(
              label: 'Left to pay ${split.leftToPay.format()}',
              excludeSemantics: true,
              child: AmountText(
                split.leftToPay,
                size: 34,
                color: context.colors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              [
                '${split.shares.length} people',
                if (outing.date != null) Dates.short(outing.date!),
                ?outing.tableLabel,
              ].join(' · '),
              style: context.text.bodySmall,
            ),
          ],
        ),
      ),
      second: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg + 2,
          AppSpacing.sm,
          AppSpacing.lg + 2,
          AppSpacing.lg,
        ),
        child: Column(
          children: [
            _TotalRow(label: 'Subtotal', amount: split.subtotal),
            _TotalRow(
              label: 'Service ${bill.servicePercent}%',
              amount: split.service,
            ),
            _TotalRow(label: 'VAT ${bill.vatPercent}%', amount: split.vat),
            if (split.depositsPaid.isPositive)
              _TotalRow(
                label: outing.paysInFull ? 'Paid before' : 'Deposits paid',
                amount: -split.depositsPaid,
                color: context.appColors.success,
              ),
          ],
        ),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.amount, this.color});

  final String label;
  final Money amount;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
            AmountText(amount, color: color),
          ],
        ),
      ),
    );
  }
}

/// The highlighted card about people who pay 0.
class _ExceptionsCard extends StatelessWidget {
  const _ExceptionsCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final reasons = outing.exceptionReasons;
    final note =
        outing.exceptionsNote ??
        (reasons.isEmpty
            ? 'Nobody pays 0. Everyone pays their part.'
            : [
                for (final e in reasons.entries)
                  '${outing.displayName(e.key)} pays 0 · ${e.value}',
              ].join('\n'));
    final onContainer = context.colors.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
      ),
      decoration: BoxDecoration(
        color: context.colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome_outlined, color: onContainer),
          const SizedBox(width: AppSpacing.md + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (outing.exceptionsNote != null
                          ? 'Exceptions (AI)'
                          : 'Exceptions')
                      .toUpperCase(),
                  style: context.text.labelSmall?.copyWith(color: onContainer),
                ),
                const SizedBox(height: 2),
                Text(
                  note,
                  style: context.text.bodyLarge?.copyWith(color: onContainer),
                ),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: onContainer),
            onPressed: () => showExceptionsSheet(context, outing),
            child: Text(
              outing.canEditExceptions ? 'Review' : 'See who',
              style: TextStyle(decoration: TextDecoration.underline),
            ),
          ),
        ],
      ),
    );
  }
}

/// "How it splits": the split bar and one row per person.
class _HowItSplitsCard extends StatelessWidget {
  const _HowItSplitsCard({required this.outing, required this.split});

  final Outing outing;
  final BillSplit split;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg + 2,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text('How it splits', style: context.text.titleMedium),
                ),
                Text('rounded to whole pounds', style: context.text.bodySmall),
              ],
            ),
            const SizedBox(height: AppSpacing.md + 2),
            SplitBar(
              segments: [
                for (final share in split.shares)
                  SplitBarSegment(
                    label: outing.displayName(share.personId),
                    amount: share.toPay,
                    colorIndex: outing.member(share.personId).colorIndex,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Tap a name to see how their share is worked out.',
              style: context.text.bodySmall,
            ),
            for (final share in split.shares)
              _PersonRow(
                outing: outing,
                share: share,
                status: outing.statusOf(share.personId),
              ),
          ],
        ),
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.outing,
    required this.share,
    required this.status,
  });

  final Outing outing;
  final PersonShare share;
  final PaymentStatus status;

  @override
  Widget build(BuildContext context) {
    final member = outing.member(share.personId);
    final secondary = context.text.bodySmall;
    final strong = secondary?.copyWith(fontWeight: FontWeight.w600);

    final Widget statusText;
    if (share.isException) {
      final reason = outing.exceptionReasons[share.personId] ?? 'Exception';
      statusText = Text('$reason · covered by the group', style: secondary);
    } else {
      statusText = switch (status) {
        PaymentStatus.notPaid => Text(
          'Not paid',
          style: strong?.copyWith(color: context.appColors.warning),
        ),
        PaymentStatus.cashPending => Text(
          'Cash · venue to confirm',
          style: secondary,
        ),
        PaymentStatus.instapayPending => Text(
          'InstaPay · venue to confirm',
          style: secondary,
        ),
        PaymentStatus.paidOnline => Text(
          'Paid by card',
          style: strong?.copyWith(color: context.appColors.success),
        ),
        PaymentStatus.paidCash => Text(
          'Paid in cash',
          style: strong?.copyWith(color: context.appColors.success),
        ),
        PaymentStatus.paidInstapay => Text(
          'Paid by InstaPay',
          style: strong?.copyWith(color: context.appColors.success),
        ),
      };
    }

    return MergeSemantics(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        minTileHeight: 64,
        leading: share.isException
            ? const PersonAvatar.icon(icon: Icons.card_giftcard_outlined)
            : PersonAvatar(name: member.name, colorIndex: member.colorIndex),
        title: Text(outing.displayName(share.personId)),
        subtitle: statusText,
        trailing: AmountText(share.toPay),
        onTap: () => showShareBreakdown(
          context,
          outing: outing,
          personId: share.personId,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../data/outings_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/person_avatar.dart';
import '../bill/bill_controller.dart';

/// One booking as the venue sees it: what to cook, deposits, and payments.
class BookingDetailScreen extends ConsumerWidget {
  const BookingDetailScreen({super.key, required this.outingId});

  final String outingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outing = ref.watch(outingProvider(outingId));
    final date = outing.date;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(outing.name),
            Text(
              [
                date == null
                    ? 'Date to be decided'
                    : Dates.weekdayAndTime(date),
                '${outing.members.length} people',
                ?outing.tableLabel,
              ].join(' · '),
              style: context.text.bodySmall,
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          _KitchenCard(outing: outing),
          const SizedBox(height: AppSpacing.cardGap),
          if (outing.depositAmount.isPositive) ...[
            _DepositsCard(outing: outing),
            const SizedBox(height: AppSpacing.cardGap),
          ],
          _PaymentsCard(outing: outing),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.trailing, required this.children});

  final String title;
  final String? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: context.text.titleMedium)),
                if (trailing != null)
                  Text(trailing!, style: context.text.bodySmall),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Every dish ordered, added up across the table.
class _KitchenCard extends StatelessWidget {
  const _KitchenCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final venue = outing.venue!;
    final counts = <String, int>{};
    for (final lines in [
      ...outing.orders.values,
      ...outing.sharedOrders.values,
    ]) {
      for (final e in lines.entries) {
        counts[e.key] = (counts[e.key] ?? 0) + e.value;
      }
    }
    final ordered = outing.ordersConfirmed.length;
    final people = outing.members.length;
    final muted = context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );

    return _Section(
      title: 'Kitchen order',
      trailing: '$ordered of $people ordered',
      children: [
        if (counts.isEmpty)
          Text('Nothing ordered yet.', style: muted)
        else ...[
          for (final item in venue.menu)
            if ((counts[item.id] ?? 0) > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: MergeSemantics(
                  child: Row(
                    children: [
                      SizedBox(
                        width: 36,
                        child: Text(
                          '${counts[item.id]} ×',
                          style: context.amountStyle(15),
                        ),
                      ),
                      Expanded(
                        child: Text(item.name, style: context.text.bodyMedium),
                      ),
                      AmountText(item.price * counts[item.id]!),
                    ],
                  ),
                ),
              ),
          const Divider(height: AppSpacing.lg),
          MergeSemantics(
            child: Row(
              children: [
                Expanded(child: Text('Food and drinks', style: muted)),
                AmountText(
                  Money.sum([
                    for (final item in venue.menu)
                      item.price * (counts[item.id] ?? 0),
                  ]),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }
}

class _DepositsCard extends StatelessWidget {
  const _DepositsCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final app = context.appColors;
    return _Section(
      title: 'Deposits',
      trailing:
          '${outing.depositsCollected.format()} of '
          '${outing.depositsTotal.format()}',
      children: [
        for (final m in outing.members)
          _PersonLine(
            member: m,
            name: outing.nameOf(m.id),
            trailing: outing.hasPaidDeposit(m.id)
                ? Text(
                    'Paid',
                    style: context.text.bodyMedium?.copyWith(
                      color: app.success,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : Text(
                    'Due · ${outing.depositAmount.format()}',
                    style: context.text.bodyMedium?.copyWith(
                      color: app.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
      ],
    );
  }
}

/// Who has paid their share, and a button to confirm cash.
class _PaymentsCard extends ConsumerWidget {
  const _PaymentsCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final split = ref.watch(billSplitProvider(outing.id));
    final app = context.appColors;
    final paidSoFar = Money.sum([
      for (final s in split.shares)
        if (outing.statusOf(s.personId).isSettled) s.toPay,
    ]);

    TextStyle? colored(Color c) => context.text.bodyMedium?.copyWith(
      color: c,
      fontWeight: FontWeight.w600,
    );

    return _Section(
      title: 'Payments',
      trailing: '${paidSoFar.format()} of ${split.leftToPay.format()} received',
      children: [
        for (final share in split.shares)
          _PersonLine(
            member: outing.member(share.personId),
            name: outing.nameOf(share.personId),
            subtitle: share.isException
                ? '${outing.exceptionReasons[share.personId] ?? 'Exception'}'
                      ' · pays 0'
                : share.toPay.format(),
            trailing: share.isException
                ? null
                : switch (outing.statusOf(share.personId)) {
                    PaymentStatus.notPaid => Text(
                      'Not paid',
                      style: colored(app.warning),
                    ),
                    PaymentStatus.paidOnline => Text(
                      'Paid online',
                      style: colored(app.success),
                    ),
                    PaymentStatus.paidCash => Text(
                      'Paid in cash',
                      style: colored(app.success),
                    ),
                    PaymentStatus.cashPending => FilledButton.tonal(
                      onPressed: () => _confirmCash(
                        context,
                        ref,
                        share.personId,
                        share.toPay,
                      ),
                      child: Text(
                        'Confirm cash',
                        semanticsLabel:
                            'Confirm cash from ${outing.nameOf(share.personId)}',
                      ),
                    ),
                  },
          ),
      ],
    );
  }

  Future<void> _confirmCash(
    BuildContext context,
    WidgetRef ref,
    String memberId,
    Money amount,
  ) async {
    final name = outing.nameOf(memberId);
    final ok = await showConfirmSheet(
      context,
      title: 'Cash from $name received?',
      lines: [('Amount', amount.format())],
      note: '$name\'s status changes to "Paid in cash" for everyone.',
      confirmLabel: 'Yes, received',
    );
    if (!ok || !context.mounted) return;
    ref.read(outingsProvider.notifier).confirmCash(outing.id, memberId);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('$name\'s cash payment is confirmed.')),
      );
  }
}

class _PersonLine extends StatelessWidget {
  const _PersonLine({
    required this.member,
    required this.name,
    this.subtitle,
    this.trailing,
  });

  final Member member;
  final String name;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: PersonAvatar(name: member.name, colorIndex: member.colorIndex),
      title: Text(name),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing,
    );
  }
}

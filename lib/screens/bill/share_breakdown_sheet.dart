import 'package:flutter/material.dart';

import '../../logic/money.dart';
import '../../logic/split.dart';
import '../../models/models.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// Shows how [personId]'s share is worked out, line by line.
Future<void> showShareBreakdown(
  BuildContext context, {
  required Outing outing,
  required String personId,
}) {
  final bill = outing.bill;
  final b = explainShare(bill, personId);
  final name = outing.displayName(personId);
  final isMe = personId == outing.currentUserId;
  final people = bill.personIds.length;
  final payers = people - bill.exceptionIds.length;
  final shared = Money.sum(
    bill.items.where((i) => i.isShared).map((i) => i.price),
  );
  final exceptionNames = [
    for (final id in bill.exceptionIds)
      '${outing.displayName(id)}\'s '
          '${(outing.exceptionReasons[id] ?? 'exception').toLowerCase()}',
  ].join(', ');

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final muted = context.text.bodyMedium?.copyWith(
        color: context.colors.onSurfaceVariant,
      );

      Widget line(String label, Money amount, {bool strong = false}) {
        final text = amount.isPositive && label.startsWith('Rounded')
            ? '+${amount.format()}'
            : amount.format();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: strong ? context.text.bodyLarge : muted,
                  ),
                ),
                Text(
                  text,
                  style: context.amountStyle(
                    strong ? 17 : 15,
                    color: strong ? context.colors.primary : null,
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              0,
              AppSpacing.screen,
              AppSpacing.lg,
            ),
            children: [
              Text(
                isMe
                    ? 'How your share is worked out'
                    : 'How $name\'s share '
                          'is worked out',
                style: context.text.titleLarge,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                (isMe ? 'What you ordered' : 'What $name ordered')
                    .toUpperCase(),
                style: context.text.labelSmall,
              ),
              if (b.ownItems.isEmpty)
                Text('Nothing of their own', style: muted)
              else
                for (final item in b.ownItems) line(item.name, item.price),
              const Divider(height: AppSpacing.xl),
              if (shared.isPositive)
                line('Shared items (1 of $people parts)', b.sharedPart),
              line('Service and VAT on these', b.serviceAndVat),
              if (b.isException)
                line('Covered by the group', b.exceptionsPart)
              else if (b.exceptionsPart.isPositive)
                line(
                  'Covering $exceptionNames (1 of $payers parts)',
                  b.exceptionsPart,
                ),
              if (!b.rounding.isZero)
                line('Rounded to whole pounds', b.rounding),
              const Divider(height: AppSpacing.xl),
              line('Share', b.beforeDeposit),
              if (b.deposit.isPositive)
                line(
                  outing.paysInFull ? 'Paid before' : 'Deposit already paid',
                  -b.deposit,
                ),
              const SizedBox(height: AppSpacing.xs),
              line(
                b.toPay.isNegative ? 'The venue owes back' : 'Left to pay',
                b.toPay,
                strong: true,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Service is ${bill.servicePercent}% of the items, and VAT is '
                '${bill.vatPercent}% of items plus service. Each person pays '
                'them in proportion to what they ordered.',
                style: context.text.bodySmall,
              ),
            ],
          ),
        ),
      );
    },
  );
}

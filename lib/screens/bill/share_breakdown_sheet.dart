import 'package:flutter/material.dart';

import '../../logic/money.dart';
import '../../logic/split.dart';
import '../../models/models.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/flip_digits.dart';
import '../../widgets/person_avatar.dart';

/// Shows how [personId]'s share is worked out, step by step.
Future<void> showShareBreakdown(
  BuildContext context, {
  required Outing outing,
  required String personId,
}) {
  final bill = outing.bill;
  final b = explainShare(bill, personId);
  final name = outing.displayName(personId);
  final member = outing.member(personId);
  final isMe = personId == outing.currentUserId;
  final people = bill.personIds.length;
  final payers = people - bill.exceptionIds.length;
  final exceptionNames = [
    for (final id in bill.exceptionIds)
      '${outing.displayName(id)}\'s '
          '${(outing.exceptionReasons[id] ?? 'exception').toLowerCase()}',
  ].join(', ');

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: context.colors.surfaceContainerLowest,
    builder: (context) {
      final md = context.matchDay;
      final muted = context.text.bodyLarge?.copyWith(
        color: context.colors.onSurfaceVariant,
      );

      Widget line(String label, Money amount, {bool strong = false}) {
        final text = amount.isPositive && label.startsWith('Rounded')
            ? '+${amount.format()}'
            : amount.format();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: strong ? context.text.bodyLarge : muted,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  text,
                  style: context.amountStyle(
                    16,
                    weight: strong ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        );
      }

      // Numbered steps, in the order the share is added up.
      var step = 0;
      Widget heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Row(
          children: [
            _StepNumber(++step),
            const SizedBox(width: AppSpacing.sm),
            Text(
              text.toUpperCase(),
              semanticsLabel: text,
              style: context.overline(),
            ),
          ],
        ),
      );

      final title = isMe
          ? 'How your share is worked out'
          : 'How $name\'s share is worked out';
      final shareLabel = b.toPay.isNegative
          ? 'The venue owes back'
          : isMe
          ? 'Your share'
          : '$name\'s share';
      final toPay = b.toPay.format();

      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Row(
                children: [
                  PersonAvatar(
                    name: member.name,
                    colorIndex: member.colorIndex,
                    size: 52,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: context.amountStyle(24).copyWith(height: 1.1),
                        ),
                        Text(
                          'Added up in this order',
                          style: context.text.bodyMedium?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              heading(isMe ? 'What you ordered' : 'What $name ordered'),
              if (b.ownItems.isEmpty)
                Text('Nothing of their own', style: muted)
              else
                for (final item in b.ownItems) line(item.name, item.price),
              if (b.sharedPart.isPositive) ...[
                heading('Shared dishes'),
                line(
                  isMe
                      ? 'Your part of shared items'
                      : 'Their part of shared items',
                  b.sharedPart,
                ),
              ],
              heading('Service and VAT'),
              line('Service and VAT on these', b.serviceAndVat),
              if (b.isException || b.exceptionsPart.isPositive) ...[
                heading('Exceptions'),
                if (b.isException)
                  line('Covered by the group', b.exceptionsPart)
                else
                  line(
                    'Covering $exceptionNames (1 of $payers parts)',
                    b.exceptionsPart,
                  ),
              ],
              Divider(height: 20, color: md.line),
              if (!b.rounding.isZero)
                line('Rounded to whole pounds', b.rounding),
              line('Share', b.beforeDeposit, strong: true),
              if (b.deposit.isPositive)
                line(
                  outing.paysInFull ? 'Paid before' : 'Deposit already paid',
                  -b.deposit,
                ),
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: md.scoreboard,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        shareLabel.toUpperCase(),
                        semanticsLabel: shareLabel,
                        style: context.overline(color: md.scoreboardMuted),
                      ),
                    ),
                    FlipDigits(
                      toPay.replaceAll(' EGP', ''),
                      unit: 'EGP',
                      semanticsLabel: '$shareLabel $toPay',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Service is ${bill.servicePercent}% of the items, and VAT is '
                '${bill.vatPercent}% of items plus service. Each person pays '
                'them in proportion to what they ordered. Shares are rounded '
                'to whole pounds so they add up exactly to the bill.',
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('Got it'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The number of a step: amber on a small navy tile.
class _StepNumber extends StatelessWidget {
  const _StepNumber(this.number);

  final int number;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return ExcludeSemantics(
      child: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: md.scoreboard,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text('$number', style: context.amountStyle(14, color: md.amber)),
      ),
    );
  }
}

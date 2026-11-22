import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logic/money.dart';
import '../logic/split.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import 'scoreboard_panel.dart';

/// "How do you want to pay?" (change #29): asked first whenever a payment
/// is due (a deposit, a full prepayment or the final bill). Returns the
/// chosen method, or null when closed.
///
/// [cardNote] is the line under Card (e.g. "Earn 78 points"). Card is
/// greyed out when [cardAvailable] is false. Cash at the venue is offered
/// only when [allowCash] (the final bill; nothing is paid before the
/// booking at a venue whose policy is "Pay at the venue").
Future<PaymentMethod?> showPayMethodSheet(
  BuildContext context, {
  required String title,
  required Money amount,
  required bool allowCash,
  bool cardAvailable = true,
  String? cardNote,
}) {
  return showModalBottomSheet<PaymentMethod>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: context.colors.surfaceContainerLowest,
    builder: (context) {
      Widget option(
        PaymentMethod method,
        IconData icon,
        String label,
        String subtitle, {
        bool enabled = true,
      }) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: _MethodOption(
          icon: icon,
          label: label,
          subtitle: subtitle,
          onTap: enabled ? () => Navigator.pop(context, method) : null,
        ),
      );

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SheetTitle(title),
              const SizedBox(height: AppSpacing.sm),
              MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        'AMOUNT',
                        semanticsLabel: 'Amount',
                        style: context.overline(),
                      ),
                    ),
                    Text(amount.format(), style: context.amountStyle(26)),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              option(
                PaymentMethod.online,
                Icons.credit_card_outlined,
                'Card',
                cardAvailable
                    ? (cardNote ?? 'Pay now on the card page')
                    : "Card payments aren't set up yet",
                enabled: cardAvailable,
              ),
              option(
                PaymentMethod.instapay,
                Icons.account_balance_outlined,
                'InstaPay',
                'Send it to the venue; the venue confirms',
              ),
              if (allowCash)
                option(
                  PaymentMethod.cash,
                  Icons.payments_outlined,
                  'Cash at the venue',
                  'Pay there; the venue confirms',
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// The InstaPay step: where to send [amount] and "Yes, I sent it".
/// Returns true when the member says they sent it.
Future<bool> showInstapaySheet(
  BuildContext context, {
  required String title,
  required Money amount,
  required String? address,
  required String note,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: context.colors.surfaceContainerLowest,
    builder: (context) {
      final sum = amount.format();
      final steps = [
        'Open your bank or InstaPay app.',
        address == null
            ? 'Ask the venue for their InstaPay address and send $sum.'
            : 'Send $sum to the address above.',
        'Tap “Yes, I sent it”. The venue confirms when it arrives.',
      ];
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SheetTitle(title),
              const SizedBox(height: AppSpacing.md),
              InstapayNote(address: address, amount: amount),
              const SizedBox(height: 14),
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _StepNumber(i + 1),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(steps[i], style: context.text.bodyLarge),
                        ),
                      ),
                    ],
                  ),
                ),
              _Banner(icon: Icons.info_outline, text: note),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Yes, I sent it'),
              ),
              const SizedBox(height: 2),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  textStyle: context.text.labelLarge,
                ),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Choose another way'),
              ),
            ],
          ),
        ),
      );
    },
  );
  return result ?? false;
}

/// Where to send the InstaPay transfer: a scoreboard with the exact amount
/// and, when the venue has set it, the address with a Copy button.
class InstapayNote extends StatelessWidget {
  const InstapayNote({super.key, required this.address, required this.amount});

  final String? address;
  final Money amount;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final address = this.address;
    return ScoreboardPanel(
      label: 'Send exactly',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                amount.format(),
                style: context.amountStyle(40, color: md.amber),
              ),
              const SizedBox(height: AppSpacing.md),
              if (address == null)
                Text(
                  'Ask the venue for their InstaPay address, send '
                  '${amount.format()}, then tap below.',
                  style: context.text.bodyLarge?.copyWith(
                    color: md.onScoreboard,
                  ),
                )
              else
                Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
                  decoration: BoxDecoration(
                    color: md.onScoreboard.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          address,
                          style: context.amountStyle(
                            19,
                            color: md.onScoreboard,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy the InstaPay address',
                        color: md.onScoreboard,
                        icon: const Icon(Icons.content_copy_outlined),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: address));
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(content: Text('Address copied.')),
                            );
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A sheet title in condensed type.
class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(title, style: context.amountStyle(26).copyWith(height: 1.1));
  }
}

/// One way to pay: an icon on a navy tile, the name and a line under it.
/// Tapping it chooses it; null [onTap] greys it out.
class _MethodOption extends StatelessWidget {
  const _MethodOption({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final enabled = onTap != null;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: md.line, width: 1.5),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        color: context.colors.surfaceContainerLowest,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Opacity(
            opacity: enabled ? 1 : .6,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: md.scoreboard,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, color: md.amber),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: context.text.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            subtitle,
                            style: context.text.bodyMedium?.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Icon(
                      Icons.chevron_right,
                      color: context.colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A numbered step: amber number on a small navy tile.
class _StepNumber extends StatelessWidget {
  const _StepNumber(this.number);

  final int number;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: md.scoreboard,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text('$number', style: context.amountStyle(16, color: md.amber)),
    );
  }
}

/// An amber note with an icon.
class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});

  final IconData icon;
  final String text;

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
          Icon(icon, size: 20, color: md.amberText),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: context.text.bodyMedium)),
        ],
      ),
    );
  }
}

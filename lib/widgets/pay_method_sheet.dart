import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logic/money.dart';
import '../logic/split.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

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
    builder: (context) {
      Widget option(
        PaymentMethod method,
        IconData icon,
        String label,
        String subtitle, {
        bool enabled = true,
      }) => ListTile(
        minTileHeight: AppSizes.listRowHeight,
        contentPadding: EdgeInsets.zero,
        enabled: enabled,
        leading: Icon(icon),
        title: Text(label),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.pop(context, method),
      );

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            0,
            AppSpacing.screen,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: context.text.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              MergeSemantics(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Amount',
                        style: context.text.bodyMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(amount.format(), style: context.amountStyle(15)),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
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
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.md),
            InstapayNote(address: address, amount: amount),
            const SizedBox(height: AppSpacing.sm),
            Text(note, style: context.text.bodySmall),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                    ),
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Yes, I sent it'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return result ?? false;
}

/// Where to send the InstaPay transfer, when the venue has set it, with a
/// button to copy the address.
class InstapayNote extends StatelessWidget {
  const InstapayNote({super.key, required this.address, required this.amount});

  final String? address;
  final Money amount;

  @override
  Widget build(BuildContext context) {
    final address = this.address;
    if (address == null) {
      return Text(
        'Ask the venue for their InstaPay address, send ${amount.format()}, '
        'then tap below.',
        style: context.text.bodyMedium,
      );
    }
    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'Send ${amount.format()} to '),
                TextSpan(
                  text: address,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const TextSpan(text: ', then tap below.'),
              ],
            ),
            style: context.text.bodyMedium,
          ),
        ),
        IconButton(
          tooltip: 'Copy the InstaPay address',
          icon: const Icon(Icons.copy_outlined),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: address));
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('Address copied.')));
          },
        ),
      ],
    );
  }
}

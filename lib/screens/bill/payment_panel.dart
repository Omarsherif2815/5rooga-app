import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../logic/money.dart';
import '../../logic/split.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/user_provider.dart';
import '../../services/backend_api.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/confirm_sheet.dart';
import '../../providers/payments_provider.dart';

/// The bottom panel: a one-line summary of how you'll pay (Online or Cash,
/// points) that opens up when you tap "Change", and the Pay button.
class PaymentPanel extends StatefulWidget {
  const PaymentPanel({super.key, required this.outingId});

  final String outingId;

  @override
  State<PaymentPanel> createState() => _PaymentPanelState();
}

class _PaymentPanelState extends State<PaymentPanel> {
  var _expanded = false;

  String get outingId => widget.outingId;

  @override
  Widget build(BuildContext context) {
    final payments = context.watch<PaymentsProvider>();
    final state = payments.choiceFor(outingId);
    final points = context.watch<UserProvider>().points;
    final outing = context.watch<OutingsProvider>().byId(outingId);
    final myStatus = outing.statusOf(outing.currentUserId);
    final hasPaid = myStatus != PaymentStatus.notPaid;
    final quote = state.payment ?? payments.quote(outingId);
    final isLight = context.theme.brightness == Brightness.light;
    final isCash = state.method == PaymentMethod.cash;
    final busy = payments.isPaying(outingId);
    final onlineAvailable = payments.onlineAvailable;

    final redeemable = PointsRules.redeemable(
      share: quote.share,
      balance: points,
    );
    final canUsePoints = !hasPaid && !isCash && redeemable > 0;

    Widget shell(Widget child) => Material(
      color: context.colors.surface,
      elevation: isLight ? 8 : 0,
      shadowColor: context.colors.onSurface.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
        side: isLight
            ? BorderSide.none
            : BorderSide(color: context.colors.outlineVariant),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: child,
        ),
      ),
    );

    // Live, paying opens once the organizer has closed the bill.
    if (!hasPaid && !payments.canPay(outingId)) {
      return shell(_WaitingForBill(outing: outing));
    }

    return shell(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!hasPaid)
            _Summary(
              isCash: isCash,
              onlineAvailable: onlineAvailable,
              pointsUsed: canUsePoints && state.usePoints ? redeemable : 0,
              expanded: _expanded,
              onToggle: () => setState(() => _expanded = !_expanded),
            ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: !_expanded || hasPaid
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: AppSpacing.sm),
                      SegmentedButton<PaymentMethod>(
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          minimumSize: const Size.fromHeight(
                            AppSizes.buttonHeight,
                          ),
                        ),
                        segments: [
                          ButtonSegment(
                            value: PaymentMethod.online,
                            label: const Text('Online'),
                            icon: const Icon(Icons.credit_card_outlined),
                            enabled: onlineAvailable,
                          ),
                          const ButtonSegment(
                            value: PaymentMethod.cash,
                            label: Text('Cash'),
                            icon: Icon(Icons.payments_outlined),
                          ),
                        ],
                        selected: {state.method},
                        onSelectionChanged: hasPaid || busy
                            ? null
                            : (selection) => payments.selectMethod(
                                outingId,
                                selection.first,
                              ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: const _PointsCoin(),
                        title: Text(
                          redeemable > 0
                              ? 'Use $redeemable points '
                                    '(${(-PointsRules.discountFor(redeemable)).format()})'
                              : 'Use points',
                        ),
                        subtitle: Text(
                          _pointsSubtitle(
                            isCash: isCash,
                            balance: points,
                            redeemable: redeemable,
                          ),
                        ),
                        value: canUsePoints && state.usePoints,
                        onChanged: canUsePoints && !busy
                            ? (v) => payments.setUsePoints(outingId, v)
                            : null,
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(AppSizes.payButtonHeight),
            ),
            onPressed: hasPaid || busy || !quote.share.isPositive
                ? null
                : () => _pay(context, payments),
            child: Text(busy ? 'Paying…' : _payLabel(quote, myStatus)),
          ),
        ],
      ),
    );
  }

  static String _pointsSubtitle({
    required bool isCash,
    required int balance,
    required int redeemable,
  }) {
    if (isCash) return 'Points work with online payments only';
    if (redeemable == 0 && balance < PointsRules.pointsPerBlock) {
      return 'Balance $balance points · use them from '
          '${PointsRules.pointsPerBlock}';
    }
    return 'Balance $balance points';
  }

  static String _payLabel(PaymentQuote quote, PaymentStatus status) {
    final amount = quote.amountToPay.format();
    switch (status) {
      case PaymentStatus.cashPending:
        return 'Cash pending · venue to confirm';
      case PaymentStatus.paidCash:
        return 'Paid in cash';
      case PaymentStatus.paidOnline:
        return 'Paid $amount online';
      case PaymentStatus.notPaid:
        break;
    }
    if (!quote.share.isPositive) return 'Nothing to pay';
    if (quote.method == PaymentMethod.cash) return 'Pay $amount in cash';
    if (quote.pointsEarned == 0) return 'Pay $amount';
    return 'Pay $amount · earn ${quote.pointsEarned} points';
  }

  Future<void> _pay(BuildContext context, PaymentsProvider payments) async {
    final quote = payments.quote(outingId);
    final isCash = quote.method == PaymentMethod.cash;
    final ok = await showConfirmSheet(
      context,
      title: isCash ? 'Pay in cash?' : 'Pay your share?',
      lines: [
        ('Your share', quote.share.format()),
        if (quote.pointsUsed > 0)
          ('${quote.pointsUsed} points', (-quote.discount).format()),
        (
          isCash ? 'Pay at the venue' : 'You pay now',
          quote.amountToPay.format(),
        ),
        if (quote.pointsEarned > 0)
          ('Points you earn', '+${quote.pointsEarned}'),
      ],
      note: isCash
          ? 'Your status shows "Cash pending" until the venue confirms.'
          : 'Demo payment: no real money moves.',
      confirmLabel: isCash ? 'Yes, cash' : 'Pay ${quote.amountToPay.format()}',
    );
    if (!ok || !context.mounted) return;
    final PaymentQuote paid;
    try {
      paid = await payments.pay(outingId);
    } on BackendException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!context.mounted) return;
    HapticFeedback.mediumImpact();
    final Money amount = paid.amountToPay;
    final message = paid.method == PaymentMethod.cash
        ? 'Pay ${amount.format()} in cash. The venue will confirm it.'
        : 'Paid ${amount.format()}. You earned ${paid.pointsEarned} points.';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Shown instead of the payment choices while the bill isn't closed yet.
class _WaitingForBill extends StatelessWidget {
  const _WaitingForBill({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final text = outing.isOrganizer
        ? 'Paying opens once the bill is closed.'
        : 'Waiting for ${outing.member(outing.organizerId).name} to close '
              'the bill. You can pay then.';
    return Row(
      children: [
        Icon(Icons.schedule, color: context.colors.onSurfaceVariant),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: Text(text, style: context.text.bodyLarge)),
      ],
    );
  }
}

/// The brass coin next to the points switch.
class _PointsCoin extends StatelessWidget {
  const _PointsCoin();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: context.appColors.brassContainer,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.toll_outlined,
          size: 20,
          color: context.appColors.onBrassContainer,
        ),
      ),
    );
  }
}

/// One line saying how you'll pay, with "Change" to open the options.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.isCash,
    required this.onlineAvailable,
    required this.pointsUsed,
    required this.expanded,
    required this.onToggle,
  });

  final bool isCash;
  final bool onlineAvailable;
  final int pointsUsed;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final text = !onlineAvailable
        ? "Paying cash at the venue. Online payments aren't set up yet."
        : isCash
        ? 'Paying cash at the venue'
        : pointsUsed > 0
        ? 'Paying online · using $pointsUsed points'
        : 'Paying online';
    return Row(
      children: [
        Icon(
          isCash ? Icons.payments_outlined : Icons.credit_card_outlined,
          color: context.colors.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: Text(text, style: context.text.bodyLarge)),
        TextButton(
          onPressed: onToggle,
          child: Text(
            expanded ? 'Done' : 'Change',
            semanticsLabel: expanded
                ? 'Done choosing how to pay'
                : 'Change how you pay',
          ),
        ),
      ],
    );
  }
}

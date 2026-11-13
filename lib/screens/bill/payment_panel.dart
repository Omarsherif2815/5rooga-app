import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../logic/money.dart';
import '../../logic/split.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/user_provider.dart';
import '../../providers/venues_provider.dart';
import '../../services/backend_api.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/confirm_sheet.dart';
import '../../providers/payments_provider.dart';

/// The bottom panel: a one-line summary of how you'll pay (Card, InstaPay
/// or Cash, points) that opens up when you tap "Change", and the Pay button.
/// While a card payment is open in the browser it says "Waiting for the
/// payment…" until the outing shows it paid.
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
    final isCard = state.method == PaymentMethod.online;
    final waiting = !hasPaid && payments.isWaiting(outingId);
    final busy = payments.isPaying(outingId) || waiting;
    final onlineAvailable = payments.onlineAvailable;
    // The venue's InstaPay address: its current settings, else the copy
    // the outing keeps.
    final venueId = outing.venueId;
    final venue = venueId == null
        ? null
        : context.watch<VenuesProvider?>()?.tryById(venueId);
    final instapay = venue?.instapay ?? outing.venue?.instapay;

    final redeemable = PointsRules.redeemable(
      share: quote.share,
      balance: points,
    );
    final canUsePoints = !hasPaid && isCard && redeemable > 0;

    Widget shell(Widget child) => Material(
      color: context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
        side: BorderSide(color: context.colors.outlineVariant),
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
          if (waiting)
            _WaitingForCard(onCancel: () => payments.stopWaiting(outingId))
          else if (!hasPaid)
            _Summary(
              method: state.method,
              onlineAvailable: onlineAvailable,
              pointsUsed: canUsePoints && state.usePoints ? redeemable : 0,
              expanded: _expanded,
              onToggle: () => setState(() => _expanded = !_expanded),
            ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: !_expanded || hasPaid || waiting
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
                            label: const Text('Card'),
                            enabled: onlineAvailable,
                          ),
                          const ButtonSegment(
                            value: PaymentMethod.instapay,
                            label: Text('InstaPay'),
                          ),
                          const ButtonSegment(
                            value: PaymentMethod.cash,
                            label: Text('Cash'),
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
                            isCard: isCard,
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
          if (!hasPaid &&
              !waiting &&
              state.method == PaymentMethod.instapay) ...[
            const SizedBox(height: AppSpacing.sm),
            _InstapayNote(address: instapay, amount: quote.amountToPay),
          ],
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(AppSizes.payButtonHeight),
            ),
            onPressed: hasPaid || busy || !quote.share.isPositive
                ? null
                : () => _pay(context, payments),
            child: Text(
              waiting
                  ? 'Waiting for the payment…'
                  : busy
                  ? 'Opening the card page…'
                  : _payLabel(quote, myStatus),
            ),
          ),
        ],
      ),
    );
  }

  static String _pointsSubtitle({
    required bool isCard,
    required int balance,
    required int redeemable,
  }) {
    if (!isCard) return 'Points work with card payments only';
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
      case PaymentStatus.instapayPending:
        return 'InstaPay pending · venue to confirm';
      case PaymentStatus.paidInstapay:
        return 'Paid by InstaPay';
      case PaymentStatus.paidOnline:
        return 'Paid $amount by card';
      case PaymentStatus.notPaid:
        break;
    }
    if (!quote.share.isPositive) return 'Nothing to pay';
    return switch (quote.method) {
      PaymentMethod.cash => 'Pay $amount in cash',
      PaymentMethod.instapay => 'Paid $amount by InstaPay',
      PaymentMethod.online when quote.pointsEarned == 0 => 'Pay $amount',
      PaymentMethod.online => 'Pay $amount · earn ${quote.pointsEarned} points',
    };
  }

  Future<void> _pay(BuildContext context, PaymentsProvider payments) async {
    final quote = payments.quote(outingId);
    final method = quote.method;
    final live = context.read<OutingsProvider>().isLive;
    final amount = quote.amountToPay.format();
    final ok = await showConfirmSheet(
      context,
      title: switch (method) {
        PaymentMethod.cash => 'Pay in cash?',
        PaymentMethod.instapay => 'Paid by InstaPay?',
        PaymentMethod.online => 'Pay your share by card?',
      },
      lines: [
        ('Your share', quote.share.format()),
        if (quote.pointsUsed > 0)
          ('${quote.pointsUsed} points', (-quote.discount).format()),
        (
          switch (method) {
            PaymentMethod.cash => 'Pay at the venue',
            PaymentMethod.instapay => 'You sent by InstaPay',
            PaymentMethod.online => 'You pay now',
          },
          amount,
        ),
        if (quote.pointsEarned > 0)
          ('Points you earn', '+${quote.pointsEarned}'),
      ],
      note: switch (method) {
        PaymentMethod.cash =>
          'Your status shows "Cash pending" until the venue confirms.',
        PaymentMethod.instapay =>
          'Your status shows "InstaPay pending" until the venue confirms '
              'the transfer.',
        PaymentMethod.online when live =>
          "Opens Paymob's card page in your browser. Test mode: use a test "
              'card, no real money moves.',
        PaymentMethod.online => 'Demo payment: no real money moves.',
      },
      confirmLabel: switch (method) {
        PaymentMethod.cash => 'Yes, cash',
        PaymentMethod.instapay => 'Yes, I sent it',
        PaymentMethod.online => 'Pay $amount',
      },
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
    if (payments.isWaiting(outingId)) return; // the card page is open
    HapticFeedback.mediumImpact();
    final Money sum = paid.amountToPay;
    final message = switch (paid.method) {
      PaymentMethod.cash =>
        'Pay ${sum.format()} in cash. The venue will confirm it.',
      PaymentMethod.instapay =>
        'The venue will confirm your InstaPay transfer.',
      PaymentMethod.online =>
        'Paid ${sum.format()}. You earned ${paid.pointsEarned} points.',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// While the Paymob card page is open: the payment shows here by itself
/// once Paymob has told the backend.
class _WaitingForCard extends StatelessWidget {
  const _WaitingForCard({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.credit_card_outlined,
              color: context.colors.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'Finish paying on the card page. This shows "Paid" by itself.',
                style: context.text.bodyLarge,
              ),
            ),
            TextButton(
              onPressed: onCancel,
              child: const Text(
                'Cancel',
                semanticsLabel: 'Stop waiting for the card payment',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        const LinearProgressIndicator(
          semanticsLabel: 'Waiting for the payment',
        ),
      ],
    );
  }
}

/// Where to send the InstaPay transfer, when the venue has set it.
class _InstapayNote extends StatelessWidget {
  const _InstapayNote({required this.address, required this.amount});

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
    required this.method,
    required this.onlineAvailable,
    required this.pointsUsed,
    required this.expanded,
    required this.onToggle,
  });

  final PaymentMethod method;
  final bool onlineAvailable;
  final int pointsUsed;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final text = switch (method) {
      PaymentMethod.cash when !onlineAvailable =>
        "Paying cash at the venue. Card payments aren't set up yet.",
      PaymentMethod.cash => 'Paying cash at the venue',
      PaymentMethod.instapay => 'Paying by InstaPay',
      PaymentMethod.online when pointsUsed > 0 =>
        'Paying by card · using $pointsUsed points',
      PaymentMethod.online => 'Paying by card',
    };
    return Row(
      children: [
        Icon(switch (method) {
          PaymentMethod.online => Icons.credit_card_outlined,
          PaymentMethod.instapay => Icons.account_balance_outlined,
          PaymentMethod.cash => Icons.payments_outlined,
        }, color: context.colors.onSurfaceVariant),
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

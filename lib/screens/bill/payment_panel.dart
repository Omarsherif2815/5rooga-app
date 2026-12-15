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
import '../../widgets/amount_text.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/pay_method_sheet.dart';
import '../../providers/payments_provider.dart';

/// The bottom panel: the points switch (card only) and the Pay button,
/// which first asks how to pay (Card, InstaPay or Cash at the venue,
/// change #29) and then opens the matching step. While a card payment is
/// open in the browser it says "Waiting for the payment…" until the outing
/// shows it paid.
class PaymentPanel extends StatefulWidget {
  const PaymentPanel({super.key, required this.outingId});

  final String outingId;

  @override
  State<PaymentPanel> createState() => _PaymentPanelState();
}

class _PaymentPanelState extends State<PaymentPanel> {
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

    final md = context.matchDay;
    Widget shell(Widget child) => Material(
      color: context.colors.surfaceContainerLowest,
      shape: Border(top: BorderSide(color: md.line)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: child,
        ),
      ),
    );

    // Live, paying opens once the organizer has closed the bill. Once it is
    // closed (or settled), someone with nothing to pay sees why instead.
    if (!hasPaid && !payments.canPay(outingId) && outing.closedBill == null) {
      return shell(_WaitingForBill(outing: outing));
    }

    final showPoints =
        !waiting && !hasPaid && onlineAvailable && quote.share.isPositive;
    return shell(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (waiting) ...[
            _WaitingForCard(onCancel: () => payments.stopWaiting(outingId)),
            const SizedBox(height: AppSpacing.md),
          ] else if (showPoints) ...[
            // Points work with a card only; how to pay is asked next.
            _PointsCard(
              balance: points,
              redeemable: redeemable,
              on: redeemable > 0 && state.usePoints,
              onChanged: redeemable > 0 && !busy
                  ? (v) => payments.setUsePoints(outingId, v)
                  : null,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Row(
            children: [
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'YOUR SHARE',
                      semanticsLabel: 'Your share',
                      style: context.overline(),
                    ),
                    AmountText(quote.share, size: 30),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: md.amber,
                    foregroundColor: MatchDayColors.ink,
                  ),
                  onPressed: hasPaid || busy || !quote.share.isPositive
                      ? null
                      : () => _pay(context, payments, instapay),
                  child: Text(
                    waiting
                        ? 'Waiting for the payment…'
                        : busy
                        ? 'Opening the card page…'
                        : _payLabel(
                            quote,
                            myStatus,
                            venueName: outing.likelyVenue.name,
                          ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String pointsSubtitle({
    required int balance,
    required int redeemable,
  }) {
    const block = PointsRules.pointsPerBlock;
    final value = PointsRules.blockValue.format();
    if (redeemable == 0) {
      return 'You have $balance points. Every $block points take $value off; '
          'you can use them once you have $block. Card payments only.';
    }
    return 'You have $balance points. Turn this on to use $redeemable of them '
        'and take ${PointsRules.discountFor(redeemable).format()} off '
        '(every $block points = $value). Card payments only.';
  }

  static String _payLabel(
    PaymentQuote quote,
    PaymentStatus status, {
    required String venueName,
  }) {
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
        return 'Paid ${quote.amountToPay.format()} by card';
      case PaymentStatus.notPaid:
        break;
    }
    if (quote.share.isNegative) {
      return '$venueName owes you ${(-quote.share).format()}';
    }
    if (!quote.share.isPositive) return 'Nothing to pay';
    return 'Pay my share';
  }

  /// Change #29: first "How do you want to pay?", then the matching step
  /// (the card confirmation, the InstaPay address, or cash).
  Future<void> _pay(
    BuildContext context,
    PaymentsProvider payments,
    String? instapay,
  ) async {
    final card = payments.quote(outingId, method: PaymentMethod.online);
    final method = await showPayMethodSheet(
      context,
      title: 'How do you want to pay?',
      amount: card.share,
      allowCash: true,
      cardAvailable: payments.onlineAvailable,
      cardNote: card.pointsUsed > 0
          ? '${card.amountToPay.format()} with ${card.pointsUsed} points'
                ' · earn ${card.pointsEarned} points'
          : card.pointsEarned > 0
          ? 'Pay now · earn ${card.pointsEarned} points'
          : null,
    );
    if (method == null || !context.mounted) return;
    payments.selectMethod(outingId, method);
    final quote = payments.quote(outingId);
    final live = context.read<OutingsProvider>().isLive;
    final amount = quote.amountToPay.format();
    final bool ok;
    if (method == PaymentMethod.instapay) {
      ok = await showInstapaySheet(
        context,
        title: 'Pay by InstaPay',
        amount: quote.amountToPay,
        address: instapay,
        note:
            'Your status shows "InstaPay pending" until the venue confirms '
            'the transfer.',
      );
    } else {
      final cash = method == PaymentMethod.cash;
      ok = await showConfirmSheet(
        context,
        title: cash ? 'Pay in cash?' : 'Pay your share by card?',
        lines: [
          ('Your share', quote.share.format()),
          if (quote.pointsUsed > 0)
            ('${quote.pointsUsed} points', (-quote.discount).format()),
          (cash ? 'Pay at the venue' : 'You pay now', amount),
          if (quote.pointsEarned > 0)
            ('Points you earn', '+${quote.pointsEarned}'),
        ],
        note: cash
            ? 'Your status shows "Cash pending" until the venue confirms.'
            : live
            ? "Opens Paymob's card page in your browser. Test mode: use a "
                  'test card, no real money moves.'
            : 'Demo payment: no real money moves.',
        confirmLabel: cash ? 'Yes, cash' : 'Pay $amount',
      );
    }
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

/// "Use points": the balance, the 100-point blocks, what they take off
/// (card only), and the switch.
class _PointsCard extends StatelessWidget {
  const _PointsCard({
    required this.balance,
    required this.redeemable,
    required this.on,
    required this.onChanged,
  });

  final int balance;
  final int redeemable;
  final bool on;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final used = on ? redeemable : 0;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: md.amberTint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Use points',
                          style: context.text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (used > 0)
                        Text(
                          (-PointsRules.discountFor(used)).format(),
                          style: context.amountStyle(20, color: md.amberText),
                        ),
                    ],
                  ),
                  Text(
                    _PaymentPanelState.pointsSubtitle(
                      balance: balance,
                      redeemable: redeemable,
                    ),
                    style: context.text.bodyMedium?.copyWith(
                      color: md.amberText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _PointBlocks(balance: balance, used: used),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Switch(value: on, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// The balance drawn as blocks of 100 (the used ones filled amber) and the
/// rest. Decorative: the text next to it says the same.
class _PointBlocks extends StatelessWidget {
  const _PointBlocks({required this.balance, required this.used});

  final int balance;
  final int used;

  // More blocks than this are summed up as "+N".
  static const _maxBlocks = 4;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    const block = PointsRules.pointsPerBlock;
    final full = balance ~/ block;
    final rest = balance % block;
    final usedBlocks = used ~/ block;
    final shown = full.clamp(0, _maxBlocks);

    Widget tile(String text, {required bool filled}) => Container(
      width: 46,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? md.amber : null,
        borderRadius: BorderRadius.circular(6),
        border: filled ? null : Border.all(color: md.amberText, width: 1.5),
      ),
      child: Text(
        text,
        style: context.amountStyle(
          14,
          color: filled ? MatchDayColors.ink : md.amberText,
        ),
      ),
    );

    return ExcludeSemantics(
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var i = 0; i < shown; i++)
            tile('$block', filled: i < usedBlocks),
          if (full > _maxBlocks)
            tile('+${full - _maxBlocks}', filled: false)
          else if (rest > 0)
            tile('$rest', filled: false),
        ],
      ),
    );
  }
}

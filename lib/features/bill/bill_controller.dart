import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/split/split.dart';
import '../../data/models.dart';
import '../../data/outings_provider.dart';
import '../../data/user_provider.dart';

/// The split of one outing's bill. Updates when someone pays a deposit.
final billSplitProvider = Provider.family<BillSplit, String>(
  (ref, outingId) => splitBill(ref.watch(outingProvider(outingId)).bill),
);

/// The current user's choices in the payment panel. Whether they have paid
/// is stored on the outing (so the venue sees it too).
class BillPaymentState {
  const BillPaymentState({
    required this.method,
    required this.usePoints,
    this.payment,
  });

  final PaymentMethod method;
  final bool usePoints;

  /// The payment the user made on this screen, if any.
  final PaymentQuote? payment;

  BillPaymentState copyWith({
    PaymentMethod? method,
    bool? usePoints,
    PaymentQuote? payment,
  }) {
    return BillPaymentState(
      method: method ?? this.method,
      usePoints: usePoints ?? this.usePoints,
      payment: payment ?? this.payment,
    );
  }
}

/// The payment panel's state, one per outing.
final billPaymentProvider =
    NotifierProvider.family<BillPaymentController, BillPaymentState, String>(
      BillPaymentController.new,
    );

class BillPaymentController extends Notifier<BillPaymentState> {
  BillPaymentController(this.outingId);

  final String outingId;

  @override
  BillPaymentState build() =>
      const BillPaymentState(method: PaymentMethod.online, usePoints: true);

  Outing get _outing => ref.read(outingProvider(outingId));

  /// The current user's payment status, as stored on the outing.
  PaymentStatus get myStatus => _outing.statusOf(_outing.currentUserId);

  bool get hasPaid => myStatus != PaymentStatus.notPaid;

  /// The current user's share after deposits.
  Money get myShare => ref
      .read(billSplitProvider(outingId))
      .shareOf(_outing.currentUserId)
      .toPay;

  /// The user's points right now.
  int get pointsBalance => ref.read(currentUserProvider).points;

  /// What paying now would cost and earn.
  PaymentQuote get quote => quotePayment(
    share: myShare,
    method: state.method,
    pointsBalance: pointsBalance,
    usePoints: state.usePoints,
  );

  void selectMethod(PaymentMethod method) {
    if (hasPaid) return;
    state = state.copyWith(
      method: method,
      // Points only work online, so Cash turns them off.
      usePoints: method == PaymentMethod.cash ? false : state.usePoints,
    );
  }

  void setUsePoints(bool value) {
    if (hasPaid || state.method == PaymentMethod.cash) return;
    state = state.copyWith(usePoints: value);
  }

  /// Fake payment: updates the status on the outing, and the user's points
  /// when online. Returns the quote that was paid.
  PaymentQuote pay() {
    final paid = quote;
    if (hasPaid || !paid.share.isPositive) return paid;
    final online = paid.method == PaymentMethod.online;
    ref
        .read(outingsProvider.notifier)
        .setMyPayment(
          outingId,
          online ? PaymentStatus.paidOnline : PaymentStatus.cashPending,
        );
    state = state.copyWith(payment: paid);
    if (online) {
      ref
          .read(currentUserProvider.notifier)
          .applyPoints(used: paid.pointsUsed, earned: paid.pointsEarned);
    }
    return paid;
  }
}

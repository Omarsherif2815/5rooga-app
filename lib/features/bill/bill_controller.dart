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

/// The current user's choices in the payment panel.
class BillPaymentState {
  const BillPaymentState({
    required this.method,
    required this.usePoints,
    required this.myStatus,
    this.payment,
  });

  final PaymentMethod method;
  final bool usePoints;
  final PaymentStatus myStatus;

  /// The payment the user made on this screen, if any.
  final PaymentQuote? payment;

  bool get hasPaid => myStatus != PaymentStatus.notPaid;

  BillPaymentState copyWith({
    PaymentMethod? method,
    bool? usePoints,
    PaymentStatus? myStatus,
    PaymentQuote? payment,
  }) {
    return BillPaymentState(
      method: method ?? this.method,
      usePoints: usePoints ?? this.usePoints,
      myStatus: myStatus ?? this.myStatus,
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
  BillPaymentState build() {
    // read, not watch: paying a deposit must not reset the payment panel.
    final outing = ref.read(outingProvider(outingId));
    return BillPaymentState(
      method: PaymentMethod.online,
      usePoints: true,
      myStatus: outing.statusOf(outing.currentUserId),
    );
  }

  /// The current user's share after deposits.
  Money get myShare {
    final outing = ref.read(outingProvider(outingId));
    return ref
        .read(billSplitProvider(outingId))
        .shareOf(outing.currentUserId)
        .toPay;
  }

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
    if (state.hasPaid) return;
    state = state.copyWith(
      method: method,
      // Points only work online, so Cash turns them off.
      usePoints: method == PaymentMethod.cash ? false : state.usePoints,
    );
  }

  void setUsePoints(bool value) {
    if (state.hasPaid || state.method == PaymentMethod.cash) return;
    state = state.copyWith(usePoints: value);
  }

  /// Fake payment: updates the status, and the user's points when online.
  /// Returns the quote that was paid.
  PaymentQuote pay() {
    final paid = quote;
    if (state.hasPaid || !paid.share.isPositive) return paid;
    state = state.copyWith(
      myStatus: paid.method == PaymentMethod.online
          ? PaymentStatus.paidOnline
          : PaymentStatus.cashPending,
      payment: paid,
    );
    if (paid.method == PaymentMethod.online) {
      ref
          .read(currentUserProvider.notifier)
          .applyPoints(used: paid.pointsUsed, earned: paid.pointsEarned);
    }
    return paid;
  }
}

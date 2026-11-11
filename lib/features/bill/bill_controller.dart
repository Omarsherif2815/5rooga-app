import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/split/split.dart';
import '../../data/models.dart';
import '../../data/outing_provider.dart';

/// The split of the outing's bill. Updates when someone pays a deposit.
final billSplitProvider = Provider<BillSplit>(
  (ref) => splitBill(ref.watch(outingProvider).bill),
);

/// The current user's choices in the payment panel.
class BillPaymentState {
  const BillPaymentState({
    required this.method,
    required this.usePoints,
    required this.myStatus,
    required this.pointsBalance,
    this.payment,
  });

  final PaymentMethod method;
  final bool usePoints;
  final PaymentStatus myStatus;
  final int pointsBalance;

  /// The payment the user made on this screen, if any.
  final PaymentQuote? payment;

  bool get hasPaid => myStatus != PaymentStatus.notPaid;

  BillPaymentState copyWith({
    PaymentMethod? method,
    bool? usePoints,
    PaymentStatus? myStatus,
    int? pointsBalance,
    PaymentQuote? payment,
  }) {
    return BillPaymentState(
      method: method ?? this.method,
      usePoints: usePoints ?? this.usePoints,
      myStatus: myStatus ?? this.myStatus,
      pointsBalance: pointsBalance ?? this.pointsBalance,
      payment: payment ?? this.payment,
    );
  }
}

final billPaymentProvider =
    NotifierProvider<BillPaymentController, BillPaymentState>(
      BillPaymentController.new,
    );

class BillPaymentController extends Notifier<BillPaymentState> {
  @override
  BillPaymentState build() {
    // read, not watch: paying a deposit must not reset the payment panel.
    final outing = ref.read(outingProvider);
    return BillPaymentState(
      method: PaymentMethod.online,
      usePoints: true,
      myStatus: outing.statusOf(outing.currentUserId),
      pointsBalance: outing.pointsBalance,
    );
  }

  /// The current user's share after deposits.
  Money get myShare {
    final outing = ref.read(outingProvider);
    return ref.read(billSplitProvider).shareOf(outing.currentUserId).toPay;
  }

  /// What paying now would cost and earn.
  PaymentQuote get quote => quotePayment(
    share: myShare,
    method: state.method,
    pointsBalance: state.pointsBalance,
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

  /// Fake payment: just updates the status (and points when online).
  /// Returns the quote that was paid.
  PaymentQuote pay() {
    final paid = quote;
    if (state.hasPaid || !paid.share.isPositive) return paid;
    state = state.copyWith(
      myStatus: paid.method == PaymentMethod.online
          ? PaymentStatus.paidOnline
          : PaymentStatus.cashPending,
      pointsBalance: state.pointsBalance - paid.pointsUsed + paid.pointsEarned,
      payment: paid,
    );
    return paid;
  }
}

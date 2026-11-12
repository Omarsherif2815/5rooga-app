import 'package:flutter/foundation.dart';

import '../logic/money.dart';
import '../logic/split.dart';
import '../models/models.dart';
import 'outings_provider.dart';
import 'user_provider.dart';

/// The current user's choices in one outing's payment panel. Whether they
/// have paid is stored on the outing (so the venue sees it too).
class BillPaymentState {
  const BillPaymentState({
    this.method = PaymentMethod.online,
    this.usePoints = true,
    this.payment,
  });

  final PaymentMethod method;
  final bool usePoints;

  /// The payment the user made, if any (so the panel can keep showing it).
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

/// Paying your share of a bill: the panel's choices for each outing, and
/// the (fake, until phase 4) payment itself.
class PaymentsProvider extends ChangeNotifier {
  PaymentsProvider({required this.outings, required this.user});

  final OutingsProvider outings;
  final UserProvider user;
  final _choices = <String, BillPaymentState>{};

  /// The panel's state for [outingId].
  BillPaymentState choiceFor(String outingId) =>
      _choices[outingId] ?? const BillPaymentState();

  Outing _outing(String outingId) => outings.byId(outingId);

  /// The current user's payment status, as stored on the outing.
  PaymentStatus myStatus(String outingId) {
    final o = _outing(outingId);
    return o.statusOf(o.currentUserId);
  }

  bool hasPaid(String outingId) => myStatus(outingId) != PaymentStatus.notPaid;

  /// The current user's share after deposits.
  Money myShare(String outingId) {
    final o = _outing(outingId);
    return splitBill(o.bill).shareOf(o.currentUserId).toPay;
  }

  /// What paying now would cost and earn.
  PaymentQuote quote(String outingId) {
    final choice = choiceFor(outingId);
    return quotePayment(
      share: myShare(outingId),
      method: choice.method,
      pointsBalance: user.user.points,
      usePoints: choice.usePoints,
    );
  }

  void selectMethod(String outingId, PaymentMethod method) {
    if (hasPaid(outingId)) return;
    final choice = choiceFor(outingId);
    _choices[outingId] = choice.copyWith(
      method: method,
      // Points only work online, so Cash turns them off.
      usePoints: method == PaymentMethod.cash ? false : choice.usePoints,
    );
    notifyListeners();
  }

  void setUsePoints(String outingId, bool value) {
    final choice = choiceFor(outingId);
    if (hasPaid(outingId) || choice.method == PaymentMethod.cash) return;
    _choices[outingId] = choice.copyWith(usePoints: value);
    notifyListeners();
  }

  /// Fake payment: updates the status on the outing, and the user's points
  /// when online. Returns the quote that was paid.
  PaymentQuote pay(String outingId) {
    final paid = quote(outingId);
    if (hasPaid(outingId) || !paid.share.isPositive) return paid;
    final online = paid.method == PaymentMethod.online;
    outings.setMyPayment(
      outingId,
      online ? PaymentStatus.paidOnline : PaymentStatus.cashPending,
    );
    _choices[outingId] = choiceFor(outingId).copyWith(payment: paid);
    if (online) {
      user.applyPoints(used: paid.pointsUsed, earned: paid.pointsEarned);
    }
    notifyListeners();
    return paid;
  }
}

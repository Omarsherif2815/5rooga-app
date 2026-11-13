import 'package:flutter/foundation.dart';

import '../logic/money.dart';
import '../logic/split.dart';
import '../models/models.dart';
import '../services/backend_api.dart';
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

/// Paying your share of a bill (and, live, your deposit): the panel's
/// choices for each outing, and the payment itself.
///
/// **Demo**: the payment is fake and happens at once, as before.
/// **Live**: an online payment goes to our backend ([BackendApi], a
/// SIMULATED payment: no money moves), which saves it and answers with the
/// new points balance. Without a backend (no `BACKEND_URL`) online
/// payments are off and cash is the way to pay.
class PaymentsProvider extends ChangeNotifier {
  PaymentsProvider({required this.outings, required this.user, this.backend});

  final OutingsProvider outings;
  final UserProvider user;
  final BackendApi? backend;
  final _choices = <String, BillPaymentState>{};

  /// Outings with a payment on its way to the backend (one at a time, so
  /// a double tap sends one request).
  final _paying = <String>{};

  /// True when online payments work: always in the demo (they are fake);
  /// live only with the backend set up.
  bool get onlineAvailable => !outings.isLive || backend != null;

  /// True while a payment for [outingId] is on its way.
  bool isPaying(String outingId) => _paying.contains(outingId);

  /// The panel's state for [outingId]. Without online payments it starts
  /// on cash.
  BillPaymentState choiceFor(String outingId) =>
      _choices[outingId] ??
      (onlineAvailable
          ? const BillPaymentState()
          : const BillPaymentState(
              method: PaymentMethod.cash,
              usePoints: false,
            ));

  Outing _outing(String outingId) => outings.byId(outingId);

  /// The current user's payment status, as stored on the outing.
  PaymentStatus myStatus(String outingId) {
    final o = _outing(outingId);
    return o.statusOf(o.currentUserId);
  }

  bool hasPaid(String outingId) => myStatus(outingId) != PaymentStatus.notPaid;

  /// True when the current user can pay their share now: always in the
  /// demo; live only once the organizer has closed the bill (§2.3).
  bool canPay(String outingId) => outings.paymentsOpen(_outing(outingId));

  /// The current user's share after deposits: from the closed bill once
  /// there is one (so it can't change after closing), otherwise worked out
  /// from the outing as it is now.
  Money myShare(String outingId) {
    final o = _outing(outingId);
    final closed = o.closedBill;
    if (closed != null) return closed.toPayOf(o.currentUserId);
    return splitBill(o.bill).shareOf(o.currentUserId).toPay;
  }

  /// What paying now would cost and earn.
  PaymentQuote quote(String outingId) {
    final choice = choiceFor(outingId);
    return quotePayment(
      share: myShare(outingId),
      method: choice.method,
      pointsBalance: user.points,
      usePoints: choice.usePoints,
    );
  }

  void selectMethod(String outingId, PaymentMethod method) {
    if (hasPaid(outingId)) return;
    if (method == PaymentMethod.online && !onlineAvailable) return;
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

  /// Pays the current user's share and returns the quote that was paid.
  /// Nothing happens while payments aren't open ([canPay]), after paying,
  /// or while a payment is on its way.
  ///
  /// Cash, and everything in the demo, happens at once. Live, an online
  /// payment waits for the backend; it throws a [BackendException] with
  /// the text to show when it didn't go through (e.g. "Your share changed.
  /// Check the new amount.").
  Future<PaymentQuote> pay(String outingId) async {
    final paid = quote(outingId);
    if (!canPay(outingId) ||
        hasPaid(outingId) ||
        !paid.share.isPositive ||
        isPaying(outingId)) {
      return paid;
    }
    final online = paid.method == PaymentMethod.online;
    if (online && outings.isLive) {
      final result = await _payOnline(
        outingId,
        'share',
        paid.amountToPay,
        paid.pointsUsed,
      );
      final done = PaymentQuote(
        share: paid.share,
        method: PaymentMethod.online,
        pointsUsed: result.pointsUsed,
        pointsEarned: result.pointsEarned,
      );
      outings.showPaidOnline(outingId, deposit: false);
      _choices[outingId] = choiceFor(outingId).copyWith(payment: done);
      notifyListeners();
      return done;
    }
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

  /// Pays the current user's deposit for [outingId].
  ///
  /// Demo: in memory ([OutingsProvider.payMyDeposit]). Live: paid online
  /// through the backend, which also moves the outing on after the last
  /// deposit; deposits earn points too. Throws a [BackendException] with
  /// the text to show when it didn't go through (or when there is no
  /// backend yet: the rules only let the backend mark deposits as paid).
  Future<void> payDeposit(String outingId) async {
    if (!outings.isLive) {
      outings.payMyDeposit(outingId);
      return;
    }
    if (backend == null) {
      throw const BackendException(
        'NOT_SET_UP',
        "Online payments aren't set up yet, so deposits can't be paid here.",
      );
    }
    final o = _outing(outingId);
    if (o.status != OutingStatus.deposits ||
        o.hasPaidDeposit(o.currentUserId) ||
        isPaying(outingId)) {
      return;
    }
    await _payOnline(outingId, 'deposit', o.depositAmount, 0);
    outings.showPaidOnline(outingId, deposit: true);
  }

  /// Sends one online payment ([kind] "share" or "deposit") to the backend
  /// and updates the points. Returns the backend's answer.
  Future<OnlinePayment> _payOnline(
    String outingId,
    String kind,
    Money amount,
    int pointsUsed,
  ) async {
    final api = backend;
    if (api == null) {
      throw const BackendException(
        'NOT_SET_UP',
        "Online payments aren't set up yet. You can pay in cash.",
      );
    }
    _paying.add(outingId);
    notifyListeners();
    try {
      final result = await api.payOnline(
        outingId: outingId,
        kind: kind,
        amount: amount,
        pointsUsed: pointsUsed,
      );
      user.setPoints(result.balance);
      return result;
    } on BackendException catch (e) {
      // Show the outing as the database has it (e.g. the new share).
      await outings.refresh(outingId);
      if (e.code == 'AMOUNT_MISMATCH') {
        throw const BackendException(
          'AMOUNT_MISMATCH',
          'Your share changed. Check the new amount.',
        );
      }
      rethrow;
    } on Exception {
      // No answer in time, or no connection. If it did go through, the
      // live outing shows "Paid" in a moment and paying again is refused.
      throw const BackendException(
        'NO_ANSWER',
        "The payment didn't go through. Check your connection and try "
            'again.',
      );
    } finally {
      _paying.remove(outingId);
      notifyListeners();
    }
  }
}

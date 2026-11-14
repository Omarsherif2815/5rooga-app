import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic/money.dart';
import '../logic/split.dart';
import '../models/models.dart';
import '../services/backend_api.dart';
import 'outings_provider.dart';
import 'user_provider.dart';

/// Opens a web page outside the app (the Paymob checkout page). Returns
/// false when it couldn't. Tests pass a fake.
typedef OpenUrl = Future<bool> Function(Uri url);

Future<bool> openInBrowser(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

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
/// Three ways to pay: **Card** ([PaymentMethod.online]), **InstaPay** and
/// **Cash**. InstaPay and cash are confirmed by the venue; points work with
/// card payments only.
///
/// **Demo**: a card payment is fake and happens at once.
/// **Live**: a card payment goes through Paymob in TEST MODE. The backend
/// starts it and answers Paymob's checkout page, which opens in the
/// browser; the app then waits ("Waiting for the payment…") until Paymob
/// has told the backend and the live outing shows "Paid". Without a
/// backend (no `BACKEND_URL`) card payments are off.
class PaymentsProvider extends ChangeNotifier {
  PaymentsProvider({
    required this.outings,
    required this.user,
    this.backend,
    this.openUrl = openInBrowser,
  }) {
    outings.addListener(_checkWaiting);
  }

  final OutingsProvider outings;
  final UserProvider user;
  final BackendApi? backend;
  final OpenUrl openUrl;
  final _choices = <String, BillPaymentState>{};

  /// Outings with a request on its way to the backend (one at a time, so
  /// a double tap sends one request).
  final _paying = <String>{};

  /// Card payments opened in the browser that the outing doesn't show as
  /// paid yet, by "outingId/kind" ("share" or "deposit"), with what was
  /// quoted (for the points once it's paid).
  final _waiting = <String, PaymentQuote>{};

  /// True once the backend said Paymob isn't set up (`PAYMOB_NOT_SET_UP`):
  /// card payments are off until the app restarts.
  bool _cardOff = false;

  /// True when card payments work: always in the demo (they are fake);
  /// live only with the backend set up and Paymob's keys on it. Without
  /// them deposits and shares are paid by InstaPay (or cash at the end).
  bool get onlineAvailable => !outings.isLive || (backend != null && !_cardOff);

  /// True while a request for [outingId] is on its way.
  bool isPaying(String outingId) => _paying.contains(outingId);

  /// True while a card payment for [outingId] (the deposit when [deposit])
  /// is open in the browser and not paid yet.
  bool isWaiting(String outingId, {bool deposit = false}) =>
      _waiting.containsKey(_key(outingId, deposit));

  /// Stops waiting (the member closed the card page without paying), so
  /// they can choose again.
  void stopWaiting(String outingId, {bool deposit = false}) {
    if (_waiting.remove(_key(outingId, deposit)) != null) notifyListeners();
  }

  static String _key(String outingId, bool deposit) =>
      '$outingId/${deposit ? 'deposit' : 'share'}';

  /// The panel's state for [outingId]. Without card payments it starts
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

  /// What paying now would cost and earn, with the chosen method (or
  /// [method] when given, e.g. to show what a card payment would earn).
  PaymentQuote quote(String outingId, {PaymentMethod? method}) {
    final choice = choiceFor(outingId);
    return quotePayment(
      share: myShare(outingId),
      method: method ?? choice.method,
      pointsBalance: user.points,
      usePoints: choice.usePoints,
    );
  }

  void selectMethod(String outingId, PaymentMethod method) {
    if (hasPaid(outingId) || isWaiting(outingId)) return;
    if (method == PaymentMethod.online && !onlineAvailable) return;
    // Points only count with a card ([quotePayment] leaves them out for
    // InstaPay and cash), so the switch keeps its value.
    _choices[outingId] = choiceFor(outingId).copyWith(method: method);
    notifyListeners();
  }

  void setUsePoints(String outingId, bool value) {
    final choice = choiceFor(outingId);
    if (hasPaid(outingId)) return;
    _choices[outingId] = choice.copyWith(usePoints: value);
    notifyListeners();
  }

  /// Pays the current user's share and returns the quote. Nothing happens
  /// while payments aren't open ([canPay]), after paying, or while a
  /// payment is on its way or waiting.
  ///
  /// Cash and InstaPay are saved at once ("pending" until the venue
  /// confirms). A demo card payment is paid at once. Live, a card payment
  /// opens Paymob's page and [isWaiting] is true until the outing shows
  /// "Paid". Throws a [BackendException] with the text to show when the
  /// card payment couldn't start.
  Future<PaymentQuote> pay(String outingId) async {
    final paid = quote(outingId);
    if (!canPay(outingId) ||
        hasPaid(outingId) ||
        !paid.share.isPositive ||
        isPaying(outingId) ||
        isWaiting(outingId)) {
      return paid;
    }
    switch (paid.method) {
      case PaymentMethod.cash:
        outings.setMyPayment(outingId, PaymentStatus.cashPending);
      case PaymentMethod.instapay:
        outings.setMyPayment(outingId, PaymentStatus.instapayPending);
      case PaymentMethod.online when outings.isLive:
        await _startCard(outingId, 'share', paid.amountToPay, paid);
        return paid;
      case PaymentMethod.online:
        outings.setMyPayment(outingId, PaymentStatus.paidOnline);
        user.applyPoints(used: paid.pointsUsed, earned: paid.pointsEarned);
    }
    _choices[outingId] = choiceFor(outingId).copyWith(payment: paid);
    notifyListeners();
    return paid;
  }

  /// Pays the current user's deposit for [outingId] (or, at a venue that
  /// takes full payment, their whole pre-order share).
  ///
  /// Demo: in memory ([OutingsProvider.payMyDeposit]). Live: by card
  /// through Paymob, like a share ([isWaiting] with `deposit: true`); the
  /// backend moves the outing on after the last deposit, and deposits earn
  /// points too. Throws a [BackendException] with the text to show when it
  /// couldn't start (or when there is no backend: the rules only let the
  /// backend mark deposits as paid).
  Future<void> payDeposit(String outingId) async {
    if (!outings.isLive) {
      outings.payMyDeposit(outingId);
      return;
    }
    if (backend == null) {
      throw const BackendException(
        'NOT_SET_UP',
        "Card payments aren't set up yet. You can pay by InstaPay.",
      );
    }
    final o = _outing(outingId);
    if (o.status != OutingStatus.deposits ||
        o.hasPaidDeposit(o.currentUserId) ||
        o.hasPendingDeposit(o.currentUserId) ||
        isPaying(outingId) ||
        isWaiting(outingId, deposit: true)) {
      return;
    }
    // The fixed deposit, or the whole pre-order share at a venue that
    // takes full payment (#28). The backend checks the same amount.
    final due = o.prepaymentOf(o.currentUserId);
    final quoted = quotePayment(
      share: due,
      method: PaymentMethod.online,
      pointsBalance: 0,
      usePoints: false,
    );
    await _startCard(outingId, 'deposit', due, quoted);
  }

  /// The current user sent their deposit (or full share) by InstaPay
  /// (change #29): "InstaPay pending" until the venue confirms it. Works
  /// the same in the demo and live (the rules let a member mark only
  /// their own deposit as pending).
  void sendDepositByInstapay(String outingId) {
    if (isPaying(outingId) || isWaiting(outingId, deposit: true)) return;
    outings.sendDepositByInstapay(outingId);
  }

  /// Asks the backend to start a card payment ([kind] "share" or
  /// "deposit"), opens Paymob's page and starts waiting for it.
  Future<void> _startCard(
    String outingId,
    String kind,
    Money amount,
    PaymentQuote quoted,
  ) async {
    final api = backend;
    if (api == null) {
      throw const BackendException(
        'NOT_SET_UP',
        "Card payments aren't set up yet. You can pay by InstaPay or cash.",
      );
    }
    final key = '$outingId/$kind';
    _paying.add(outingId);
    notifyListeners();
    try {
      final url = await api.startCardPayment(
        outingId: outingId,
        kind: kind,
        amount: amount,
        pointsUsed: quoted.pointsUsed,
      );
      // Wait before the page opens: the outing may show "Paid" before
      // openUrl returns (the app resumes after paying).
      _waiting[key] = quoted;
      if (!await openUrl(url)) {
        throw const BackendException(
          'NO_BROWSER',
          "Couldn't open the card payment page.",
        );
      }
      _checkWaiting();
    } on BackendException catch (e) {
      _waiting.remove(key);
      // Show the outing as the database has it (e.g. the new share).
      await outings.refresh(outingId);
      throw switch (e.code) {
        'AMOUNT_MISMATCH' => const BackendException(
          'AMOUNT_MISMATCH',
          'Your share changed. Check the new amount.',
        ),
        'PAYMOB_NOT_SET_UP' => _cardNotSetUp(kind),
        _ => e,
      };
    } on Exception {
      _waiting.remove(key);
      // No answer in time, or no connection. Nothing was paid.
      throw const BackendException(
        'NO_ANSWER',
        "The card payment didn't start. Check your connection and try "
            'again.',
      );
    } finally {
      _paying.remove(outingId);
      notifyListeners();
    }
  }

  /// Card payments are off from now on ([onlineAvailable]); the text to
  /// show for a share or a deposit.
  BackendException _cardNotSetUp(String kind) {
    _cardOff = true;
    return BackendException(
      'PAYMOB_NOT_SET_UP',
      kind == 'deposit'
          ? "Card payments aren't set up yet. You can pay by InstaPay."
          : "Card payments aren't set up yet. You can pay by InstaPay or "
                'cash.',
    );
  }

  /// Called whenever the outings change: a card payment we are waiting
  /// for is done once the live outing shows it paid. Then the points shown
  /// change the way the backend changed them.
  void _checkWaiting() {
    if (_waiting.isEmpty) return;
    var changed = false;
    for (final key in [..._waiting.keys]) {
      final [outingId, kind] = key.split('/');
      final o = outings.tryById(outingId);
      if (o == null) continue;
      final me = o.currentUserId;
      final paid = kind == 'deposit'
          ? o.hasPaidDeposit(me)
          : o.statusOf(me) == PaymentStatus.paidOnline;
      if (!paid) continue;
      final quoted = _waiting.remove(key)!;
      user.applyPoints(used: quoted.pointsUsed, earned: quoted.pointsEarned);
      if (kind == 'share') {
        _choices[outingId] = choiceFor(outingId).copyWith(payment: quoted);
      }
      changed = true;
    }
    if (changed) notifyListeners();
  }

  @override
  void dispose() {
    outings.removeListener(_checkWaiting);
    super.dispose();
  }
}

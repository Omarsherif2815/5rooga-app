import 'money.dart';

/// How a member pays their share: [online] is by card (Paymob, shown as
/// "Card"), [instapay] and [cash] are confirmed by the venue.
enum PaymentMethod { online, instapay, cash }

/// Points rules (online payments only):
/// * Earn 1 point per full 10 EGP actually paid.
/// * 100 points = 10 EGP off, redeemed in blocks of 100.
/// * Points can't take a share below 0.
abstract final class PointsRules {
  static const pointsPerBlock = 100;
  static const blockValue = Money.egp(10);
  static const earnPer = Money.egp(10);

  /// Most points that can be used on [share] with [balance] points.
  static int redeemable({required Money share, required int balance}) {
    if (!share.isPositive || balance <= 0) return 0;
    final blocksFromBalance = balance ~/ pointsPerBlock;
    final blocksFromShare = share.piastres ~/ blockValue.piastres;
    final blocks = blocksFromBalance < blocksFromShare
        ? blocksFromBalance
        : blocksFromShare;
    return blocks * pointsPerBlock;
  }

  /// Discount given for [points] (a multiple of 100).
  static Money discountFor(int points) =>
      blockValue * (points ~/ pointsPerBlock);

  /// Points earned for actually paying [paid] online.
  static int earnedFor(Money paid) =>
      paid.isPositive ? paid.piastres ~/ earnPer.piastres : 0;
}

/// What one person pays for their [share], and the points involved.
class PaymentQuote {
  const PaymentQuote({
    required this.share,
    required this.method,
    required this.pointsUsed,
    required this.pointsEarned,
  });

  final Money share;
  final PaymentMethod method;
  final int pointsUsed;
  final int pointsEarned;

  Money get discount => PointsRules.discountFor(pointsUsed);
  Money get amountToPay => share - discount;
}

/// Works out the payment for [share].
///
/// With [PaymentMethod.cash] or [PaymentMethod.instapay] no points are used
/// or earned (points are for card payments only). With
/// [PaymentMethod.online] and [usePoints], as many 100-point blocks as the
/// [pointsBalance] and the share allow are used.
PaymentQuote quotePayment({
  required Money share,
  required PaymentMethod method,
  required int pointsBalance,
  required bool usePoints,
}) {
  if (method != PaymentMethod.online) {
    return PaymentQuote(
      share: share,
      method: method,
      pointsUsed: 0,
      pointsEarned: 0,
    );
  }
  final pointsUsed = usePoints
      ? PointsRules.redeemable(share: share, balance: pointsBalance)
      : 0;
  final paid = share - PointsRules.discountFor(pointsUsed);
  return PaymentQuote(
    share: share,
    method: method,
    pointsUsed: pointsUsed,
    pointsEarned: PointsRules.earnedFor(paid),
  );
}

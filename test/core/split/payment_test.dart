import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/core/money.dart';
import 'package:rooga/core/split/split.dart';

void main() {
  PaymentQuote online(int share, {int balance = 0, bool usePoints = true}) =>
      quotePayment(
        share: Money.egp(share),
        method: PaymentMethod.online,
        pointsBalance: balance,
        usePoints: usePoints,
      );

  group('earning points', () {
    test('1 point per full 10 EGP paid (rounded down)', () {
      expect(online(780).pointsEarned, 78);
      expect(online(789).pointsEarned, 78);
      expect(online(9).pointsEarned, 0);
      expect(online(10).pointsEarned, 1);
    });

    test('points are earned on what is actually paid, after the discount', () {
      // 780 − 20 = 760 → 76 points.
      expect(online(780, balance: 240).pointsEarned, 76);
    });

    test('nothing is earned on a zero or negative share', () {
      expect(online(0).pointsEarned, 0);
      expect(online(-30).pointsEarned, 0);
    });
  });

  group('using points', () {
    test('100 points = 10 EGP, used in blocks of 100', () {
      final quote = online(780, balance: 240);
      expect(quote.pointsUsed, 200);
      expect(quote.discount, const Money.egp(20));
      expect(quote.amountToPay, const Money.egp(760));
    });

    test('fewer than 100 points can not be used', () {
      final quote = online(780, balance: 99);
      expect(quote.pointsUsed, 0);
      expect(quote.amountToPay, const Money.egp(780));
    });

    test('a share can not go below 0', () {
      final quote = online(25, balance: 1000);
      expect(quote.pointsUsed, 200); // 20 EGP, not 30
      expect(quote.amountToPay, const Money.egp(5));

      final exact = online(30, balance: 1000);
      expect(exact.pointsUsed, 300);
      expect(exact.amountToPay, Money.zero);
      expect(exact.pointsEarned, 0);
    });

    test('no points are used when the switch is off', () {
      final quote = online(780, balance: 240, usePoints: false);
      expect(quote.pointsUsed, 0);
      expect(quote.amountToPay, const Money.egp(780));
      expect(quote.pointsEarned, 78);
    });

    test('redeemable() matches the "Use 200 points" label', () {
      expect(
        PointsRules.redeemable(share: const Money.egp(780), balance: 240),
        200,
      );
      expect(PointsRules.redeemable(share: Money.zero, balance: 240), 0);
    });
  });

  test('cash payments never use or earn points', () {
    final quote = quotePayment(
      share: const Money.egp(780),
      method: PaymentMethod.cash,
      pointsBalance: 240,
      usePoints: true,
    );
    expect(quote.pointsUsed, 0);
    expect(quote.pointsEarned, 0);
    expect(quote.amountToPay, const Money.egp(780));
  });
}

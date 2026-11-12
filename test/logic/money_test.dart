import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';

void main() {
  group('Money.format', () {
    test('whole pounds', () {
      expect(const Money.egp(0).format(), '0 EGP');
      expect(const Money.egp(780).format(), '780 EGP');
    });

    test('thousands get a comma', () {
      expect(const Money.egp(2333).format(), '2,333 EGP');
      expect(const Money.egp(1234567).format(), '1,234,567 EGP');
      expect(const Money.egp(100000).format(), '100,000 EGP');
    });

    test('negative amounts use a true minus sign', () {
      expect(const Money.egp(-400).format(), '−400 EGP');
      expect(const Money.egp(-2333).format(), '−2,333 EGP');
    });

    test('loose piastres show two decimals', () {
      expect(const Money(1250).format(), '12.50 EGP');
      expect(const Money(25680).format(), '256.80 EGP');
      expect(const Money(-5).format(), '−0.05 EGP');
    });
  });

  test('formatNumber leaves out "EGP"', () {
    expect(const Money.egp(2333).formatNumber(), '2,333');
    expect(const Money.egp(-400).formatNumber(), '−400');
  });

  test('arithmetic stays in piastres', () {
    expect(const Money.egp(10) + const Money(50), const Money(1050));
    expect(const Money.egp(10) - const Money.egp(30), const Money.egp(-20));
    expect(const Money.egp(10) * 3, const Money.egp(30));
    expect(
      Money.sum(const [Money.egp(1), Money.egp(2), Money(3)]),
      const Money(303),
    );
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/bill_split.dart';
import 'package:rooga/logic/money.dart';

/// #38: deposits bigger than the bill. The "Check run" outing: Omar 341,
/// Youssef 40 before deposits; both paid 200.
void main() {
  PersonShare share(String id, int before) => PersonShare(
    personId: id,
    isException: false,
    beforeDeposit: Money.egp(before),
    deposit: Money.egp(200),
  );
  final shares = [share('omar', 341), share('youssef', 40)];

  test('a share below the deposit is money owed back', () {
    expect(shares[0].owedBack, Money.zero);
    expect(shares[1].owedBack, Money.egp(160));
  });

  test('to collect never counts negative shares; to give back is apart', () {
    expect(toCollect(shares), Money.egp(141));
    expect(toGiveBack(shares), Money.egp(160));
    // Together they still match the old "left to pay" (−19).
    expect(toCollect(shares) - toGiveBack(shares), Money.egp(-19));
  });
}

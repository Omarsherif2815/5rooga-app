import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';

import 'bill_split_test.dart' show referenceBill;

Money partsSum(ShareBreakdown b) =>
    b.ownItemsTotal +
    b.sharedPart +
    b.serviceAndVat +
    b.exceptionsPart +
    b.rounding;

void main() {
  group('reference bill', () {
    test('You: 380 items + 60 shared + 121.93 service & VAT + 217.96 '
        'for Omar + 0.11 rounding = 780', () {
      final b = explainShare(referenceBill, 'you');
      expect(b.ownItems.map((i) => i.name), ['Mixed grill', 'Lemon mint']);
      expect(b.ownItemsTotal, const Money.egp(380));
      expect(b.sharedPart, const Money.egp(60));
      expect(b.serviceAndVat, const Money(12193));
      expect(b.exceptionsPart, const Money(21796));
      expect(b.rounding, const Money(11));
      expect(b.beforeDeposit, const Money.egp(780));
      expect(b.deposit, Money.zero);
      expect(b.toPay, const Money.egp(780));
    });

    test('Sara: her deposit comes off at the end', () {
      final b = explainShare(referenceBill, 'sara');
      expect(b.ownItemsTotal, const Money.egp(431));
      expect(b.beforeDeposit, const Money.egp(845));
      expect(b.deposit, const Money.egp(200));
      expect(b.toPay, const Money.egp(645));
    });

    test('Omar (birthday): everything is covered by the group', () {
      final b = explainShare(referenceBill, 'omar');
      expect(b.isException, isTrue);
      expect(b.ownItemsTotal, const Money.egp(452));
      expect(b.sharedPart, const Money.egp(60));
      expect(b.serviceAndVat, const Money(14188));
      expect(b.exceptionsPart, const Money(-65388));
      expect(b.toPay, Money.zero);
    });

    test('the group\'s cover for Omar adds up to his full part', () {
      final omar = explainShare(referenceBill, 'omar');
      final covered = Money.sum(
        [
          'you',
          'sara',
          'ali',
        ].map((id) => explainShare(referenceBill, id).exceptionsPart),
      );
      // Within a few piastres of piastre rounding.
      expect((covered + omar.exceptionsPart).piastres.abs(), lessThan(5));
    });
  });

  test('parts always add up exactly to the share', () {
    var seed = 11;
    int next(int max) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return seed % max;
    }

    for (var round = 0; round < 200; round++) {
      final count = 1 + next(6);
      final people = [for (var i = 0; i < count; i++) 'p$i'];
      final bill = Bill(
        personIds: people,
        items: [
          for (var i = 0; i < 1 + next(8); i++)
            next(3) == 0
                ? BillItem.shared(name: 's$i', price: Money.egp(next(700)))
                : BillItem(
                    name: 'i$i',
                    price: Money.egp(next(700)),
                    ownerId: people[next(count)],
                  ),
        ],
        exceptionIds: {if (count > 1 && next(3) == 0) people.last},
      );
      for (final id in people) {
        final b = explainShare(bill, id);
        expect(partsSum(b), b.beforeDeposit, reason: 'round $round, $id');
        // Rounding never moves a share by more than about a pound.
        expect(b.rounding.piastres.abs(), lessThanOrEqualTo(105));
      }
    }
  });

  test('shared part counts only the dishes this person shares', () {
    const bill = Bill(
      personIds: ['a', 'b', 'c'],
      items: [
        BillItem.shared(name: 'Mezze', price: Money.egp(90)),
        BillItem.shared(
          name: 'Fries',
          price: Money.egp(62),
          sharedWith: {'b', 'c'},
        ),
        BillItem(name: 'Grill', price: Money.egp(285), ownerId: 'a'),
      ],
    );
    expect(explainShare(bill, 'a').sharedPart, const Money.egp(30));
    expect(explainShare(bill, 'b').sharedPart, const Money.egp(61));
    for (final id in bill.personIds) {
      final b = explainShare(bill, id);
      expect(partsSum(b), b.beforeDeposit);
    }
  });
}

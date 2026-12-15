import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';

/// The reference bill from CLAUDE.md, with invented item prices.
///
/// Item totals (own items + 60 EGP each from the shared mezze):
/// You 440, Sara 491, Ali 697, Omar 512 → subtotal 2,140 EGP.
const referenceBill = Bill(
  personIds: ['you', 'sara', 'omar', 'ali'],
  items: [
    BillItem.shared(name: 'Mezze platter', price: Money.egp(240)),
    BillItem(name: 'Mixed grill', price: Money.egp(285), ownerId: 'you'),
    BillItem(name: 'Lemon mint', price: Money.egp(95), ownerId: 'you'),
    BillItem(name: 'Shawarma plate', price: Money.egp(236), ownerId: 'sara'),
    BillItem(name: 'Molten cake', price: Money.egp(120), ownerId: 'sara'),
    BillItem(name: 'Iced latte', price: Money.egp(75), ownerId: 'sara'),
    BillItem(name: 'Seafood pasta', price: Money.egp(312), ownerId: 'omar'),
    BillItem(name: 'Kunafa', price: Money.egp(140), ownerId: 'omar'),
    BillItem(name: 'Ribeye steak', price: Money.egp(465), ownerId: 'ali'),
    BillItem(name: 'Fries', price: Money.egp(62), ownerId: 'ali'),
    BillItem(name: 'Mango juice', price: Money.egp(110), ownerId: 'ali'),
  ],
  depositsPaid: {'sara': Money.egp(200), 'ali': Money.egp(200)},
  exceptionIds: {'omar'},
);

Money sumToPay(BillSplit split) =>
    Money.sum(split.shares.map((share) => share.toPay));

void main() {
  group('reference bill from CLAUDE.md', () {
    final split = splitBill(referenceBill);

    test('totals', () {
      expect(split.subtotal, const Money.egp(2140));
      expect(split.service, const Money.egp(257));
      expect(split.vat, const Money.egp(336));
      expect(split.total, const Money.egp(2733));
      expect(split.depositsPaid, const Money.egp(400));
      expect(split.leftToPay, const Money.egp(2333));
    });

    test('shares before deposits', () {
      expect(split.shareOf('you').beforeDeposit, const Money.egp(780));
      expect(split.shareOf('sara').beforeDeposit, const Money.egp(845));
      expect(split.shareOf('ali').beforeDeposit, const Money.egp(1108));
      expect(split.shareOf('omar').beforeDeposit, Money.zero);
    });

    test('shares to pay', () {
      expect(split.shareOf('you').toPay, const Money.egp(780));
      expect(split.shareOf('sara').toPay, const Money.egp(645));
      expect(split.shareOf('omar').toPay, Money.zero);
      expect(split.shareOf('ali').toPay, const Money.egp(908));
      expect(sumToPay(split), split.leftToPay);
    });

    test('shares keep the order of the people', () {
      expect(split.shares.map((s) => s.personId), [
        'you',
        'sara',
        'omar',
        'ali',
      ]);
    });

    test('You pays online with 200 points: 760 EGP, earns 76 points', () {
      final quote = quotePayment(
        share: split.shareOf('you').toPay,
        method: PaymentMethod.online,
        pointsBalance: 240,
        usePoints: true,
      );
      expect(quote.pointsUsed, 200);
      expect(quote.discount, const Money.egp(20));
      expect(quote.amountToPay, const Money.egp(760));
      expect(quote.pointsEarned, 76);
    });
  });

  group('service and VAT', () {
    test('are rounded to whole EGP, VAT on subtotal + service', () {
      final split = splitBill(
        const Bill(
          personIds: ['a'],
          items: [BillItem(name: 'x', price: Money.egp(2140), ownerId: 'a')],
        ),
      );
      // 12% of 2,140 = 256.80 → 257; 14% of 2,397 = 335.58 → 336.
      expect(split.service, const Money.egp(257));
      expect(split.vat, const Money.egp(336));
    });

    test('halves round up', () {
      // 14% of 25 = 3.50 → 4.
      final split = splitBill(
        const Bill(
          personIds: ['a'],
          items: [BillItem(name: 'x', price: Money.egp(25), ownerId: 'a')],
          servicePercent: 14,
          vatPercent: 0,
        ),
      );
      expect(split.service, const Money.egp(4)); // 3.50 → 4
    });

    test('a different service or VAT percentage can be set', () {
      final split = splitBill(
        const Bill(
          personIds: ['a'],
          items: [BillItem(name: 'x', price: Money.egp(100), ownerId: 'a')],
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.total, const Money.egp(100));
    });
  });

  group('rounding: shares always add up exactly', () {
    test('100 EGP shared by 3 → 34 + 33 + 33 before tax', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b', 'c'],
          items: [BillItem.shared(name: 'x', price: Money.egp(100))],
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.shares.map((s) => s.toPay), const [
        Money.egp(34),
        Money.egp(33),
        Money.egp(33),
      ]);
    });

    test('every share is a whole number of EGP', () {
      final split = splitBill(referenceBill);
      for (final share in split.shares) {
        expect(share.beforeDeposit.isWholePounds, isTrue);
        expect(share.toPay.isWholePounds, isTrue);
      }
    });

    test('the extra pound goes to the biggest remainder', () {
      // Subtotal 31, no service, VAT 10% = 3.10 → 3, total 34.
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b', 'c'],
          items: [
            BillItem(name: 'x', price: Money.egp(10), ownerId: 'a'),
            BillItem(name: 'y', price: Money.egp(20), ownerId: 'b'),
            BillItem.shared(name: 'z', price: Money.egp(1)),
          ],
          servicePercent: 0,
          vatPercent: 10,
        ),
      );
      // Exact shares of 34: a 11.33, b 22.30, c 0.37.
      // Floors 11 + 22 + 0 = 33; the extra pound goes to c (0.37).
      expect(split.shares.map((s) => s.toPay), const [
        Money.egp(11),
        Money.egp(22),
        Money.egp(1),
      ]);
      expect(sumToPay(split), split.leftToPay);
    });

    test('many awkward bills: no piastre lost or created', () {
      // A simple deterministic generator so the test is repeatable.
      var seed = 7;
      int next(int max) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        return seed % max;
      }

      for (var round = 0; round < 300; round++) {
        final peopleCount = 1 + next(7);
        final people = [for (var i = 0; i < peopleCount; i++) 'p$i'];
        final items = [
          for (var i = 0; i < 1 + next(10); i++)
            next(3) == 0
                ? BillItem.shared(name: 's$i', price: Money.egp(next(900)))
                : BillItem(
                    name: 'i$i',
                    price: Money.egp(next(900)),
                    ownerId: people[next(peopleCount)],
                  ),
        ];
        final exceptions = {
          for (final p in people)
            if (peopleCount > 1 && next(5) == 0) p,
        };
        if (exceptions.length == peopleCount) exceptions.remove(people.first);
        final deposits = {
          for (final p in people)
            if (next(2) == 0) p: Money.egp(next(300)),
        };

        final split = splitBill(
          Bill(
            personIds: people,
            items: items,
            depositsPaid: deposits,
            exceptionIds: exceptions,
          ),
        );

        expect(
          Money.sum(split.shares.map((s) => s.beforeDeposit)),
          split.total,
          reason: 'round $round',
        );
        expect(sumToPay(split), split.leftToPay, reason: 'round $round');
        for (final share in split.shares) {
          expect(share.beforeDeposit.isWholePounds, isTrue);
          expect(share.beforeDeposit.isNegative, isFalse);
        }
      }
    });

    test('a bill with no items splits to 0 for everyone', () {
      final split = splitBill(const Bill(personIds: ['a', 'b'], items: []));
      expect(split.total, Money.zero);
      expect(split.shares.every((s) => s.toPay.isZero), isTrue);
    });
  });

  group('exceptions (birthday)', () {
    test('the birthday person pays 0, the others split their part equally', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b', 'bday'],
          items: [
            BillItem(name: 'x', price: Money.egp(100), ownerId: 'a'),
            BillItem(name: 'y', price: Money.egp(200), ownerId: 'b'),
            BillItem(name: 'cake', price: Money.egp(60), ownerId: 'bday'),
          ],
          exceptionIds: {'bday'},
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.shareOf('bday').toPay, Money.zero);
      expect(split.shareOf('bday').isException, isTrue);
      expect(split.shareOf('a').toPay, const Money.egp(130)); // 100 + 30
      expect(split.shareOf('b').toPay, const Money.egp(230)); // 200 + 30
    });

    test('their part includes their share of service and VAT', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'bday'],
          items: [
            BillItem(name: 'x', price: Money.egp(100), ownerId: 'a'),
            BillItem(name: 'y', price: Money.egp(100), ownerId: 'bday'),
          ],
          exceptionIds: {'bday'},
        ),
      );
      // Subtotal 200, service 24, VAT 14% of 224 = 31.36 → 31. Total 255.
      expect(split.shareOf('a').toPay, const Money.egp(255));
    });

    test('two exceptions are both covered by the rest', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b', 'c', 'd'],
          items: [BillItem.shared(name: 'x', price: Money.egp(400))],
          exceptionIds: {'c', 'd'},
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.shares.map((s) => s.toPay), const [
        Money.egp(200),
        Money.egp(200),
        Money.zero,
        Money.zero,
      ]);
    });

    test('at least one person has to pay', () {
      expect(
        () => splitBill(
          const Bill(personIds: ['a'], items: [], exceptionIds: {'a'}),
        ),
        throwsArgumentError,
      );
    });
  });

  group('deposits', () {
    test('each paid deposit comes off that person\'s own share only', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b'],
          items: [BillItem.shared(name: 'x', price: Money.egp(1000))],
          depositsPaid: {'a': Money.egp(200)},
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.shareOf('a').beforeDeposit, const Money.egp(500));
      expect(split.shareOf('a').deposit, const Money.egp(200));
      expect(split.shareOf('a').toPay, const Money.egp(300));
      expect(split.shareOf('b').toPay, const Money.egp(500));
      expect(split.depositsPaid, const Money.egp(200));
      expect(split.leftToPay, const Money.egp(800));
    });

    test('a deposit bigger than the share leaves a refund (negative)', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b'],
          items: [BillItem.shared(name: 'x', price: Money.egp(100))],
          depositsPaid: {'a': Money.egp(80)},
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.shareOf('a').toPay, const Money.egp(-30));
      expect(sumToPay(split), split.leftToPay);
    });
  });

  // P4-T2: the plan's cases that the groups above don't cover directly.
  // ("One person covering another" is not a rule; see open question Q1.)
  group('plan cases (P4-T2)', () {
    test('a shared dish is split equally, on top of own items', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b', 'c'],
          items: [
            BillItem(name: 'x', price: Money.egp(100), ownerId: 'a'),
            BillItem.shared(name: 'Mezze', price: Money.egp(90)),
          ],
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.shares.map((s) => s.toPay), const [
        Money.egp(130), // 100 + 30
        Money.egp(30),
        Money.egp(30),
      ]);
    });

    test('an exempt member\'s part of a shared dish goes to the others', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b', 'bday'],
          items: [BillItem.shared(name: 'Mezze', price: Money.egp(90))],
          exceptionIds: {'bday'},
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.shares.map((s) => s.toPay), const [
        Money.egp(45),
        Money.egp(45),
        Money.zero,
      ]);
    });

    test('service and VAT are split in proportion to item totals', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b'],
          items: [
            BillItem(name: 'x', price: Money.egp(1000), ownerId: 'a'),
            BillItem(name: 'y', price: Money.egp(500), ownerId: 'b'),
          ],
        ),
      );
      // Service 12% of 1,500 = 180; VAT 14% of 1,680 = 235.20 → 235.
      expect(split.service, const Money.egp(180));
      expect(split.vat, const Money.egp(235));
      // a ordered 2/3: 1,000 + 120 + 156.67 = 1,276.67 → 1,277.
      // b ordered 1/3: 500 + 60 + 78.33 = 638.33 → 638.
      expect(split.shareOf('a').toPay, const Money.egp(1277));
      expect(split.shareOf('b').toPay, const Money.egp(638));
      expect(sumToPay(split), const Money.egp(1915));
    });

    test('an exempt member who paid a deposit gets it back', () {
      final split = splitBill(
        const Bill(
          personIds: ['a', 'bday'],
          items: [BillItem.shared(name: 'x', price: Money.egp(400))],
          depositsPaid: {'a': Money.egp(100), 'bday': Money.egp(100)},
          exceptionIds: {'bday'},
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.shareOf('bday').beforeDeposit, Money.zero);
      expect(split.shareOf('bday').toPay, const Money.egp(-100));
      expect(split.shareOf('a').toPay, const Money.egp(300)); // 400 − 100
      expect(split.leftToPay, const Money.egp(200));
      expect(sumToPay(split), split.leftToPay);
    });

    test('an exception that does not divide evenly still adds up', () {
      // d's 100 EGP is shared by three people: 33.33 each.
      final split = splitBill(
        const Bill(
          personIds: ['a', 'b', 'c', 'd'],
          items: [BillItem(name: 'x', price: Money.egp(100), ownerId: 'd')],
          exceptionIds: {'d'},
          servicePercent: 0,
          vatPercent: 0,
        ),
      );
      expect(split.shares.map((s) => s.toPay), const [
        Money.egp(34),
        Money.egp(33),
        Money.egp(33),
        Money.zero,
      ]);
    });
  });

  group('input checks', () {
    test('prices must be whole EGP', () {
      expect(
        () => splitBill(
          const Bill(
            personIds: ['a'],
            items: [BillItem(name: 'x', price: Money(1050), ownerId: 'a')],
          ),
        ),
        throwsArgumentError,
      );
    });

    test('items must belong to someone on the bill', () {
      expect(
        () => splitBill(
          const Bill(
            personIds: ['a'],
            items: [BillItem(name: 'x', price: Money.egp(10), ownerId: 'z')],
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  group('sharing with some people (not the whole table)', () {
    List<Money> before(Bill bill) =>
        splitBill(bill).shares.map((s) => s.beforeDeposit).toList();

    test('a dish shared by two is like each owning half of it', () {
      const shared = Bill(
        personIds: ['a', 'b', 'c'],
        items: [
          BillItem(name: 'Grill', price: Money.egp(285), ownerId: 'a'),
          BillItem(name: 'Pasta', price: Money.egp(312), ownerId: 'b'),
          BillItem.shared(
            name: 'Fries',
            price: Money.egp(62),
            sharedWith: {'b', 'c'},
          ),
        ],
      );
      const owned = Bill(
        personIds: ['a', 'b', 'c'],
        items: [
          BillItem(name: 'Grill', price: Money.egp(285), ownerId: 'a'),
          BillItem(name: 'Pasta', price: Money.egp(312), ownerId: 'b'),
          BillItem(name: 'Fries half', price: Money.egp(31), ownerId: 'b'),
          BillItem(name: 'Fries half', price: Money.egp(31), ownerId: 'c'),
        ],
      );
      expect(before(shared), before(owned));
      expect(sumToPay(splitBill(shared)), splitBill(shared).total);
    });

    test('three of four sharing, plus a whole-table dish', () {
      const shared = Bill(
        personIds: ['a', 'b', 'c', 'd'],
        items: [
          BillItem.shared(name: 'Mezze', price: Money.egp(240)),
          BillItem.shared(
            name: 'Kunafa',
            price: Money.egp(141),
            sharedWith: {'a', 'b', 'c'},
          ),
          BillItem(name: 'Steak', price: Money.egp(465), ownerId: 'd'),
        ],
      );
      const owned = Bill(
        personIds: ['a', 'b', 'c', 'd'],
        items: [
          BillItem(name: 'm', price: Money.egp(60), ownerId: 'a'),
          BillItem(name: 'm', price: Money.egp(60), ownerId: 'b'),
          BillItem(name: 'm', price: Money.egp(60), ownerId: 'c'),
          BillItem(name: 'm', price: Money.egp(60), ownerId: 'd'),
          BillItem(name: 'k', price: Money.egp(47), ownerId: 'a'),
          BillItem(name: 'k', price: Money.egp(47), ownerId: 'b'),
          BillItem(name: 'k', price: Money.egp(47), ownerId: 'c'),
          BillItem(name: 'Steak', price: Money.egp(465), ownerId: 'd'),
        ],
      );
      expect(before(shared), before(owned));
    });

    test('sharing with everyone named is the same as the whole table', () {
      const named = Bill(
        personIds: ['you', 'sara', 'omar', 'ali'],
        items: [
          BillItem.shared(
            name: 'Mezze platter',
            price: Money.egp(240),
            sharedWith: {'you', 'sara', 'omar', 'ali'},
          ),
          ...[
            BillItem(
              name: 'Mixed grill',
              price: Money.egp(285),
              ownerId: 'you',
            ),
            BillItem(name: 'Lemon mint', price: Money.egp(95), ownerId: 'you'),
            BillItem(name: 'Shawarma', price: Money.egp(236), ownerId: 'sara'),
            BillItem(
              name: 'Molten cake',
              price: Money.egp(120),
              ownerId: 'sara',
            ),
            BillItem(name: 'Iced latte', price: Money.egp(75), ownerId: 'sara'),
            BillItem(
              name: 'Seafood pasta',
              price: Money.egp(312),
              ownerId: 'omar',
            ),
            BillItem(name: 'Kunafa', price: Money.egp(140), ownerId: 'omar'),
            BillItem(
              name: 'Ribeye steak',
              price: Money.egp(465),
              ownerId: 'ali',
            ),
            BillItem(name: 'Fries', price: Money.egp(62), ownerId: 'ali'),
            BillItem(
              name: 'Mango juice',
              price: Money.egp(110),
              ownerId: 'ali',
            ),
          ],
        ],
        depositsPaid: {'sara': Money.egp(200), 'ali': Money.egp(200)},
        exceptionIds: {'omar'},
      );
      expect(before(named), before(referenceBill));
    });

    test('people not on the bill are ignored; nobody left means everyone', () {
      const bill = Bill(
        personIds: ['a', 'b'],
        items: [
          BillItem.shared(
            name: 'Fries',
            price: Money.egp(60),
            sharedWith: {'gone'},
          ),
        ],
      );
      expect(bill.sharersOf(bill.items.single), ['a', 'b']);
      expect(
        before(bill),
        before(
          const Bill(
            personIds: ['a', 'b'],
            items: [BillItem.shared(name: 'Fries', price: Money.egp(60))],
          ),
        ),
      );
    });

    test('a birthday inside the group: the others still cover it', () {
      const bill = Bill(
        personIds: ['a', 'b', 'c'],
        items: [
          BillItem.shared(
            name: 'Cake',
            price: Money.egp(120),
            sharedWith: {'a', 'b'},
          ),
          BillItem(name: 'Tea', price: Money.egp(45), ownerId: 'c'),
        ],
        exceptionIds: {'a'},
      );
      final split = splitBill(bill);
      expect(split.shareOf('a').beforeDeposit, Money.zero);
      expect(sumToPay(split), split.total);
    });
  });

  group('roundLargestRemainder', () {
    test('rejects fractions that do not add up to the total', () {
      expect(() => roundLargestRemainder([1, 1], 3, 1), throwsArgumentError);
    });

    test('ties go to whoever comes first', () {
      // 1/3 + 1/3 + 1/3 = 1 → the first person gets the 1.
      expect(roundLargestRemainder([1, 1, 1], 3, 1), [1, 0, 0]);
    });
  });
}

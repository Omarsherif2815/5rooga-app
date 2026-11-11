import '../core/money.dart';
import '../core/split/split.dart';
import 'models.dart';

/// Fake data until the Firebase backend is ready.
abstract final class FakeData {
  static const youssef = Member(id: 'youssef', name: 'Youssef', colorIndex: 0);
  static const sara = Member(id: 'sara', name: 'Sara', colorIndex: 1);
  // Colours follow the design screenshots: Ali has person colour 3.
  // Omar is 4th, so his colour repeats person 1 (he shows a gift on the bill).
  static const ali = Member(id: 'ali', name: 'Ali', colorIndex: 2);
  static const omar = Member(id: 'omar', name: 'Omar', colorIndex: 3);

  /// Friday dinner at Café Nile. Matches the reference bill in CLAUDE.md:
  /// left to pay 2,333 EGP; You 780, Sara 645, Omar 0, Ali 908.
  static final fridayDinnerBill = OutingBill(
    outingName: 'Friday dinner',
    venueName: 'Café Nile',
    date: DateTime(2026, 11, 12, 20, 30),
    tableLabel: 'table 7',
    members: const [youssef, sara, omar, ali],
    currentUserId: youssef.id,
    bill: const Bill(
      personIds: ['youssef', 'sara', 'omar', 'ali'],
      items: [
        BillItem.shared(name: 'Mezze platter', price: Money.egp(240)),
        BillItem(
          name: 'Mixed grill',
          price: Money.egp(285),
          ownerId: 'youssef',
        ),
        BillItem(name: 'Lemon mint', price: Money.egp(95), ownerId: 'youssef'),
        BillItem(
          name: 'Chicken shawarma plate',
          price: Money.egp(236),
          ownerId: 'sara',
        ),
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
    ),
    paymentStatuses: const {
      'youssef': PaymentStatus.notPaid,
      'sara': PaymentStatus.cashPending,
      'ali': PaymentStatus.paidOnline,
    },
    exceptionReasons: const {'omar': 'Birthday'},
    exceptionsNote: "Omar's birthday, he pays 0",
    pointsBalance: 240,
  );
}

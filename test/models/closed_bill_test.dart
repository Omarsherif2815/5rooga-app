import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/payments_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/outing_writes.dart';

import '../providers/outings_live_test.dart'
    show orderJson, phone, seeded, settle;

/// Through real JSON text, as the database would send it back.
Map<String, dynamic> roundTrip(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

void main() {
  final closedAt = DateTime.utc(2026, 11, 12, 23, 30);
  ClosedBill reference() => ClosedBill.fromSplit(
    splitBill(FakeData.fridayDinner.bill),
    closedAt: closedAt,
  );

  void expectReference(ClosedBill bill) {
    expect(bill.subtotal, const Money.egp(2140));
    expect(bill.service, const Money.egp(257));
    expect(bill.vat, const Money.egp(336));
    expect(bill.depositsPaid, const Money.egp(400));
    expect(bill.leftToPay, const Money.egp(2333));
    expect(bill.toPayOf('youssef'), const Money.egp(780));
    expect(bill.toPayOf('sara'), const Money.egp(645));
    expect(bill.toPayOf('omar'), Money.zero);
    expect(bill.toPayOf('ali'), const Money.egp(908));
    expect(bill.shares['sara']!.beforeDeposit, const Money.egp(845));
    expect(bill.shares['sara']!.deposit, const Money.egp(200));
    expect(bill.shares['omar']!.isException, isTrue);
    expect(bill.shares['ali']!.isException, isFalse);
    expect(bill.toPayOf('someone-else'), Money.zero);
  }

  test('the reference bill snapshot: 780 / 645 / 0 / 908 EGP', () {
    expectReference(reference());
  });

  test('the snapshot survives JSON (money as piastres)', () {
    final json = roundTrip(reference().toJson());
    expect(json['leftToPay'], 233300);
    expect(json['closedAt'], '2026-11-12T23:30:00.000Z');
    expect(json['shares']['youssef'], {
      'beforeDeposit': 78000,
      'deposit': 0,
      'toPay': 78000,
      'isException': false,
    });
    final back = ClosedBill.fromJson(json);
    expect(back.closedAt, closedAt);
    expectReference(back);
  });

  test('an outing reads its closed bill but never writes it', () {
    final outing = FakeData.fridayDinner.copyWith(
      status: OutingStatus.billClosed,
      closedBill: reference(),
    );
    final json = roundTrip(outing.toJson());
    expect(json.containsKey('closedBill'), isFalse);

    json['closedBill'] = roundTrip(reference().toJson());
    final back = Outing.fromJson(outing.id, json, currentUserId: 'youssef');
    expectReference(back.closedBill!);
    expect(
      Outing.fromJson(
        outing.id,
        roundTrip(outing.toJson()),
        currentUserId: 'youssef',
      ).closedBill,
      isNull,
    );
  });

  test('closing writes the snapshot and the status in one write', () {
    final paths = OutingWrites.closeBill('-N9', reference());
    expect(paths.keys, ['outings/-N9/closedBill', 'outings/-N9/status']);
    expect(paths['outings/-N9/status'], 'billClosed');
  });

  test('myShare comes from the closed bill once there is one', () {
    // Ali's order changed after closing: the closed share still counts.
    final outing = FakeData.fridayDinner.copyWith(
      status: OutingStatus.billClosed,
      closedBill: reference(),
      orders: {
        ...FakeData.fridayDinner.orders,
        'youssef': {'ribeye': 3},
      },
    );
    final payments = PaymentsProvider(
      outings: OutingsProvider([outing]),
      user: UserProvider(),
    );
    expect(payments.myShare(outing.id), const Money.egp(780));
  });

  group('closeBill', () {
    Map<String, Object?> confirmedJson() => {
      ...orderJson(),
      'status': 'confirmed',
      'orders': {
        'youssef': {'grill': 1},
        'sara': {'shawarma': 1},
      },
      'ordersConfirmed': {'youssef': true, 'sara': true},
    };

    test('on a confirmed outing it writes both keys', () async {
      final db = seeded('-N5', confirmedJson());
      final youssef = await phone(db, 'youssef');
      final sara = await phone(db, 'sara');
      final expected = splitBill(youssef.byId('-N5').bill);

      await youssef.closeBill('-N5');
      await settle();

      expect(db.writes, hasLength(1));
      expect(db.writes.single.keys, [
        'outings/-N5/closedBill',
        'outings/-N5/status',
      ]);
      expect(db.at('outings/-N5/status'), 'billClosed');
      final saved = sara.byId('-N5');
      expect(saved.status, OutingStatus.billClosed);
      expect(saved.closedBill!.leftToPay, expected.leftToPay);
      expect(saved.closedBill!.toPayOf('sara'), expected.shareOf('sara').toPay);
      expect(youssef.lastError, isNull);

      // Sara can pay now, and her share is the closed one.
      final payments = PaymentsProvider(outings: sara, user: UserProvider());
      expect(payments.canPay('-N5'), isTrue);
      expect(payments.myShare('-N5'), expected.shareOf('sara').toPay);
    });

    test('only the organizer, and only once it is confirmed', () async {
      final db = seeded('-N5', confirmedJson());
      final sara = await phone(db, 'sara');
      await sara.closeBill('-N5');
      expect(db.writes, isEmpty);

      final early = seeded('-N6', {...confirmedJson(), 'status': 'order'});
      final youssef = await phone(early, 'youssef');
      await youssef.closeBill('-N6');
      expect(early.writes, isEmpty);
      expect(youssef.byId('-N6').status, OutingStatus.order);
    });

    test('a failed close puts the outing back and says so', () async {
      final db = seeded('-N5', confirmedJson());
      final youssef = await phone(db, 'youssef');
      db.offline = true;
      await youssef.closeBill('-N5');
      await settle();
      expect(youssef.byId('-N5').status, OutingStatus.confirmed);
      expect(youssef.byId('-N5').closedBill, isNull);
      expect(
        youssef.lastError,
        "Couldn't close the bill. Check your connection.",
      );
    });

    test('works in memory in the demo', () async {
      final o = FakeData.fridayDinner;
      Outing confirmed({required String organizerId}) => Outing(
        id: o.id,
        name: o.name,
        date: o.date,
        organizerId: organizerId,
        status: OutingStatus.confirmed,
        members: o.members,
        currentUserId: o.currentUserId,
        candidates: o.candidates,
        venue: o.venue,
        orders: o.orders,
        sharedOrders: o.sharedOrders,
        shareReplies: o.shareReplies,
        depositsPaid: o.depositsPaid,
        exceptionReasons: o.exceptionReasons,
      );

      // Sara organises Friday dinner: Youssef can't close it.
      final saras = OutingsProvider([confirmed(organizerId: 'sara')]);
      await saras.closeBill(o.id);
      expect(saras.byId(o.id).status, OutingStatus.confirmed);

      final mine = OutingsProvider([confirmed(organizerId: 'youssef')]);
      await mine.closeBill(o.id);
      final closed = mine.byId(o.id);
      expect(closed.status, OutingStatus.billClosed);
      expectReference(closed.closedBill!);
    });
  });
}

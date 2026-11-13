import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/services/fake_data.dart';

/// Through real JSON text, as the database would send it back.
Map<String, dynamic> roundTrip(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

/// Friday dinner as stored in the database, with [joined] and [declined]
/// as the full per-member maps.
Map<String, dynamic> liveFriday({
  required Set<String> joined,
  Set<String> declined = const {},
}) => {
  ...FakeData.fridayDinner.toJson(),
  'joined': {for (final id in joined) id: true},
  if (declined.isNotEmpty) 'declined': {for (final id in declined) id: true},
};

void main() {
  test('every status shows the right step', () {
    const expected = {
      OutingStatus.vote: OutingStage.vote,
      OutingStatus.order: OutingStage.order,
      OutingStatus.deposits: OutingStage.deposits,
      OutingStatus.pendingVenue: OutingStage.request,
      OutingStatus.rejected: OutingStage.request,
      OutingStatus.confirmed: OutingStage.booked,
      OutingStatus.billClosed: OutingStage.bill,
      OutingStatus.settled: OutingStage.bill,
      OutingStatus.cancelled: OutingStage.booked,
    };
    expect(expected.keys, unorderedEquals(OutingStatus.values));
    for (final e in expected.entries) {
      expect(e.key.stage, e.value, reason: e.key.name);
      final outing = Outing.fromJson('x', {
        'status': e.key.name,
      }, currentUserId: 'youssef');
      expect(outing.status, e.key);
      expect(outing.stage, e.value);
    }
  });

  test('old JSON with a stage still reads', () {
    OutingStatus read(Map<String, dynamic> json) =>
        Outing.fromJson('x', json, currentUserId: 'youssef').status;

    expect(read({'stage': 'vote'}), OutingStatus.vote);
    expect(read({'stage': 'order'}), OutingStatus.order);
    expect(read({'stage': 'deposits'}), OutingStatus.deposits);
    expect(read({'stage': 'booked'}), OutingStatus.confirmed);
    expect(read({'stage': 'bill'}), OutingStatus.confirmed);
    expect(read({}), OutingStatus.confirmed);
    // A stored status wins over an old stage.
    expect(read({'status': 'settled', 'stage': 'vote'}), OutingStatus.settled);
  });

  test('the new fields survive JSON', () {
    final created = DateTime.utc(2026, 11, 10, 18, 2, 11);
    final outing = Outing(
      id: 'o1',
      name: 'Lunch',
      date: DateTime(2026, 11, 20, 14),
      organizerId: 'youssef',
      status: OutingStatus.rejected,
      members: const [FakeData.youssef, FakeData.sara],
      currentUserId: 'youssef',
      candidates: const [FakeData.cafeNile],
      venue: FakeData.cafeNile,
      createdAt: created,
      rejectReason: 'Fully booked that night',
      tableLabel: 'table 3',
    );
    final json = outing.toJson();
    expect(json['status'], 'rejected');
    expect(json['venueId'], 'cafe-nile');
    expect(json['createdAt'], created.toIso8601String());
    expect(json.containsKey('stage'), isFalse);

    final back = Outing.fromJson('o1', roundTrip(json), currentUserId: 'sara');
    expect(back.status, OutingStatus.rejected);
    expect(back.venueId, 'cafe-nile');
    expect(back.createdAt, created);
    expect(back.rejectReason, 'Fully booked that night');
    expect(back.tableLabel, 'table 3');
    expect(back.joinedIds, {'youssef'});
    expect(back.declinedIds, isEmpty);
    expect(back.hasJoined, isFalse); // Sara hasn't answered yet.
    expect(back.toJson(), json);
  });

  test('venueId is read from the top level, else from the venue', () {
    final top = Outing.fromJson('x', {
      'status': 'vote',
      'venueId': 'cafe-nile',
    }, currentUserId: 'youssef');
    expect(top.venueId, 'cafe-nile');
    expect(FakeData.padelDoubles.venueId, 'smash-padel');
    expect(FakeData.escapeRoom.venueId, isNull);
    expect(
      FakeData.escapeRoom.copyWith(venue: FakeData.lockedRoom).venueId,
      'locked-room',
    );
  });

  test('served lines are read but never written', () {
    final back = Outing.fromJson('x', {
      'status': 'confirmed',
      'served': {'sara~shawarma': true, 'shared~sara~mezze': true},
    }, currentUserId: 'youssef');
    expect(back.served, {'sara~shawarma', 'shared~sara~mezze'});
    expect(back.copyWith(served: {'a~b'}).served, {'a~b'});
    expect(back.toJson().containsKey('served'), isFalse);
  });

  test('order lines and how many are left to serve', () {
    final friday = FakeData.fridayDinner;
    // 10 own lines (2 + 3 + 2 + 3) and Sara's shared mezze.
    expect(friday.orderLines, hasLength(11));
    expect(friday.orderLines.first.key, 'youssef~grill');
    final mezze = friday.orderLines.last;
    expect(mezze.key, 'shared~sara~mezze');
    expect(mezze.shared, isTrue);
    expect(friday.remainingToServe, 11);

    final someServed = friday.copyWith(
      served: {'youssef~grill', 'shared~sara~mezze', 'old~line'},
    );
    expect(someServed.remainingToServe, 9, reason: 'unknown keys ignored');

    // Only people going are cooked for: Ali declined here.
    final withoutAli = Outing.fromJson(
      'friday-dinner',
      roundTrip(liveFriday(joined: {'youssef', 'omar'}, declined: {'ali'})),
      currentUserId: 'youssef',
    );
    expect(withoutAli.remainingToServe, 8);
  });

  test('a new outing writes no empty sets and no backend-only keys', () {
    final json = Outing(
      id: 'o1',
      name: 'Lunch',
      date: null,
      organizerId: 'youssef',
      status: OutingStatus.vote,
      members: const [FakeData.youssef, FakeData.sara],
      currentUserId: 'youssef',
      candidates: const [FakeData.cafeNile, FakeData.sakiaRooftop],
    ).toJson();
    expect(json['joined'], {'youssef': true});
    for (final key in [
      'date',
      'venueId',
      'venue',
      'declined',
      'votes',
      'orders',
      'sharedOrders',
      'ordersConfirmed',
      'depositsPaid',
      'paymentStatuses',
      'payments',
      'closedBill',
      'served',
      'exceptionReasons',
      'rejectReason',
      'tableLabel',
      'isLive',
    ]) {
      expect(json.containsKey(key), isFalse, reason: key);
    }
  });

  group('goingIds', () {
    test('in the demo, every member is going', () {
      expect(FakeData.fridayDinner.goingIds, [
        'youssef',
        'sara',
        'omar',
        'ali',
      ]);
      // Even on an invite the user hasn't answered yet.
      expect(FakeData.bowlingNight.goingIds, hasLength(4));
      final declined = FakeData.bowlingNight.copyWith(declined: true);
      expect(declined.goingIds, ['mariam', 'sara', 'omar']);
    });

    test('from the database, pending and declined invitees are not going', () {
      final back = Outing.fromJson(
        'friday-dinner',
        roundTrip(liveFriday(joined: {'youssef', 'ali'}, declined: {'omar'})),
        currentUserId: 'youssef',
      );
      // Sara is the organizer, so she is going without a joined flag.
      // Omar declined; nobody else is pending here.
      expect(back.goingIds, ['youssef', 'sara', 'ali']);

      final pending = Outing.fromJson(
        'friday-dinner',
        roundTrip(liveFriday(joined: {'ali'})),
        currentUserId: 'youssef',
      );
      expect(pending.goingIds, ['sara', 'ali']);
      expect(pending.hasJoined, isFalse);
    });

    test('someone declined after joining is not going', () {
      final back = Outing.fromJson(
        'x',
        roundTrip(liveFriday(joined: {'youssef', 'omar'}, declined: {'omar'})),
        currentUserId: 'youssef',
      );
      expect(back.goingIds, isNot(contains('omar')));
    });

    test('the bill leaves out whoever is not going', () {
      final back = Outing.fromJson(
        'friday-dinner',
        roundTrip(liveFriday(joined: {'youssef', 'omar'})),
        currentUserId: 'youssef',
      );
      // Ali hasn't joined: no share, his items and deposit are left out.
      final bill = back.bill;
      expect(bill.personIds, ['youssef', 'sara', 'omar']);
      expect(bill.items.any((i) => i.ownerId == 'ali'), isFalse);
      expect(bill.depositsPaid.keys, ['sara']);
      expect(back.depositsTotal, const Money.egp(600));
      final split = splitBill(bill);
      expect(split.shares.map((s) => s.personId), ['youssef', 'sara', 'omar']);
    });

    test('joining or declining keeps the full sets in step', () {
      final back = Outing.fromJson(
        'friday-dinner',
        roundTrip(liveFriday(joined: {'ali'})),
        currentUserId: 'youssef',
      );
      final joined = back.copyWith(hasJoined: true);
      expect(joined.joinedIds, {'ali', 'youssef'});
      expect(joined.goingIds, ['youssef', 'sara', 'ali']);
      final declined = back.copyWith(declined: true);
      expect(declined.declinedIds, {'youssef'});
      expect(declined.goingIds, ['sara', 'ali']);
    });
  });

  test('an unknown member reads as "Someone" instead of throwing', () {
    final outing = FakeData.fridayDinner;
    expect(outing.member('gone').name, 'Someone');
    expect(outing.member('gone').id, 'gone');
    expect(outing.nameOf('gone'), 'Someone');
    expect(outing.displayName('gone'), 'Someone');
    expect(outing.member('sara').name, 'Sara');
  });

  test('copyWith sets and clears the reject reason', () {
    final rejected = FakeData.padelDoubles.copyWith(
      status: OutingStatus.rejected,
      rejectReason: 'Courts closed',
    );
    expect(rejected.status, OutingStatus.rejected);
    expect(rejected.rejectReason, 'Courts closed');
    expect(rejected.copyWith().rejectReason, 'Courts closed');
    final again = rejected.copyWith(
      status: OutingStatus.pendingVenue,
      clearRejectReason: true,
    );
    expect(again.rejectReason, isNull);
    expect(again.stage, OutingStage.request);
  });

  group('demo provider', () {
    test('confirming the booking makes the outing confirmed', () {
      final outings = OutingsProvider([
        FakeData.padelDoubles.copyWith(status: OutingStatus.deposits),
      ]);
      outings.confirmBooking('padel-doubles');
      expect(outings.byId('padel-doubles').status, OutingStatus.confirmed);
    });

    test('a cancelled outing is hidden from Home, invites and todos', () {
      final outings = OutingsProvider([
        FakeData.fridayDinner.copyWith(status: OutingStatus.cancelled),
        FakeData.bowlingNight.copyWith(status: OutingStatus.cancelled),
        FakeData.escapeRoom,
      ]);
      expect(outings.upcoming.map((o) => o.id), ['escape-room']);
      expect(outings.invites, isEmpty);
      expect(outings.todos.map((t) => t.outingId), ['escape-room']);
      // The venue still sees it, marked as cancelled.
      expect(outings.bookingsAt('cafe-nile').single.id, 'friday-dinner');
    });

    test('a pending invitee does not block the organizer', () {
      // Live JSON: Youssef organizes, Ali and Mariam joined and paid, Omar
      // is still pending. Everyone going has paid, so the booking todo shows.
      final json = {
        ...FakeData.padelDoubles.toJson(),
        'status': 'deposits',
        'joined': {'youssef': true, 'ali': true, 'mariam': true},
        'depositsPaid': {'youssef': true, 'ali': true, 'mariam': true},
      };
      final outing = Outing.fromJson(
        'padel-doubles',
        roundTrip(json),
        currentUserId: 'youssef',
      );
      expect(outing.goingIds, isNot(contains('omar')));
      final outings = OutingsProvider([outing]);
      expect(outings.todos.single.kind.name, 'booking');
    });
  });

  test('InstaPay is confirmed by the venue like cash (#19)', () {
    expect(PaymentStatus.instapayPending.isPending, isTrue);
    expect(PaymentStatus.instapayPending.isSettled, isFalse);
    expect(PaymentStatus.instapayPending.confirmed, PaymentStatus.paidInstapay);
    expect(PaymentStatus.cashPending.confirmed, PaymentStatus.paidCash);
    expect(PaymentStatus.paidInstapay.isSettled, isTrue);

    final outings = OutingsProvider([
      FakeData.fridayDinner.copyWith(
        paymentStatuses: {
          ...FakeData.fridayDinner.paymentStatuses,
          'youssef': PaymentStatus.instapayPending,
        },
      ),
    ]);
    outings.confirmCash('friday-dinner', 'youssef');
    expect(
      outings.byId('friday-dinner').statusOf('youssef'),
      PaymentStatus.paidInstapay,
    );
  });
}

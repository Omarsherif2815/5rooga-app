import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/outing_writes.dart';

void main() {
  const o = 'outings/-Nx1';

  /// A new live outing organised by Youssef, inviting Sara and Omar.
  Outing newOuting({List<Venue>? places}) {
    final candidates = places ?? [FakeData.cafeNile];
    return Outing(
      id: '-Nx1',
      name: 'Friday dinner',
      date: DateTime(2026, 12, 4, 20),
      organizerId: 'youssef',
      status: OutingStatus.order,
      members: const [FakeData.youssef, FakeData.sara, FakeData.omar],
      currentUserId: 'youssef',
      candidates: candidates,
      venue: candidates.length == 1 ? candidates.first : null,
      createdAt: DateTime.utc(2026, 11, 20, 18),
    );
  }

  group('create', () {
    test('writes the outing and every member\'s index entry', () {
      final outing = newOuting();
      final paths = OutingWrites.create(outing);
      expect(paths.keys, [
        'outings/-Nx1',
        'userOutings/youssef/-Nx1',
        'userOutings/sara/-Nx1',
        'userOutings/omar/-Nx1',
      ]);
      expect(paths['outings/-Nx1'], outing.toJson());
      expect(paths['userOutings/sara/-Nx1'], true);
    });

    test('the outing has what the create rule needs and nothing it bans', () {
      final json =
          OutingWrites.create(newOuting())['outings/-Nx1']
              as Map<String, dynamic>;
      expect(json['organizerId'], 'youssef');
      expect(json['status'], 'order');
      expect(json['venueId'], 'cafe-nile');
      expect((json['members'] as Map).keys, ['youssef', 'sara', 'omar']);
      expect(json['joined'], {'youssef': true});
      for (final banned in [
        'votes',
        'declined',
        'orders',
        'sharedOrders',
        'ordersConfirmed',
        'depositsPaid',
        'paymentStatuses',
        'payments',
        'closedBill',
        'rejectReason',
        'tableLabel',
        'served',
        'isLive',
      ]) {
        expect(json.containsKey(banned), isFalse, reason: banned);
      }
    });
  });

  test('invite adds new members after the others and to their index', () {
    final paths = OutingWrites.invite(newOuting(), const [
      FakeData.sara, // already in: skipped
      FakeData.ali,
      FakeData.mariam,
      FakeData.ali, // twice: once
    ]);
    expect(paths, {
      '$o/members/ali': {'name': 'Ali', 'colorIndex': 2, 'position': 3},
      'userOutings/ali/-Nx1': true,
      '$o/members/mariam': {'name': 'Mariam', 'colorIndex': 4, 'position': 4},
      'userOutings/mariam/-Nx1': true,
    });
    expect(OutingWrites.invite(newOuting(), const [FakeData.sara]), isEmpty);
  });

  test('join, unjoin, decline and undecline write only my own answer', () {
    expect(OutingWrites.join('-Nx1', 'sara'), {
      '$o/joined/sara': true,
      '$o/declined/sara': null,
    });
    expect(OutingWrites.unjoin('-Nx1', 'sara'), {'$o/joined/sara': null});
    expect(OutingWrites.decline('-Nx1', 'sara'), {
      '$o/declined/sara': true,
      '$o/joined/sara': null,
    });
    expect(OutingWrites.undecline('-Nx1', 'sara'), {'$o/declined/sara': null});
  });

  test('vote sets or removes my vote', () {
    expect(OutingWrites.vote('-Nx1', 'sara', 'cafe-nile'), {
      '$o/votes/sara': 'cafe-nile',
    });
    expect(OutingWrites.vote('-Nx1', 'sara', null), {'$o/votes/sara': null});
  });

  test('closeVote writes the venue, its id and the status together', () {
    final paths = OutingWrites.closeVote(
      '-Nx1',
      FakeData.smashPadel,
      OutingStatus.deposits,
    );
    expect(paths, {
      '$o/venue': {...FakeData.smashPadel.toFullJson(), 'id': 'smash-padel'},
      '$o/venueId': 'smash-padel',
      '$o/status': 'deposits',
    });
  });

  test('confirmOrder drops zero lines and removes an empty order', () {
    expect(
      OutingWrites.confirmOrder(
        '-Nx1',
        'sara',
        own: {'mezze': 1, 'koshari': 0, 'grill': 2},
        shared: {'fries': 0},
      ),
      {
        '$o/orders/sara': {'mezze': 1, 'grill': 2},
        '$o/sharedOrders/sara': null,
        '$o/ordersConfirmed/sara': true,
      },
    );
  });

  test('confirmOrder cuts a line to the 50 the rules accept', () {
    expect(Outing.maxQuantity, 50);
    expect(
      OutingWrites.confirmOrder(
        '-Nx1',
        'sara',
        own: {'mezze': 51},
        shared: {'fries': 60, 'grill': 50},
      ),
      {
        '$o/orders/sara': {'mezze': 50},
        '$o/sharedOrders/sara': {'fries': 50, 'grill': 50},
        '$o/ordersConfirmed/sara': true,
      },
    );
  });

  test('advance', () {
    expect(OutingWrites.advance('-Nx1', OutingStatus.pendingVenue), {
      '$o/status': 'pendingVenue',
    });
  });

  test('accept confirms, with a table only when one is given', () {
    expect(OutingWrites.accept('-Nx1'), {'$o/status': 'confirmed'});
    expect(OutingWrites.accept('-Nx1', tableLabel: '  '), {
      '$o/status': 'confirmed',
    });
    expect(OutingWrites.accept('-Nx1', tableLabel: ' table 7 '), {
      '$o/status': 'confirmed',
      '$o/tableLabel': 'table 7',
    });
  });

  test('reject gives the reason; askAgain clears it', () {
    expect(OutingWrites.reject('-Nx1', ' Fully booked that night '), {
      '$o/status': 'rejected',
      '$o/rejectReason': 'Fully booked that night',
    });
    expect(OutingWrites.askAgain('-Nx1'), {
      '$o/status': 'pendingVenue',
      '$o/rejectReason': null,
    });
  });

  test('cancel', () {
    expect(OutingWrites.cancel('-Nx1'), {'$o/status': 'cancelled'});
  });

  test('cash: choose, confirm, then settle', () {
    expect(OutingWrites.chooseCash('-Nx1', 'sara'), {
      '$o/paymentStatuses/sara': 'cashPending',
    });
    expect(OutingWrites.confirmCash('-Nx1', 'sara'), {
      '$o/paymentStatuses/sara': 'paidCash',
    });
    expect(OutingWrites.settle('-Nx1'), {
      '$o/status': 'settled',
      '$o/isLive': false,
    });
  });

  test('markServed sets one line, or deletes it to take it back', () {
    expect(OutingWrites.markServed('-Nx1', 'sara~shawarma', true), {
      '$o/served/sara~shawarma': true,
    });
    expect(OutingWrites.markServed('-Nx1', 'shared~sara~mezze', false), {
      '$o/served/shared~sara~mezze': null,
    });
  });

  test('setDate writes a local ISO string, or removes the date', () {
    expect(OutingWrites.setDate('-Nx1', DateTime(2026, 12, 4, 20)), {
      '$o/date': '2026-12-04T20:00:00.000',
    });
    expect(OutingWrites.setDate('-Nx1', null), {'$o/date': null});
  });

  test('setExceptions replaces the list and the note', () {
    expect(
      OutingWrites.setExceptions('-Nx1', {
        'omar': 'Birthday',
      }, note: 'Omar\'s birthday: he pays nothing.'),
      {
        '$o/exceptionReasons': {'omar': 'Birthday'},
        '$o/exceptionsNote': 'Omar\'s birthday: he pays nothing.',
      },
    );
    expect(OutingWrites.setExceptions('-Nx1', const {}), {
      '$o/exceptionReasons': null,
      '$o/exceptionsNote': null,
    });
  });

  group('statuses', () {
    const plain = Venue(
      id: 'plain',
      name: 'Plain',
      area: 'Dokki',
      kind: VenueKind.cafe,
      deposit: Money.zero,
    );

    test('a new outing votes when there is more than one place', () {
      expect(
        OutingWrites.firstStatus(const [
          FakeData.cafeNile,
          FakeData.smashPadel,
        ], venueHasManager: true),
        OutingStatus.vote,
      );
    });

    test('otherwise it starts with the place\'s first step', () {
      expect(
        OutingWrites.firstStatus(const [
          FakeData.cafeNile,
        ], venueHasManager: true),
        OutingStatus.order,
      );
      expect(
        OutingWrites.firstStatus(const [
          FakeData.smashPadel,
        ], venueHasManager: true),
        OutingStatus.deposits,
      );
      expect(
        OutingWrites.firstStatus(const [plain], venueHasManager: true),
        OutingStatus.pendingVenue,
      );
      expect(
        OutingWrites.firstStatus(const [plain], venueHasManager: false),
        OutingStatus.confirmed,
      );
    });

    test('statusAfter walks order, deposits, then the booking', () {
      OutingStatus after(OutingStatus from, Venue v, {bool manager = true}) =>
          OutingWrites.statusAfter(from, v, venueHasManager: manager);

      expect(after(OutingStatus.vote, FakeData.cafeNile), OutingStatus.order);
      expect(
        after(OutingStatus.order, FakeData.cafeNile),
        OutingStatus.deposits,
      );
      expect(
        after(OutingStatus.deposits, FakeData.cafeNile),
        OutingStatus.pendingVenue,
      );
      expect(
        after(OutingStatus.deposits, FakeData.cafeNile, manager: false),
        OutingStatus.confirmed,
      );
      expect(
        after(OutingStatus.vote, FakeData.smashPadel),
        OutingStatus.deposits,
      );
      // Not a planning step: unchanged.
      expect(
        after(OutingStatus.pendingVenue, FakeData.cafeNile),
        OutingStatus.pendingVenue,
      );
      expect(
        after(OutingStatus.billClosed, FakeData.cafeNile),
        OutingStatus.billClosed,
      );
    });
  });
}

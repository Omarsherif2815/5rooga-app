import 'dart:io';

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
        '$o/sharedWith/sara': null,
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
        '$o/sharedWith/sara': null,
        '$o/ordersConfirmed/sara': true,
      },
    );
  });

  test('advance', () {
    expect(OutingWrites.advance('-Nx1', OutingStatus.pendingVenue), {
      '$o/status': 'pendingVenue',
    });
  });

  test('accept opens the deposits, with a table only when one is given', () {
    const nile = FakeData.cafeNile; // takes a deposit
    expect(OutingWrites.accept('-Nx1', nile), {'$o/status': 'deposits'});
    expect(OutingWrites.accept('-Nx1', nile, tableLabel: '  '), {
      '$o/status': 'deposits',
    });
    expect(OutingWrites.accept('-Nx1', nile, tableLabel: ' table 7 '), {
      '$o/status': 'deposits',
      '$o/tableLabel': 'table 7',
    });
  });

  test('accept books at once at a venue without a deposit', () {
    final free = FakeData.cafeNile.copyWith(deposit: Money.zero);
    expect(OutingWrites.accept('-Nx1', free), {'$o/status': 'confirmed'});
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

  test('InstaPay: pending, then the venue confirms it (#19)', () {
    expect(OutingWrites.chooseCash('-Nx1', 'sara', instapay: true), {
      '$o/paymentStatuses/sara': 'instapayPending',
    });
    expect(OutingWrites.confirmCash('-Nx1', 'sara', instapay: true), {
      '$o/paymentStatuses/sara': 'paidInstapay',
    });
  });

  test('the rules let members choose InstaPay and the venue confirm it', () {
    final rules = File('database.rules.json').readAsStringSync();
    expect(rules, contains("newData.val() === 'instapayPending'"));
    expect(
      rules,
      contains(
        "data.val() === 'instapayPending' && newData.val() === 'paidInstapay'",
      ),
    );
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
        ]),
        OutingStatus.vote,
      );
    });

    test('otherwise it starts with the place\'s first step', () {
      expect(
        OutingWrites.firstStatus(const [FakeData.cafeNile]),
        OutingStatus.order,
      );
      // No paying first: the booking request goes to the venue.
      expect(
        OutingWrites.firstStatus(const [FakeData.smashPadel]),
        OutingStatus.pendingVenue,
      );
      expect(
        OutingWrites.firstStatus(const [plain]),
        OutingStatus.pendingVenue,
      );
    });

    test('statusAfter walks order, the booking request, then deposits', () {
      OutingStatus after(OutingStatus from, Venue v) =>
          OutingWrites.statusAfter(from, v);

      expect(after(OutingStatus.vote, FakeData.cafeNile), OutingStatus.order);
      expect(
        after(OutingStatus.order, FakeData.cafeNile),
        OutingStatus.pendingVenue,
      );
      // The venue accepts: deposits (if it takes one), then booked.
      expect(
        after(OutingStatus.pendingVenue, FakeData.cafeNile),
        OutingStatus.deposits,
      );
      expect(
        after(OutingStatus.deposits, FakeData.cafeNile),
        OutingStatus.confirmed,
      );
      expect(
        after(OutingStatus.vote, FakeData.smashPadel),
        OutingStatus.pendingVenue,
      );
      expect(after(OutingStatus.pendingVenue, plain), OutingStatus.confirmed);
      // Not a step that moves on by itself: unchanged.
      expect(
        after(OutingStatus.rejected, FakeData.cafeNile),
        OutingStatus.rejected,
      );
      expect(
        after(OutingStatus.confirmed, FakeData.cafeNile),
        OutingStatus.confirmed,
      );
      expect(
        after(OutingStatus.billClosed, FakeData.cafeNile),
        OutingStatus.billClosed,
      );
    });
  });

  test('answerShare', () {
    expect(
      OutingWrites.answerShare('-Nx1', 'ali', 'sara', 'mezze', accept: true),
      {'$o/shareReplies/ali/sara~mezze': true},
    );
  });
}

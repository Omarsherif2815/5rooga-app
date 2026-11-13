import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/todos.dart';

import '../fixtures/outings.dart';

void main() {
  late OutingsProvider outings;
  OutingsProvider actions() => outings;
  Outing outing(String id) => outings.byId(id);

  setUp(() => outings = OutingsProvider());

  test('Friday dinner still gives the reference bill', () {
    final split = splitBill(outing('friday-dinner').bill);
    expect(split.subtotal, const Money.egp(2140));
    expect(split.leftToPay, const Money.egp(2333));
    expect(split.shareOf('youssef').toPay, const Money.egp(780));
    expect(split.shareOf('sara').toPay, const Money.egp(645));
    expect(split.shareOf('omar').toPay, Money.zero);
    expect(split.shareOf('ali').toPay, const Money.egp(908));
  });

  test('steps depend on the place', () {
    expect(outing('friday-dinner').stages, [
      OutingStage.order,
      OutingStage.request,
      OutingStage.deposits,
      OutingStage.booked,
      OutingStage.bill,
    ]);
    expect(outing('padel-doubles').stages, [
      OutingStage.request,
      OutingStage.deposits,
      OutingStage.booked,
      OutingStage.bill,
    ]);
    expect(outing('escape-room').stages.first, OutingStage.vote);
  });

  group('voting', () {
    test('the place with most votes leads', () {
      // Ali and Mariam: Locked Room; Sara: Puzzle Box.
      expect(outing('escape-room').leadingVenue, FakeData.lockedRoom);
    });

    test('on a tie the organizer\'s vote decides', () {
      final id = actions().create(
        name: 'Tie',
        date: null,
        places: [FakeData.lockedRoom, FakeData.puzzleBox],
        friends: [FakeData.sara, FakeData.omar],
      );
      // Sara → Locked Room, Omar → Puzzle Box. I break the tie.
      actions().vote(id, FakeData.puzzleBox.id);
      expect(outing(id).leadingVenue, FakeData.puzzleBox);
    });

    test('only the organizer can close the vote', () {
      actions().closeVote('escape-room'); // Ali organizes, not me.
      expect(outing('escape-room').isVoting, isTrue);
      expect(outing('escape-room').venue, isNull);
    });

    test('closing picks the leader and moves to its first step', () {
      final id = actions().create(
        name: 'Escape',
        date: null,
        places: [FakeData.lockedRoom, FakeData.puzzleBox],
        friends: [FakeData.sara],
      );
      actions().closeVote(id);
      expect(outing(id).venue, FakeData.lockedRoom);
      // No ordering at an escape room: straight to deposits.
      expect(outing(id).stage, OutingStage.deposits);
    });
  });

  group('ordering', () {
    test('my order turns into bill items; shared items are shared', () {
      final id = actions().create(
        name: 'Dinner',
        date: null,
        places: [FakeData.cafeNile],
        friends: [FakeData.sara],
      );
      expect(outing(id).stage, OutingStage.order);
      expect(outing(id).hasConfirmedOrder('sara'), isTrue);

      actions().confirmMyOrder(
        id,
        own: {'grill': 2, 'lemon': 0},
        shared: {'mezze': 1},
      );
      final o = outing(id);
      expect(o.ownOrderTotal('youssef'), const Money.egp(570));
      expect(
        o.items.where((i) => i.ownerId == 'youssef').single.name,
        '2 × Mixed grill',
      );
      expect(o.items.where((i) => i.isShared).single.name, 'Mezze platter');
      // Everyone has ordered, so it moves on.
      expect(o.stage, OutingStage.deposits);
    });
  });

  group('deposits and booking', () {
    test('the organizer books once everyone has paid', () {
      final id = actions().create(
        name: 'Bowling',
        date: null,
        places: [FakeData.strikeAlley],
        friends: [FakeData.ali],
      );
      // Ali's deposit is in (fake reply); mine isn't yet.
      actions().confirmBooking(id);
      expect(outing(id).stage, OutingStage.deposits);

      actions().payMyDeposit(id);
      actions().confirmBooking(id);
      expect(outing(id).stage, OutingStage.booked);
    });

    test('a joined invite moves out of invites', () {
      expect(outings.invites.single.id, 'bowling-night');
      actions().join('bowling-night');
      expect(outings.invites, isEmpty);
      expect(outings.upcoming.map((o) => o.id), contains('bowling-night'));
    });
  });

  group('booking handshake (demo)', () {
    OutingsProvider withLunch(Outing lunch) =>
        outings = OutingsProvider(demoOutingsWith(lunch));

    test('no deposit can be paid while the venue waits or said no', () {
      for (final status in [OutingStatus.pendingVenue, OutingStatus.rejected]) {
        withLunch(lunchRequest(status: status));
        actions().payMyDeposit(lunchId);
        expect(outing(lunchId).depositsPaid, isEmpty, reason: status.name);
      }
    });

    test('accept opens the deposits, with an optional table', () async {
      withLunch(lunchRequest());
      expect(await actions().acceptBooking(lunchId, tableLabel: ' t 4 '), true);
      // Café Nile takes a deposit: the deposits open only now (#20).
      expect(outing(lunchId).status, OutingStatus.deposits);
      expect(outing(lunchId).stage, OutingStage.deposits);
      expect(outing(lunchId).tableLabel, 't 4');
      actions().payMyDeposit(lunchId);
      expect(outing(lunchId).depositsPaid, contains('youssef'));
      // Only a booking that is waiting can be answered.
      expect(await actions().acceptBooking(lunchId), isFalse);
      expect(await actions().rejectBooking(lunchId, 'Full'), isFalse);
    });

    test('reject needs a reason, which members then see', () async {
      withLunch(lunchRequest(organizerId: 'sara'));
      expect(await actions().rejectBooking(lunchId, '  '), isFalse);
      expect(outing(lunchId).status, OutingStatus.pendingVenue);

      expect(await actions().rejectBooking(lunchId, ' Fully booked '), true);
      expect(outing(lunchId).status, OutingStatus.rejected);
      expect(outing(lunchId).rejectReason, 'Fully booked');
      expect(
        outings.todos,
        isNot(
          contains(
            isA<Todo>().having((t) => t.kind, 'kind', TodoKind.askAgain),
          ),
        ),
        reason: 'Youssef is not the organizer',
      );
    });

    test('ask again clears the reason (organizer only)', () {
      withLunch(
        lunchRequest(status: OutingStatus.rejected, rejectReason: 'Full'),
      );
      final todo = outings.todos.singleWhere((t) => t.outingId == lunchId);
      expect(todo.kind, TodoKind.askAgain);
      expect(todo.title, "Café Nile can't take you: ask again");
      expect(todo.subtitle, 'They said: Full');

      actions().askAgain(lunchId);
      expect(outing(lunchId).status, OutingStatus.pendingVenue);
      expect(outing(lunchId).rejectReason, isNull);
      expect(outings.todos.where((t) => t.outingId == lunchId), isEmpty);

      withLunch(
        lunchRequest(
          organizerId: 'sara',
          status: OutingStatus.rejected,
          rejectReason: 'Full',
        ),
      );
      actions().askAgain(lunchId);
      expect(outing(lunchId).status, OutingStatus.rejected);
      expect(outing(lunchId).rejectReason, 'Full');
    });

    test('cancel hides the outing from Home and the Inbox', () {
      withLunch(lunchRequest(status: OutingStatus.rejected));
      expect(outings.upcoming.map((o) => o.id), contains(lunchId));
      expect(outings.todos.map((t) => t.outingId), contains(lunchId));

      actions().cancel(lunchId);
      expect(outing(lunchId).status, OutingStatus.cancelled);
      expect(outings.upcoming.map((o) => o.id), isNot(contains(lunchId)));
      expect(outings.todos.map((t) => t.outingId), isNot(contains(lunchId)));
    });

    test('only the organizer cancels, and not once the bill is closed', () {
      // Sara organises Friday dinner.
      actions().cancel('friday-dinner');
      expect(outing('friday-dinner').status, OutingStatus.deposits);

      withLunch(lunchRequest(status: OutingStatus.billClosed));
      actions().cancel(lunchId);
      expect(outing(lunchId).status, OutingStatus.billClosed);
    });

    test('a cancelled invite leaves the invites', () {
      // Bowling night, as if Mariam (its organizer) had cancelled it.
      outings = OutingsProvider([
        FakeData.bowlingNight.copyWith(status: OutingStatus.cancelled),
      ]);
      expect(outings.invites, isEmpty);
      expect(outings.todos, isEmpty);
    });
  });
}

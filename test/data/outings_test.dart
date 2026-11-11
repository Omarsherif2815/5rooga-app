import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/core/money.dart';
import 'package:rooga/core/split/split.dart';
import 'package:rooga/data/fake_data.dart';
import 'package:rooga/data/models.dart';
import 'package:rooga/data/outings_provider.dart';

void main() {
  late ProviderContainer container;
  OutingsController actions() => container.read(outingsProvider.notifier);
  Outing outing(String id) => container.read(outingProvider(id));

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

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
      OutingStage.deposits,
      OutingStage.booked,
      OutingStage.bill,
    ]);
    expect(outing('padel-doubles').stages, [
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
      expect(container.read(invitesProvider).single.id, 'bowling-night');
      actions().join('bowling-night');
      expect(container.read(invitesProvider), isEmpty);
      expect(
        container.read(upcomingProvider).map((o) => o.id),
        contains('bowling-night'),
      );
    });
  });
}

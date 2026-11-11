import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fake_data.dart';
import 'models.dart';

/// Every outing the user is in or invited to. Fake data for now; all
/// screens read from here, so a change on one shows on the others.
final outingsProvider = NotifierProvider<OutingsController, List<Outing>>(
  OutingsController.new,
);

/// One outing by id.
final outingProvider = Provider.family<Outing, String>(
  (ref, id) => ref.watch(outingsProvider).firstWhere((o) => o.id == id),
);

/// Outings the user has joined: dated ones first (soonest first), then the
/// ones whose date is still to be decided.
final upcomingProvider = Provider<List<Outing>>((ref) {
  final joined = [
    for (final o in ref.watch(outingsProvider))
      if (o.hasJoined) o,
  ];
  joined.sort((a, b) {
    final da = a.date, db = b.date;
    if (da == null && db == null) return 0;
    if (da == null) return 1;
    if (db == null) return -1;
    return da.compareTo(db);
  });
  return joined;
});

/// Invites the user hasn't accepted yet.
final invitesProvider = Provider<List<Outing>>(
  (ref) => [
    for (final o in ref.watch(outingsProvider))
      if (!o.hasJoined) o,
  ],
);

/// The current time. Overridden in tests so the greeting is predictable.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

class OutingsController extends Notifier<List<Outing>> {
  var _created = 0;

  @override
  List<Outing> build() => FakeData.outings;

  Outing _get(String id) => state.firstWhere((o) => o.id == id);

  void _update(String id, Outing Function(Outing) change) {
    state = [
      for (final o in state)
        if (o.id == id) change(o) else o,
    ];
  }

  /// Creates an outing organised by the current user and returns its id.
  ///
  /// With more than one place it starts with a vote. Until the backend
  /// exists, the invited friends' votes are filled in straight away.
  String create({
    required String name,
    required DateTime? date,
    required List<Venue> places,
    required List<Member> friends,
  }) {
    assert(places.isNotEmpty && friends.isNotEmpty);
    _created++;
    final id = 'new-$_created';
    final me = FakeData.youssef;

    var outing = Outing(
      id: id,
      name: name,
      date: date,
      organizerId: me.id,
      stage: OutingStage.vote,
      members: [me, ...friends],
      currentUserId: me.id,
      candidates: places,
      venue: places.length == 1 ? places.first : null,
      votes: places.length > 1
          ? {
              for (var i = 0; i < friends.length; i++)
                friends[i].id: places[i % places.length].id,
            }
          : const {},
    );
    if (places.length == 1) {
      outing = _enterStage(outing, outing.stages.first);
    }
    state = [outing, ...state];
    return id;
  }

  /// Accepts an invite.
  void join(String id) => _update(id, (o) => o.copyWith(hasJoined: true));

  /// The current user's vote.
  void vote(String id, String venueId) {
    _update(id, (o) {
      if (!o.isVoting) return o;
      return o.copyWith(votes: {...o.votes, o.currentUserId: venueId});
    });
  }

  /// Organizer only: closes the vote and goes with the leading place.
  void closeVote(String id) {
    _update(id, (o) {
      if (!o.isVoting || !o.isOrganizer) return o;
      final chosen = o.copyWith(venue: o.leadingVenue);
      return _enterStage(chosen, chosen.nextStage(OutingStage.vote));
    });
  }

  /// Saves the current user's order and confirms it.
  void confirmMyOrder(
    String id, {
    required Map<String, int> own,
    required Map<String, int> shared,
  }) {
    _update(id, (o) {
      final me = o.currentUserId;
      var updated = o.copyWith(
        orders: {...o.orders, me: _withoutZeros(own)},
        sharedOrders: {...o.sharedOrders, me: _withoutZeros(shared)},
        ordersConfirmed: {...o.ordersConfirmed, me},
      );
      final everyoneOrdered = updated.members.every(
        (m) => updated.hasConfirmedOrder(m.id),
      );
      if (updated.stage == OutingStage.order && everyoneOrdered) {
        updated = _enterStage(updated, updated.nextStage(OutingStage.order));
      }
      return updated;
    });
  }

  /// Fake payment of the current user's deposit.
  void payMyDeposit(String id) {
    _update(id, (o) {
      final me = o.currentUserId;
      if (o.hasPaidDeposit(me)) return o;
      return o.copyWith(depositsPaid: {...o.depositsPaid, me});
    });
  }

  /// Organizer only, once everyone has paid their deposit: the place is
  /// booked.
  void confirmBooking(String id) {
    _update(id, (o) {
      final everyonePaid = o.members.every((m) => o.hasPaidDeposit(m.id));
      if (!o.isOrganizer || o.stage != OutingStage.deposits || !everyonePaid) {
        return o;
      }
      return o.copyWith(stage: OutingStage.booked);
    });
  }

  /// Moves [o] into [stage] and fills in the friends' fake replies for it.
  Outing _enterStage(Outing o, OutingStage stage) {
    final friends = [
      for (final m in o.members)
        if (m.id != o.currentUserId) m,
    ];
    switch (stage) {
      case OutingStage.order:
        final menu = o.likelyVenue.menu;
        return o.copyWith(
          stage: stage,
          orders: {
            ...o.orders,
            for (var i = 0; i < friends.length; i++)
              friends[i].id: {
                menu[(2 * i + 1) % menu.length].id: 1,
                menu[(2 * i + 4) % menu.length].id: 1,
              },
          },
          ordersConfirmed: {
            ...o.ordersConfirmed,
            for (final f in friends) f.id,
          },
        );
      case OutingStage.deposits:
        return o.copyWith(
          stage: stage,
          depositsPaid: {...o.depositsPaid, for (final f in friends) f.id},
        );
      case OutingStage.vote:
      case OutingStage.booked:
      case OutingStage.bill:
        return o.copyWith(stage: stage);
    }
  }

  static Map<String, int> _withoutZeros(Map<String, int> lines) => {
    for (final e in lines.entries)
      if (e.value > 0) e.key: e.value,
  };

  /// For tests and debugging: the outing with [id].
  Outing byId(String id) => _get(id);
}

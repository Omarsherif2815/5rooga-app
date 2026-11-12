import 'package:flutter/foundation.dart';

import '../services/fake_data.dart';
import '../models/models.dart';
import 'todos.dart';

/// Every outing the user is in or invited to. Fake data for now (the
/// database comes in phase 3); all screens read from here, so a change on one
/// shows on the others.
class OutingsProvider extends ChangeNotifier {
  OutingsProvider([List<Outing>? initial])
    : _outings = initial ?? FakeData.outings;

  List<Outing> _outings;
  var _created = 0;

  List<Outing> get outings => _outings;

  List<Outing> get _state => _outings;
  set _state(List<Outing> value) {
    _outings = value;
    notifyListeners();
  }

  /// One outing by id.
  Outing byId(String id) => _outings.firstWhere((o) => o.id == id);

  /// Outings the user has joined: dated ones first (soonest first), then
  /// the ones whose date is still to be decided.
  List<Outing> get upcoming {
    final joined = [
      for (final o in _outings)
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
  }

  /// Invites the user hasn't accepted or declined yet.
  List<Outing> get invites => [
    for (final o in _outings)
      if (!o.hasJoined && !o.declined) o,
  ];

  /// Everything waiting for the user (shown in the Inbox).
  List<Todo> get todos => todosFor(_outings);

  /// Outings booked at [venueId] (for the venue manager), soonest first.
  List<Outing> bookingsAt(String venueId) {
    final list = [
      for (final o in _outings)
        if (o.venue?.id == venueId) o,
    ];
    list.sort((a, b) {
      final da = a.date, db = b.date;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return da.compareTo(db);
    });
    return list;
  }

  void _update(String id, Outing Function(Outing) change) {
    _state = [
      for (final o in _state)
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
    _state = [outing, ..._state];
    return id;
  }

  /// Accepts an invite.
  void join(String id) => _update(id, (o) => o.copyWith(hasJoined: true));

  /// Undo for [join]: back to being an invite (never for the organizer).
  void unjoin(String id) {
    _update(id, (o) => o.isOrganizer ? o : o.copyWith(hasJoined: false));
  }

  /// Turns down an invite: it disappears from Home and the Inbox.
  void decline(String id) {
    _update(id, (o) => o.hasJoined ? o : o.copyWith(declined: true));
  }

  /// Undo for [decline].
  void undecline(String id) => _update(id, (o) => o.copyWith(declined: false));

  /// Undo for [vote]: puts back [previous] (null means "hadn't voted").
  void restoreVote(String id, String? previous) {
    _update(id, (o) {
      if (!o.isVoting) return o;
      final votes = {...o.votes}..remove(o.currentUserId);
      if (previous != null) votes[o.currentUserId] = previous;
      return o.copyWith(votes: votes);
    });
  }

  /// Organizer only: sets or clears the date.
  void setDate(String id, DateTime? date) {
    _update(id, (o) {
      if (!o.isOrganizer) return o;
      return o.copyWith(date: date, clearDate: date == null);
    });
  }

  /// Organizer only: invites more friends. Until the backend exists, they
  /// catch up straight away (vote, order and deposit as far as the outing
  /// has got).
  void invite(String id, List<Member> friends) {
    _update(id, (o) {
      if (!o.isOrganizer) return o;
      final newcomers = [
        for (final f in friends)
          if (!o.members.any((m) => m.id == f.id)) f,
      ];
      if (newcomers.isEmpty) return o;

      final reached = o.stages.indexOf(o.stage);
      bool past(OutingStage s) =>
          o.stages.contains(s) && reached >= o.stages.indexOf(s);
      final menu = [
        for (final m in o.likelyVenue.menu)
          if (m.available) m,
      ];

      return o.copyWith(
        members: [...o.members, ...newcomers],
        votes: {
          ...o.votes,
          if (o.isVoting)
            for (final f in newcomers) f.id: o.leadingVenue.id,
        },
        orders: {
          ...o.orders,
          if (past(OutingStage.order) && menu.isNotEmpty)
            for (final f in newcomers) f.id: {menu.first.id: 1},
        },
        ordersConfirmed: {
          ...o.ordersConfirmed,
          if (past(OutingStage.order))
            for (final f in newcomers) f.id,
        },
        depositsPaid: {
          ...o.depositsPaid,
          if (past(OutingStage.deposits))
            for (final f in newcomers) f.id,
        },
      );
    });
  }

  /// Organizer only: who pays 0 and why (e.g. {'omar': 'Birthday'}).
  /// Someone who already paid can't be added, and at least one person has
  /// to pay.
  void setExceptions(String id, Map<String, String> reasons) {
    _update(id, (o) {
      if (!o.isOrganizer) return o;
      final allowed = {
        for (final e in reasons.entries)
          if (o.members.any((m) => m.id == e.key) &&
              !o.statusOf(e.key).isSettled)
            e.key: e.value,
      };
      if (allowed.length >= o.members.length) return o;
      return o.copyWith(exceptionReasons: allowed, clearExceptionsNote: true);
    });
  }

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

  /// The current user paid their share (online), or chose to pay cash.
  void setMyPayment(String id, PaymentStatus status) {
    _update(id, (o) {
      if (o.statusOf(o.currentUserId) != PaymentStatus.notPaid) return o;
      return o.copyWith(
        paymentStatuses: {...o.paymentStatuses, o.currentUserId: status},
      );
    });
  }

  /// Venue only: the cash from [memberId] has been received.
  void confirmCash(String id, String memberId) {
    _update(id, (o) {
      if (o.statusOf(memberId) != PaymentStatus.cashPending) return o;
      return o.copyWith(
        paymentStatuses: {
          ...o.paymentStatuses,
          memberId: PaymentStatus.paidCash,
        },
      );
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
        final menu = [
          for (final m in o.likelyVenue.menu)
            if (m.available) m,
        ];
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
}

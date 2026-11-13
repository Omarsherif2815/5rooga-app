import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:rooga/app.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';
import 'package:rooga/models/json.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/payments_provider.dart';
import 'package:rooga/providers/todos.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/db_stream.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/outing_writes.dart';
import 'package:rooga/services/outings_api.dart';
import 'package:rooga/services/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tiny in-memory database shared by every "phone" in a test. Writes
/// are applied as the real database would (a multi-path PATCH of the
/// root), and every watcher of a path gets the new value.
class SharedDb {
  Object? tree;

  /// Venues with a manager on 5rooga (`venueManagers/{id}`).
  final managers = <String>{};

  /// Every write, in order.
  final writes = <Map<String, Object?>>[];

  /// While true, every write fails as if offline.
  var offline = false;

  /// Paths whose readers lose access (the stream ends with DbReadDenied).
  final denied = <String>{};

  final _changes = StreamController<void>.broadcast(sync: true);

  void apply(Map<String, Object?> paths) {
    tree = applyEvent(tree, DbEvent(DbEventType.patch, data: paths));
    _changes.add(null);
  }

  void deny(String path) {
    denied.add(path);
    _changes.add(null);
  }

  Object? at(String path) {
    Object? node = tree;
    for (final key in path.split('/')) {
      if (node is! Map) return null;
      node = node[key];
    }
    return node;
  }

  /// [path] now and after every change (each value once).
  Stream<Object?> watch(String path) {
    late final StreamController<Object?> controller;
    StreamSubscription<void>? changes;
    String? last;
    void emit() {
      if (denied.contains(path)) {
        controller.addError(const DbReadDenied());
        changes?.cancel();
        controller.close();
        return;
      }
      final value = at(path);
      final text = jsonEncode(value);
      if (text == last) return;
      last = text;
      controller.add(value);
    }

    controller = StreamController<Object?>(
      onListen: () {
        changes = _changes.stream.listen((_) => emit());
        emit();
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }
}

/// A test-only [OutingsApi]: its streams and writes go to a [SharedDb],
/// never to the network.
class FakeOutingsApi extends OutingsApi {
  FakeOutingsApi(this.shared)
    : super(
        DbApi(
          baseUrl: 'https://rooga-test.firebaseio.com',
          client: MockClient((_) async => fail('no network in tests')),
        ),
      );

  final SharedDb shared;
  var streamsOpened = 0;

  Outing? _outing(String id, Object? json, String uid) => json is Map
      ? Outing.fromJson(id, jsonMap(json), currentUserId: uid)
      : null;

  @override
  Future<void> update(Map<String, Object?> paths) async {
    await Future<void>.delayed(Duration.zero);
    if (shared.offline) throw http.ClientException('offline');
    shared.writes.add(paths);
    shared.apply(paths);
  }

  @override
  Future<Outing?> fetch(String id, {required String currentUserId}) async {
    await Future<void>.delayed(Duration.zero);
    if (shared.offline) throw http.ClientException('offline');
    return _outing(id, shared.at('outings/$id'), currentUserId);
  }

  @override
  Stream<Set<String>> watchIndex(String uid) =>
      shared.watch('userOutings/$uid').map(idSetFromJson);

  @override
  Stream<Outing?> watchOuting(String id, {required String currentUserId}) {
    streamsOpened++;
    return shared
        .watch('outings/$id')
        .map((json) => _outing(id, json, currentUserId));
  }

  @override
  Stream<List<Outing>> watchBookings(
    String venueId, {
    required String managerUid,
  }) => shared
      .watch('outings')
      .map(
        (json) => [
          for (final e in jsonMap(json).entries)
            if (jsonMap(e.value)['venueId'] == venueId)
              _outing(e.key, e.value, managerUid)!,
        ],
      );

  @override
  Future<bool> hasManager(String venueId) async =>
      shared.managers.contains(venueId);
}

Session session(String uid, {UserRole role = UserRole.member, String? venue}) =>
    Session(
      uid: uid,
      email: '$uid@5rooga.test',
      idToken: 'id-$uid',
      refreshToken: 'refresh-$uid',
      expiresAt: DateTime(2030),
      role: role,
      venueId: venue,
    );

/// Lets every stream event, microtask and fake write run.
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Map<String, Object?> member(String name, int position) => {
  'name': name,
  'colorIndex': position,
  'position': position,
};

/// A vote between Café Nile and Puzzle Box, organised by Youssef; Sara has
/// joined, Omar is still invited.
Map<String, Object?> voteJson() => {
  'name': 'Friday dinner',
  'organizerId': 'youssef',
  'createdAt': '2026-11-20T10:00:00.000Z',
  'status': 'vote',
  'members': {
    'youssef': member('Youssef', 0),
    'sara': member('Sara', 1),
    'omar': member('Omar', 2),
  },
  'candidates': {
    'cafe-nile': {...FakeData.cafeNile.toFullJson(), 'position': 0},
    'puzzle-box': {...FakeData.puzzleBox.toFullJson(), 'position': 1},
  },
  'joined': {'youssef': true, 'sara': true},
};

/// Ordering at [venue] (Café Nile by default): Youssef and Sara are going.
Map<String, Object?> orderJson({Venue venue = FakeData.cafeNile}) => {
  'name': 'Lunch',
  'organizerId': 'youssef',
  'status': 'order',
  'venueId': venue.id,
  'venue': {...venue.toFullJson(), 'id': venue.id},
  'members': {
    'youssef': member('Youssef', 0),
    'sara': member('Sara', 1),
    'omar': member('Omar', 2),
  },
  'candidates': {
    venue.id: {...venue.toFullJson(), 'position': 0},
  },
  'joined': {'youssef': true, 'sara': true},
};

SharedDb seeded(String id, Map<String, Object?> outing) => SharedDb()
  ..apply({
    'outings/$id': outing,
    'userOutings/youssef/$id': true,
    'userOutings/sara/$id': true,
    'userOutings/omar/$id': true,
  });

/// A signed-in member's provider on [db].
Future<OutingsProvider> phone(
  SharedDb db,
  String uid, {
  Member? me,
  FakeOutingsApi? api,
}) async {
  final outings = OutingsProvider(null, api ?? FakeOutingsApi(db))
    ..useSession(session(uid), me: me);
  addTearDown(outings.dispose);
  await settle();
  return outings;
}

void main() {
  group('AppProviders', wiringTests);

  test('starts empty and loads the outings in the index', () async {
    final db = seeded('-N1', voteJson());
    final outings = OutingsProvider(null, FakeOutingsApi(db));
    addTearDown(outings.dispose);
    expect(outings.outings, isEmpty, reason: 'no fake outings in live mode');
    expect(outings.isLive, isTrue);

    outings.useSession(session('youssef'));
    expect(outings.outings, isEmpty, reason: 'deferred to a microtask');
    await settle();
    expect(outings.byId('-N1').name, 'Friday dinner');
    expect(outings.byId('-N1').hasJoined, isTrue);
  });

  test('a stream event updates byId', () async {
    final db = seeded('-N1', voteJson());
    final outings = await phone(db, 'youssef');

    db.apply({'outings/-N1/date': '2026-12-04T20:00:00.000'});
    await settle();
    expect(outings.byId('-N1').date, DateTime(2026, 12, 4, 20));
  });

  test('two phones see each other\'s votes', () async {
    final db = seeded('-N1', voteJson());
    final youssef = await phone(db, 'youssef');
    final sara = await phone(db, 'sara');

    sara.vote('-N1', 'puzzle-box');
    expect(
      sara.byId('-N1').votes['sara'],
      'puzzle-box',
      reason: 'shown at once',
    );
    await sara.pendingWrites;
    await settle();
    expect(db.writes.last, {'outings/-N1/votes/sara': 'puzzle-box'});
    expect(youssef.byId('-N1').votes['sara'], 'puzzle-box');

    youssef.vote('-N1', 'cafe-nile');
    await youssef.pendingWrites;
    await settle();
    expect(sara.byId('-N1').votes, {
      'sara': 'puzzle-box',
      'youssef': 'cafe-nile',
    });
  });

  test('a failed vote reads the outing again and sets lastError', () async {
    final db = seeded('-N1', voteJson());
    final outings = await phone(db, 'youssef');
    db.offline = true;

    outings.vote('-N1', 'puzzle-box');
    expect(outings.byId('-N1').votes['youssef'], 'puzzle-box');
    // The re-read fails too while offline: what is shown stays.
    await outings.pendingWrites;
    expect(
      outings.lastError,
      "Couldn't save your vote. Check your connection.",
    );

    // Back online the write fails once more; this time the re-read shows
    // the database's copy (no vote).
    outings.clearLastError();
    db.offline = false;
    final failing = _FailingWrites(db);
    final second = await phone(db, 'youssef', api: failing);
    second.vote('-N1', 'puzzle-box');
    await second.pendingWrites;
    expect(second.byId('-N1').votes.containsKey('youssef'), isFalse);
    expect(second.lastError, "Couldn't save your vote. Check your connection.");
  });

  test(
    'a write whose answer never comes fails and lets the next one go',
    () async {
      final db = seeded('-N1', voteJson());
      final api = _HungFirstWrite(db);
      final outings = await phone(db, 'youssef', api: api);

      outings.vote('-N1', 'puzzle-box');
      outings.setDate('-N1', DateTime.utc(2026, 12, 4, 18));
      await outings.pendingWrites;
      expect(
        outings.lastError,
        "Couldn't save your vote. Check your connection.",
      );
      expect(outings.byId('-N1').votes.containsKey('youssef'), isFalse);
      expect(db.writes, hasLength(1), reason: 'the date was still sent');
      expect(db.at('outings/-N1/date'), isNotNull);
    },
  );

  group('the last order confirmation writes the next status', () {
    // Omar declined, so Youssef is the last one to order.
    test('Café Nile takes a deposit: order → deposits', () async {
      final db = seeded('-N2', {
        ...orderJson(),
        'declined': {'omar': true},
        'orders': {
          'sara': {'mezze': 1},
        },
        'ordersConfirmed': {'sara': true},
      });
      final outings = await phone(db, 'youssef');

      outings.confirmMyOrder(
        '-N2',
        own: {'mezze': 2, 'koshari': 0},
        shared: {},
      );
      await outings.pendingWrites;
      await settle();
      expect(db.writes, [
        {
          'outings/-N2/orders/youssef': {'mezze': 2},
          'outings/-N2/sharedOrders/youssef': null,
          'outings/-N2/ordersConfirmed/youssef': true,
        },
        {'outings/-N2/status': 'deposits'},
      ]);
      expect(outings.byId('-N2').status, OutingStatus.deposits);
    });

    test('no deposit and a venue manager: order → pendingVenue', () async {
      final venue = FakeData.cafeNile.copyWith(deposit: Money.zero);
      final db = seeded('-N2', {
        ...orderJson(venue: venue),
        'declined': {'omar': true},
        'ordersConfirmed': {'sara': true},
      })..managers.add('cafe-nile');
      final outings = await phone(db, 'youssef');

      outings.confirmMyOrder('-N2', own: {'mezze': 1}, shared: {});
      await outings.pendingWrites;
      expect(db.writes.last, {'outings/-N2/status': 'pendingVenue'});
    });

    test('no deposit and no manager: order → confirmed', () async {
      final venue = FakeData.cafeNile.copyWith(deposit: Money.zero);
      final db = seeded('-N2', {
        ...orderJson(venue: venue),
        'declined': {'omar': true},
        'ordersConfirmed': {'sara': true},
      });
      final outings = await phone(db, 'youssef');

      outings.confirmMyOrder('-N2', own: {'mezze': 1}, shared: {});
      await outings.pendingWrites;
      expect(db.writes.last, {'outings/-N2/status': 'confirmed'});
    });

    test('not the last one: the status stays, no fake replies', () async {
      final db = seeded('-N2', orderJson());
      final outings = await phone(db, 'youssef');

      outings.confirmMyOrder('-N2', own: {'mezze': 1}, shared: {});
      await outings.pendingWrites;
      await settle();
      expect(db.writes, hasLength(1));
      final outing = outings.byId('-N2');
      expect(outing.status, OutingStatus.order);
      expect(outing.ordersConfirmed, {'youssef'}, reason: 'Sara still to go');
    });
  });

  group('a friend who hasn\'t answered holds up ordering', () {
    test('the organizer\'s own order doesn\'t finish the step', () async {
      final db = seeded('-N2', {
        ...orderJson(),
        'joined': {'youssef': true},
      });
      final youssef = await phone(db, 'youssef');

      youssef.confirmMyOrder('-N2', own: {'mezze': 1}, shared: {});
      await youssef.pendingWrites;
      await settle();
      expect(db.writes, hasLength(1));
      expect(youssef.byId('-N2').status, OutingStatus.order);

      // Sara joins later and can still order; Omar is still to answer.
      final sara = await phone(db, 'sara');
      sara.join('-N2');
      sara.confirmMyOrder('-N2', own: {'koshari': 1}, shared: {});
      await sara.pendingWrites;
      await settle();
      expect(db.at('outings/-N2/ordersConfirmed/sara'), isTrue);
      expect(sara.byId('-N2').status, OutingStatus.order);

      // The organizer closes the orders without Omar (Sara can't).
      sara.closeOrders('-N2');
      await sara.pendingWrites;
      expect(db.at('outings/-N2/status'), 'order');
      youssef.closeOrders('-N2');
      await youssef.pendingWrites;
      expect(db.writes.last, {'outings/-N2/status': 'deposits'});
      expect(youssef.byId('-N2').status, OutingStatus.deposits);
    });

    test('the organizer gets a to-do to close the orders', () async {
      final db = seeded('-N2', {
        ...orderJson(),
        'orders': {
          'youssef': {'mezze': 1},
          'sara': {'koshari': 1},
        },
        'ordersConfirmed': {'youssef': true, 'sara': true},
      });
      final youssef = await phone(db, 'youssef');
      final sara = await phone(db, 'sara');

      final todo = youssef.todos.single;
      expect(todo.kind, TodoKind.closeOrders);
      expect(todo.title, 'Close the orders for Lunch');
      expect(todo.subtitle, contains("haven't answered"));
      expect(sara.todos, isEmpty, reason: 'only the organizer closes');
    });

    test('closing orders waits until everyone going has ordered', () async {
      final db = seeded('-N2', orderJson());
      final youssef = await phone(db, 'youssef');
      youssef.closeOrders('-N2');
      await youssef.pendingWrites;
      expect(db.writes, isEmpty);
    });
  });

  test('only votes from people going count', () {
    // Sara voted and then declined; Omar voted without joining.
    final outing = Outing.fromJson(
      '-N1',
      jsonMap({
        ...voteJson(),
        'declined': {'sara': true},
        'votes': {
          'youssef': 'cafe-nile',
          'sara': 'puzzle-box',
          'omar': 'puzzle-box',
        },
      }),
      currentUserId: 'youssef',
    );
    expect(outing.goingIds, ['youssef']);
    expect(outing.goingVotes, {'youssef': 'cafe-nile'});
    expect(outing.votesFor('puzzle-box'), 0);
    expect(outing.votesFor('cafe-nile'), 1);
    expect(outing.leadingVenue.id, 'cafe-nile');
  });

  test('live payments wait for the bill to close', () async {
    final db = seeded('-N4', {
      ...pendingJson(),
      'status': 'confirmed',
      'paymentStatuses': {'sara': 'cashPending'},
    });
    final youssef = await phone(db, 'youssef');
    final user = UserProvider();
    final points = user.points;
    final payments = PaymentsProvider(outings: youssef, user: user);
    expect(payments.canPay('-N4'), isFalse);

    // Nothing would be saved, and the next update would undo it.
    payments.pay('-N4');
    expect(youssef.byId('-N4').statusOf('youssef'), PaymentStatus.notPaid);
    expect(user.points, points);
    youssef.confirmCash('-N4', 'sara');
    expect(youssef.byId('-N4').statusOf('sara'), PaymentStatus.cashPending);
    await youssef.pendingWrites;
    expect(db.writes, isEmpty);

    // Open once the bill is closed; the demo is unchanged.
    db.apply({'outings/-N4/status': 'billClosed'});
    await settle();
    expect(payments.canPay('-N4'), isTrue);
    final demo = PaymentsProvider(outings: OutingsProvider(), user: user);
    expect(demo.canPay('friday-dinner'), isTrue);
  });

  test('someone not going has no share (no crash looking it up)', () async {
    final db = seeded('-N2', {
      ...orderJson(),
      'orders': {
        'youssef': {'mezze': 1},
      },
      'ordersConfirmed': {'youssef': true},
    });
    final omar = await phone(db, 'omar');
    final outing = omar.byId('-N2');
    expect(outing.isGoing, isFalse);
    expect(outing.items, isNotEmpty);
    final split = splitBill(outing.bill);
    expect(split.shares.map((s) => s.personId), isNot(contains('omar')));
    expect(split.shareOf('omar').toPay, Money.zero);
    expect(explainShare(outing.bill, 'omar').toPay, Money.zero);
  });

  test('closing the vote writes venue, venueId and status at once', () async {
    final db = seeded('-N1', {
      ...voteJson(),
      'votes': {'sara': 'puzzle-box'},
    });
    final outings = await phone(db, 'youssef');

    outings.closeVote('-N1');
    expect(outings.byId('-N1').venue, isNotNull);
    await outings.pendingWrites;
    final write = db.writes.single;
    expect(write['outings/-N1/venueId'], 'puzzle-box');
    expect(write['outings/-N1/status'], 'deposits');
    expect((write['outings/-N1/venue'] as Map)['id'], 'puzzle-box');
  });

  test('create writes the outing and every index entry in one go', () async {
    final db = SharedDb();
    final youssef = await phone(
      db,
      'youssef',
      me: const Member(id: 'youssef', name: 'Youssef', colorIndex: 0),
    );
    final sara = await phone(db, 'sara');
    final venue = FakeData.cafeNile.copyWith(
      needsPreorder: false,
      deposit: Money.zero,
    );

    final id = youssef.create(
      name: 'Coffee',
      date: null,
      places: [venue],
      friends: [FakeData.sara],
    );
    expect(youssef.byId(id).name, 'Coffee', reason: 'shown at once');
    await youssef.pendingWrites;
    await settle();

    final write = db.writes.single;
    expect(write.keys, {
      'outings/$id',
      'userOutings/youssef/$id',
      'userOutings/sara/$id',
    });
    final json = write['outings/$id'] as Map<String, dynamic>;
    expect(json['organizerId'], 'youssef');
    // No manager for this venue: the booking is simply noted.
    expect(json['status'], 'confirmed');
    expect(json['joined'], {'youssef': true});
    expect(json.containsKey('votes'), isFalse, reason: 'no fake votes');
    expect(json['members'], {
      'youssef': {'name': 'Youssef', 'colorIndex': 0, 'position': 0},
      'sara': {'name': 'Sara', 'colorIndex': 1, 'position': 1},
    });

    expect(youssef.byId(id).status, OutingStatus.confirmed);
    expect(youssef.upcoming.map((o) => o.id), contains(id));
    // Sara's phone gets it through her index, as an invite.
    expect(sara.invites.map((o) => o.id), [id]);
  });

  test('a create that fails is taken back', () async {
    final db = SharedDb()..offline = true;
    final outings = await phone(db, 'youssef');

    final id = outings.create(
      name: 'Coffee',
      date: null,
      places: [FakeData.cafeNile, FakeData.puzzleBox],
      friends: [FakeData.sara],
    );
    expect(outings.tryById(id), isNotNull);
    await outings.pendingWrites;
    expect(outings.tryById(id), isNull);
    expect(
      outings.lastError,
      "Couldn't create the outing. Check your connection.",
    );
  });

  test('join and decline write only the user\'s own answer', () async {
    final db = seeded('-N1', voteJson());
    final omar = await phone(db, 'omar');
    expect(omar.invites.map((o) => o.id), ['-N1']);

    omar.join('-N1');
    await omar.pendingWrites;
    expect(db.writes.last, {
      'outings/-N1/joined/omar': true,
      'outings/-N1/declined/omar': null,
    });
    await settle();
    expect(omar.upcoming.map((o) => o.id), ['-N1']);
    expect(omar.byId('-N1').goingIds, ['youssef', 'sara', 'omar']);
  });

  test('manager bookings never appear in invites or todos', () async {
    final db = seeded('-N2', orderJson());
    final manager = OutingsProvider(null, FakeOutingsApi(db))
      ..useSession(
        session('uid-omar', role: UserRole.venueManager, venue: 'cafe-nile'),
      );
    addTearDown(manager.dispose);
    await settle();

    expect(manager.bookingsAt('cafe-nile').map((o) => o.id), ['-N2']);
    expect(manager.bookings.map((o) => o.id), ['-N2']);
    expect(manager.tryById('-N2'), isNotNull);
    expect(manager.invites, isEmpty);
    expect(manager.todos, isEmpty);
    expect(manager.upcoming, isEmpty);

    final updates = <List<String>>[];
    final sub = manager.bookingsStream.listen(
      (list) => updates.add([for (final o in list) o.id]),
    );
    addTearDown(sub.cancel);
    await settle();
    db.apply({'outings/-N3': orderJson()});
    await settle();
    expect(updates, [
      ['-N2'],
      ['-N2', '-N3'],
    ]);
  });

  test('watch(id) follows the outing', () async {
    final db = seeded('-N1', voteJson());
    final outings = await phone(db, 'youssef');

    final names = <String?>[];
    final sub = outings.watch('-N1').listen((o) => names.add(o?.name));
    addTearDown(sub.cancel);
    await settle();
    db.apply({'outings/-N1/name': 'Dinner'});
    await settle();
    expect(names, ['Friday dinner', 'Dinner']);
  });

  test('watch(id) loads an outing that is not in the index yet', () async {
    final db = SharedDb()..apply({'outings/-N9': voteJson()});
    final outings = await phone(db, 'youssef');
    expect(outings.tryById('-N9'), isNull);

    final seen = <Outing?>[];
    final sub = outings.watch('-N9').listen(seen.add);
    addTearDown(sub.cancel);
    await settle();
    expect(seen.first, isNull);
    expect(seen.last?.name, 'Friday dinner');
  });

  test('losing access removes the outing and says so', () async {
    final db = seeded('-N1', voteJson());
    final outings = await phone(db, 'sara');

    db.deny('outings/-N1');
    await settle();
    expect(outings.tryById('-N1'), isNull);
    expect(outings.lastError, "You're no longer in this outing.");
  });

  test('pauseLive closes the streams and resumeLive catches up', () async {
    final db = seeded('-N1', voteJson());
    final outings = await phone(db, 'youssef');

    outings.pauseLive();
    db.apply({'outings/-N1/name': 'While away'});
    await settle();
    expect(outings.byId('-N1').name, 'Friday dinner');

    outings.resumeLive();
    await settle();
    expect(outings.byId('-N1').name, 'While away');
  });

  test('at most 10 outings stream; older ones are read once', () async {
    final db = SharedDb();
    for (var i = 10; i < 22; i++) {
      db.apply({'outings/-N$i': voteJson(), 'userOutings/youssef/-N$i': true});
    }
    final api = FakeOutingsApi(db);
    final outings = await phone(db, 'youssef', api: api);
    expect(outings.outings, hasLength(12), reason: 'older ones read once');
    expect(api.streamsOpened, OutingsProvider.maxStreams);
  });

  group('booking handshake', bookingTests);

  test('sign-out clears; the demo ignores sessions', () async {
    final db = seeded('-N1', voteJson());
    final outings = await phone(db, 'youssef');
    expect(outings.outings, hasLength(1));

    outings.useSession(null);
    await settle();
    expect(outings.outings, isEmpty);

    final demo = OutingsProvider()..useSession(session('sara'));
    addTearDown(demo.dispose);
    await settle();
    expect(demo.outings, FakeData.outings);
    expect(demo.isLive, isFalse);
  });
}

/// Shows how many outings the signed-in member has.
class OutingCount extends StatelessWidget {
  const OutingCount({super.key});

  @override
  Widget build(BuildContext context) =>
      Text('${context.watch<OutingsProvider>().outings.length} outings');
}

/// The app's providers follow the session: sign-in streams Sara's outings,
/// sign-out clears them.
void wiringTests() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('AppProviders passes the session to the outings', (tester) async {
    final shared = seeded('-N1', voteJson())
      ..apply({'userOutings/uid-sara/-N1': true});
    final client = MockClient((request) async {
      if (request.url.host == 'identitytoolkit.googleapis.com') {
        return http.Response(
          jsonEncode({
            'localId': 'uid-sara',
            'email': 'sara@5rooga.test',
            'idToken': 'id-sara',
            'refreshToken': 'refresh-sara',
            'expiresIn': '3600',
          }),
          200,
        );
      }
      // users/uid-sara
      return http.Response(jsonEncode({'name': 'Sara', 'role': 'member'}), 200);
    });
    final db = DbApi(
      baseUrl: 'https://rooga-test.firebaseio.com',
      client: client,
    );
    final services = Services(
      db: db,
      auth: AuthApi(apiKey: 'test-key', client: client),
      outings: FakeOutingsApi(shared),
    );
    final auth = AuthProvider(services);
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      AppProviders(
        services: services,
        auth: auth,
        child: const MaterialApp(home: Scaffold(body: OutingCount())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0 outings'), findsOneWidget, reason: 'no fake outings');

    await tester.runAsync(
      () => auth.signIn(email: 'sara@5rooga.test', password: 'secret1'),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('1 outings'), findsOneWidget);

    await tester.runAsync(auth.signOut);
    await tester.pumpAndSettle();
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('0 outings'), findsOneWidget);
  });
}

/// Writes always fail, but reads work (a write the rules refuse).
class _FailingWrites extends FakeOutingsApi {
  _FailingWrites(super.shared);

  @override
  Future<void> update(Map<String, Object?> paths) async {
    await Future<void>.delayed(Duration.zero);
    throw const DbException(401, 'Permission denied');
  }
}

/// Planned at Café Nile and waiting for the venue: Youssef organises, Sara
/// has joined; both ordered and paid their deposit.
Map<String, Object?> pendingJson() => {
  ...orderJson(),
  'status': 'pendingVenue',
  'orders': {
    'youssef': {'grill': 1},
    'sara': {'shawarma': 1},
  },
  'ordersConfirmed': {'youssef': true, 'sara': true},
  'depositsPaid': {'youssef': true, 'sara': true},
};

/// Café Nile's manager, streaming its bookings.
Future<OutingsProvider> venuePhone(SharedDb db, {FakeOutingsApi? api}) async {
  final outings = OutingsProvider(null, api ?? FakeOutingsApi(db))
    ..useSession(
      session('uid-manager', role: UserRole.venueManager, venue: 'cafe-nile'),
    );
  addTearDown(outings.dispose);
  await settle();
  return outings;
}

/// Accept, reject, ask again, cancel, and the last deposit.
void bookingTests() {
  test('the venue accepts with a table; the organizer sees it', () async {
    final db = seeded('-N4', pendingJson())..managers.add('cafe-nile');
    final venue = await venuePhone(db);
    final youssef = await phone(db, 'youssef');

    final saving = venue.acceptBooking('-N4', tableLabel: '  table 4 ');
    expect(
      venue.byId('-N4').status,
      OutingStatus.pendingVenue,
      reason: 'shown only once it is saved',
    );
    expect(await saving, isTrue);
    expect(venue.byId('-N4').status, OutingStatus.confirmed);
    expect(db.writes.single, {
      'outings/-N4/status': 'confirmed',
      'outings/-N4/tableLabel': 'table 4',
    });
    await settle();
    expect(youssef.byId('-N4').status, OutingStatus.confirmed);
    expect(youssef.byId('-N4').tableLabel, 'table 4');
  });

  test('accepting without a table writes only the status', () async {
    final db = seeded('-N4', pendingJson())..managers.add('cafe-nile');
    final venue = await venuePhone(db);

    expect(await venue.acceptBooking('-N4', tableLabel: '  '), isTrue);
    expect(db.writes.single, {'outings/-N4/status': 'confirmed'});
    // Not waiting any more: a second answer does nothing.
    expect(await venue.acceptBooking('-N4'), isFalse);
    expect(await venue.rejectBooking('-N4', 'Full'), isFalse);
    expect(db.writes, hasLength(1));
  });

  test('the venue rejects with a reason; members see it', () async {
    final db = seeded('-N4', pendingJson())..managers.add('cafe-nile');
    final venue = await venuePhone(db);
    final sara = await phone(db, 'sara');

    expect(await venue.rejectBooking('-N4', '   '), isFalse);
    expect(db.writes, isEmpty, reason: 'a reason is required');

    expect(await venue.rejectBooking('-N4', ' Fully booked '), isTrue);
    expect(db.writes.single, {
      'outings/-N4/status': 'rejected',
      'outings/-N4/rejectReason': 'Fully booked',
    });
    await settle();
    final seen = sara.byId('-N4');
    expect(seen.status, OutingStatus.rejected);
    expect(seen.rejectReason, 'Fully booked');
    expect(sara.todos, isEmpty, reason: 'only the organizer asks again');
  });

  test('the venue marks a line served, then takes it back', () async {
    final db = seeded('-N4', {...pendingJson(), 'status': 'confirmed'})
      ..managers.add('cafe-nile');
    final venue = await venuePhone(db);
    final sara = await phone(db, 'sara');
    expect(venue.byId('-N4').remainingToServe, 2);

    venue.markServed('-N4', 'sara~shawarma', true);
    expect(venue.byId('-N4').remainingToServe, 1, reason: 'shown at once');
    await venue.pendingWrites;
    expect(db.writes.single, {'outings/-N4/served/sara~shawarma': true});
    await settle();
    expect(sara.byId('-N4').served, {'sara~shawarma'});

    venue.markServed('-N4', 'sara~shawarma', true); // already: no write
    venue.markServed('-N4', 'sara~shawarma', false);
    await venue.pendingWrites;
    expect(db.writes, hasLength(2));
    expect(db.writes.last, {'outings/-N4/served/sara~shawarma': null});
    expect(venue.byId('-N4').remainingToServe, 2);
  });

  test('a bookings query the rules refuse says so', () async {
    final db = seeded('-N4', pendingJson())..deny('outings');
    final venue = await venuePhone(db);
    expect(venue.bookings, isEmpty);
    // Shown on the Bookings screen with Retry (P6-T1), not as a SnackBar.
    expect(venue.listError, "Couldn't load your venue's bookings.");
    expect(venue.listLoading, isFalse);
  });

  test('a failed answer keeps the request and says so', () async {
    final db = seeded('-N4', pendingJson())..managers.add('cafe-nile');
    final venue = await venuePhone(db, api: _FailingWrites(db));

    expect(await venue.rejectBooking('-N4', 'Fully booked'), isFalse);
    expect(venue.byId('-N4').status, OutingStatus.pendingVenue);
    expect(
      venue.lastError,
      "Couldn't turn the booking down. Check your connection.",
    );

    venue.clearLastError();
    expect(await venue.acceptBooking('-N4'), isFalse);
    expect(venue.byId('-N4').status, OutingStatus.pendingVenue);
    expect(
      venue.lastError,
      "Couldn't accept the booking. Check your connection.",
    );
  });

  test('ask again clears the reason; only the organizer can', () async {
    final db = seeded('-N4', {
      ...pendingJson(),
      'status': 'rejected',
      'rejectReason': 'Fully booked',
    });
    final sara = await phone(db, 'sara');
    final youssef = await phone(db, 'youssef');
    expect(youssef.todos.single.title, "Café Nile can't take you: ask again");

    sara.askAgain('-N4');
    await sara.pendingWrites;
    expect(db.writes, isEmpty);

    youssef.askAgain('-N4');
    final shown = youssef.byId('-N4');
    expect(shown.status, OutingStatus.pendingVenue, reason: 'shown at once');
    expect(shown.rejectReason, isNull);
    await youssef.pendingWrites;
    expect(db.writes.single, {
      'outings/-N4/status': 'pendingVenue',
      'outings/-N4/rejectReason': null,
    });
    await settle();
    expect(sara.byId('-N4').rejectReason, isNull);
    expect(youssef.todos, isEmpty);
  });

  test('cancel hides the outing on every phone', () async {
    final db = seeded('-N4', pendingJson());
    final sara = await phone(db, 'sara');
    final youssef = await phone(db, 'youssef');
    expect(sara.upcoming.map((o) => o.id), ['-N4']);

    sara.cancel('-N4');
    await sara.pendingWrites;
    expect(db.writes, isEmpty, reason: 'only the organizer cancels');

    youssef.cancel('-N4');
    expect(youssef.upcoming, isEmpty, reason: 'hidden at once');
    await youssef.pendingWrites;
    expect(db.writes.single, {'outings/-N4/status': 'cancelled'});
    await settle();
    expect(sara.byId('-N4').status, OutingStatus.cancelled);
    expect(sara.upcoming, isEmpty);
    expect(sara.todos, isEmpty);

    youssef.cancel('-N4');
    await youssef.pendingWrites;
    expect(db.writes, hasLength(1), reason: 'already cancelled');
  });

  group('deposits (phase 4: the backend marks them)', () {
    // Sara has paid; Omar declined.
    Map<String, Object?> depositsJson() => {
      ...pendingJson(),
      'status': 'deposits',
      'declined': {'omar': true},
      'depositsPaid': {'sara': true},
    };

    test('the app never writes a deposit itself', () async {
      final db = seeded('-N5', depositsJson());
      final youssef = await phone(db, 'youssef');

      youssef.payMyDeposit('-N5');
      await youssef.pendingWrites;
      expect(db.writes, isEmpty, reason: 'the rules only let the backend');
      expect(youssef.byId('-N5').hasPaidDeposit('youssef'), isFalse);
    });

    test(
      "Omar hasn't answered: the step waits; the organizer moves on",
      () async {
        final db = seeded('-N5', {
          ...depositsJson()..remove('declined'),
          'depositsPaid': {'sara': true, 'youssef': true},
        })..managers.add('cafe-nile');
        final sara = await phone(db, 'sara');
        final youssef = await phone(db, 'youssef');
        expect(youssef.byId('-N5').unansweredCount, 1);
        expect(
          youssef.todos.map((t) => t.kind),
          contains(TodoKind.booking),
          reason: 'the organizer can confirm without Omar',
        );

        // Only the organizer can.
        sara.confirmBooking('-N5');
        await sara.pendingWrites;
        expect(db.writes, isEmpty);

        youssef.confirmBooking('-N5');
        await youssef.pendingWrites;
        expect(db.writes.single, {'outings/-N5/status': 'pendingVenue'});
        expect(youssef.byId('-N5').status, OutingStatus.pendingVenue);
      },
    );

    test('Omar declining no longer moves the outing on', () async {
      final db = seeded('-N5', {
        ...depositsJson()..remove('declined'),
        'depositsPaid': {'sara': true, 'youssef': true},
      });
      final omar = await phone(db, 'omar');
      final youssef = await phone(db, 'youssef');

      omar.decline('-N5');
      await omar.pendingWrites;
      await settle();
      expect(
        db.writes.single,
        OutingWrites.decline('-N5', 'omar'),
        reason: 'no status write',
      );
      expect(youssef.byId('-N5').status, OutingStatus.deposits);
      expect(
        youssef.todos.map((t) => t.kind),
        contains(TodoKind.booking),
        reason: 'the organizer confirms the booking instead',
      );

      youssef.confirmBooking('-N5');
      await youssef.pendingWrites;
      expect(db.writes.last, {'outings/-N5/status': 'confirmed'});
    });

    test('a slow re-read that advances applies only the status', () async {
      final db = seeded('-N5', {
        ...depositsJson(),
        'depositsPaid': {'sara': true, 'youssef': true},
      })..managers.add('cafe-nile');
      final api = _HeldReads(db)..hold = Completer<void>();
      final youssef = await phone(db, 'youssef', api: api);

      youssef.confirmBooking('-N5');
      await settle();
      // Someone changes the outing while the re-read is on its way.
      db.apply({'outings/-N5/name': 'Lunch at noon'});
      await settle();

      api.hold!.complete();
      await youssef.pendingWrites;
      final shown = youssef.byId('-N5');
      expect(shown.status, OutingStatus.pendingVenue);
      expect(shown.name, 'Lunch at noon', reason: 'not the old read');
    });

    test('a failed "Confirm booking" can be tried again', () async {
      final db = seeded('-N5', {
        ...depositsJson(),
        'depositsPaid': {'sara': true, 'youssef': true},
      })..managers.add('cafe-nile');
      final api = _NoManagerAnswer(db);
      final youssef = await phone(db, 'youssef', api: api);

      youssef.confirmBooking('-N5');
      await youssef.pendingWrites;
      expect(db.writes, isEmpty);
      expect(youssef.lastError, isNotNull);
      expect(youssef.byId('-N5').status, OutingStatus.deposits);

      api.failing = false;
      youssef.confirmBooking('-N5');
      await youssef.pendingWrites;
      expect(db.writes.single, {'outings/-N5/status': 'pendingVenue'});
    });
  });
}

/// The first write goes out through a [DbApi] whose answer never comes
/// (a lost response on a flaky network), with a short timeout.
class _HungFirstWrite extends FakeOutingsApi {
  _HungFirstWrite(super.shared);

  final _hung = DbApi(
    baseUrl: 'https://rooga-test.firebaseio.com',
    client: MockClient((_) => Completer<http.Response>().future),
    timeout: const Duration(milliseconds: 10),
  );
  var _first = true;

  @override
  Future<void> update(Map<String, Object?> paths) {
    if (!_first) return super.update(paths);
    _first = false;
    return _hung.update(paths);
  }
}

/// Reads are answered at once (the database as it is then) but reach the
/// phone only when [hold] completes, like a slow `GET` next to a fast
/// live stream.
class _HeldReads extends FakeOutingsApi {
  _HeldReads(super.shared);

  Completer<void>? hold;

  @override
  Future<Outing?> fetch(String id, {required String currentUserId}) async {
    final answer = _outing(id, shared.at('outings/$id'), currentUserId);
    await hold?.future;
    return answer;
  }
}

/// `hasManager` fails (offline) while [failing], so moving on fails after
/// the user's own write landed.
class _NoManagerAnswer extends FakeOutingsApi {
  _NoManagerAnswer(super.shared);

  var failing = true;

  @override
  Future<bool> hasManager(String venueId) async {
    if (failing) throw http.ClientException('offline');
    return super.hasManager(venueId);
  }
}

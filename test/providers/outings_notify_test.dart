import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/services/backend_api.dart';
import 'package:rooga/services/fake_data.dart';

import 'outings_live_test.dart';

/// Phase 5: after its own write lands, the app asks the backend to tell
/// the others (POST /api/notify). These tests record those calls.
void main() {
  /// Every body POSTed to the backend, in order.
  late List<Map<String, Object?>> sent;
  late BackendApi backend;

  setUp(() {
    sent = [];
    backend = BackendApi(
      baseUrl: 'https://rooga-test.vercel.app/',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/notify');
        sent.add(jsonDecode(request.body) as Map<String, Object?>);
        return http.Response('{"ok":true,"recipients":1,"pushed":0}', 200);
      }),
    )..token = 'id-token';
  });

  OutingsProvider live(SharedDb db, String uid, {Session? as}) {
    final outings = OutingsProvider(null, FakeOutingsApi(db), null, backend)
      ..useSession(as ?? session(uid));
    addTearDown(outings.dispose);
    return outings;
  }

  test('inviting a friend tells only the new friend', () async {
    final db = seeded('-N1', voteJson());
    final youssef = live(db, 'youssef');
    await settle();

    youssef.invite('-N1', [FakeData.mariam]);
    await youssef.pendingWrites;
    await settle();

    expect(sent, [
      {
        'event': 'invited',
        'outingId': '-N1',
        'to': ['mariam'],
      },
    ]);
  });

  test('the last order that asks the venue sends bookingRequested', () async {
    final venue = FakeData.cafeNile.copyWith(deposit: Money.zero);
    final db = seeded('-N2', {
      ...orderJson(venue: venue),
      'declined': {'omar': true},
      'ordersConfirmed': {'sara': true},
    });
    final youssef = live(db, 'youssef');
    await settle();

    youssef.confirmMyOrder('-N2', own: {'mezze': 1}, shared: {});
    await youssef.pendingWrites;
    await settle();

    expect(db.writes.last, {'outings/-N2/status': 'pendingVenue'});
    expect(sent, [
      {'event': 'bookingRequested', 'outingId': '-N2'},
    ]);
  });

  test('the venue accepting sends bookingAccepted', () async {
    final db = seeded('-N4', pendingJson());
    final venue = live(
      db,
      'uid-manager',
      as: session(
        'uid-manager',
        role: UserRole.venueManager,
        venue: 'cafe-nile',
      ),
    );
    await settle();

    expect(await venue.acceptBooking('-N4'), isTrue);
    await settle();

    expect(sent, [
      {'event': 'bookingAccepted', 'outingId': '-N4'},
    ]);
  });

  // #24: the venue manager hears when a booking at their venue falls through.
  test('cancelling once the venue had the request sends cancelled', () async {
    final db = seeded('-N5', pendingJson());
    final youssef = live(db, 'youssef');
    await settle();

    youssef.cancel('-N5');
    await youssef.pendingWrites;
    await settle();

    expect(sent, [
      {'event': 'cancelled', 'outingId': '-N5'},
    ]);
  });

  test('cancelling while still voting tells nobody', () async {
    final db = seeded('-N1', voteJson());
    final youssef = live(db, 'youssef');
    await settle();

    youssef.cancel('-N1');
    await youssef.pendingWrites;
    await settle();

    expect(sent, isEmpty);
  });

  test('saying no after the booking request sends memberDeclined', () async {
    final db = seeded('-N6', pendingJson());
    final omar = live(db, 'omar');
    await settle();

    omar.decline('-N6');
    await omar.pendingWrites;
    await settle();

    expect(sent, [
      {'event': 'memberDeclined', 'outingId': '-N6'},
    ]);
  });

  test('a failed write sends nothing', () async {
    final db = seeded('-N1', voteJson());
    final youssef = live(db, 'youssef');
    await settle();

    db.offline = true;
    youssef.invite('-N1', [FakeData.mariam]);
    await youssef.pendingWrites;
    await settle();

    expect(youssef.lastError, isNotNull);
    expect(sent, isEmpty);
  });

  test('a backend that is not set up (503) bothers nobody', () async {
    backend = BackendApi(
      baseUrl: 'https://rooga-test.vercel.app',
      client: MockClient(
        (_) async => http.Response(
          '{"error":"NOT_SET_UP","message":"Push is not set up yet."}',
          503,
        ),
      ),
    );
    final db = seeded('-N1', voteJson());
    final youssef = live(db, 'youssef');
    await settle();

    youssef.invite('-N1', [FakeData.mariam]);
    await youssef.pendingWrites;
    await settle();

    expect(youssef.lastError, isNull);
    expect(youssef.byId('-N1').members.map((m) => m.id), contains('mariam'));
  });

  test('the demo never calls the backend', () async {
    final demo = OutingsProvider(null, null, null, backend);
    addTearDown(demo.dispose);
    final mine = demo.outings.firstWhere((o) => o.isOrganizer);

    demo.invite(mine.id, [FakeData.mariam]);
    demo.cancel(mine.id);
    await settle();

    expect(sent, isEmpty);
  });
}

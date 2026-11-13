import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/db_stream.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/outing_writes.dart';
import 'package:rooga/services/outings_api.dart';

const base = 'https://rooga-test.firebaseio.com';

/// The text of an SSE event.
String sse(String event, Object? data, [String path = '/']) =>
    'event: $event\ndata: ${jsonEncode({'path': path, 'data': data})}\n\n';

/// A fake database. Live connections (`Accept: text/event-stream`) get
/// [events] and stay open until cancelled; a plain request gets
/// [getValue]. Every request is kept in [requests].
class FakeDb {
  FakeDb({this.events = '', this.getValue});

  String events;
  Object? getValue;
  final requests = <http.BaseRequest>[];
  final bodies = <String>[];
  final aborted = Completer<void>();

  late final db = DbApi(
    baseUrl: base,
    token: 'abc',
    client: MockClient.streaming((request, bodyStream) async {
      requests.add(request);
      bodies.add(await bodyStream.bytesToString());
      if (request.headers['Accept'] == 'text/event-stream') {
        final body = StreamController<List<int>>();
        if (events.isNotEmpty) body.add(utf8.encode(events));
        (request as http.Abortable).abortTrigger!.then((_) {
          if (!aborted.isCompleted) aborted.complete();
          body.close();
        });
        return http.StreamedResponse(body.stream, 200);
      }
      return http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(getValue))),
        200,
      );
    }),
  );

  late final api = OutingsApi(db, backoff: (_) => Duration.zero);
}

/// The JSON of a live outing at Café Nile, organised by Youssef, with Sara
/// joined and Omar still invited.
Map<String, dynamic> outingJson() => {
  'name': 'Friday dinner',
  'date': '2026-12-04T20:00:00.000',
  'organizerId': 'youssef',
  'status': 'order',
  'venueId': 'cafe-nile',
  'venue': {...FakeData.cafeNile.toFullJson(), 'id': 'cafe-nile'},
  'members': {
    'youssef': {'name': 'Youssef', 'colorIndex': 0, 'position': 0},
    'sara': {'name': 'Sara', 'colorIndex': 1, 'position': 1},
    'omar': {'name': 'Omar', 'colorIndex': 2, 'position': 2},
  },
  'joined': {'youssef': true, 'sara': true},
};

void main() {
  test(
    'create is one root PATCH with the outing and every index entry',
    () async {
      final fake = FakeDb();
      final outing = Outing.fromJson(
        '-Nx1',
        outingJson(),
        currentUserId: 'youssef',
      );
      await fake.api.update(OutingWrites.create(outing));

      expect(fake.requests, hasLength(1));
      final request = fake.requests.single;
      expect(request.method, 'PATCH');
      expect(request.url.path, '/.json');
      expect(request.url.queryParameters, {'auth': 'abc'});
      final body = jsonDecode(fake.bodies.single) as Map<String, dynamic>;
      expect(body.keys, {
        'outings/-Nx1',
        'userOutings/youssef/-Nx1',
        'userOutings/sara/-Nx1',
        'userOutings/omar/-Nx1',
      });
      expect((body['outings/-Nx1'] as Map)['status'], 'order');
      expect(body['userOutings/omar/-Nx1'], true);
    },
  );

  test('fetch reads one outing as the given user, null when missing', () async {
    final fake = FakeDb(getValue: outingJson());
    final outing = await fake.api.fetch('-Nx1', currentUserId: 'sara');
    expect(fake.requests.single.url.path, '/outings/-Nx1.json');
    expect(outing?.name, 'Friday dinner');
    expect(outing?.currentUserId, 'sara');
    expect(outing?.hasJoined, isTrue);
    expect(outing?.goingIds, ['youssef', 'sara']);

    fake.getValue = null;
    expect(await fake.api.fetch('-Nx2', currentUserId: 'sara'), isNull);
  });

  test('hasManager reads venueManagers/{venueId}', () async {
    final fake = FakeDb(getValue: 'uidManager');
    expect(await fake.api.hasManager('cafe-nile'), isTrue);
    expect(fake.requests.single.url.path, '/venueManagers/cafe-nile.json');
    fake.getValue = null;
    expect(await fake.api.hasManager('puzzle-box'), isFalse);
  });

  test('watchIndex streams the ids in userOutings/{uid}', () async {
    final fake = FakeDb(
      events:
          sse('put', {'-Nx1': true, '-Nx2': true}) + sse('put', null, '/-Nx1'),
    );
    final values = <Set<String>>[];
    final sub = fake.api.watchIndex('sara').listen(values.add);
    await pumpEventQueue();

    final request = fake.requests.single;
    expect(request.url.path, '/userOutings/sara.json');
    expect(request.headers['Accept'], 'text/event-stream');
    expect(values, [
      {'-Nx1', '-Nx2'},
      {'-Nx2'},
    ]);
    await sub.cancel();
    await fake.aborted.future; // cancelling closes the connection
  });

  test('watchOuting parses every change; null once it is gone', () async {
    final fake = FakeDb(
      events:
          sse('put', outingJson()) +
          sse('put', 'cafe-nile', '/votes/sara') +
          sse('patch', {'joined/omar': true}) +
          sse('put', null),
    );
    final values = <Outing?>[];
    final sub = fake.api
        .watchOuting('-Nx1', currentUserId: 'omar')
        .listen(values.add);
    await pumpEventQueue();

    expect(fake.requests.single.url.path, '/outings/-Nx1.json');
    expect(values, hasLength(4));
    expect(values[0]?.hasJoined, isFalse);
    expect(values[1]?.votes, {'sara': 'cafe-nile'});
    expect(values[2]?.hasJoined, isTrue);
    expect(values[2]?.goingIds, ['youssef', 'sara', 'omar']);
    expect(values[3], isNull);
    await sub.cancel();
  });

  test('watchOuting ends with DbReadDenied when the rules deny it', () async {
    final fake = FakeDb(
      events: '${sse('put', outingJson())}event: cancel\ndata: null\n\n',
    );
    final errors = <Object>[];
    var done = false;
    fake.api
        .watchOuting('-Nx1', currentUserId: 'sara')
        .listen((_) {}, onError: errors.add, onDone: () => done = true);
    await pumpEventQueue();
    expect(errors.single, isA<DbReadDenied>());
    expect(done, isTrue);
  });

  test('watchBookings queries by venueId for the manager', () async {
    final second = outingJson()
      ..['name'] = 'Lunch'
      ..['date'] = '2026-12-01T13:00:00.000';
    final undated = outingJson()
      ..['name'] = 'Someday'
      ..remove('date');
    final fake = FakeDb(
      events: sse('put', {
        '-Nx1': outingJson(),
        '-Nx2': second,
        '-Nx3': undated,
      }),
    );
    final values = <List<Outing>>[];
    final sub = fake.api
        .watchBookings('cafe-nile', managerUid: 'uidManager')
        .listen(values.add);
    await pumpEventQueue();

    final url = fake.requests.single.url;
    expect(url.path, '/outings.json');
    expect(url.queryParameters, {
      'orderBy': '"venueId"',
      'equalTo': '"cafe-nile"',
      'auth': 'abc',
    });
    expect(
      url.query,
      contains('orderBy=%22venueId%22&equalTo=%22cafe-nile%22'),
    );

    final list = values.single;
    expect(
      [for (final o in list) o.name],
      ['Lunch', 'Friday dinner', 'Someday'],
    );
    for (final o in list) {
      expect(o.currentUserId, 'uidManager');
      expect(o.hasJoined, isFalse, reason: 'a manager is never a member');
    }
    await sub.cancel();
  });

  test('auth_revoked asks the database to refresh the token', () async {
    final fake = FakeDb(events: 'event: auth_revoked\ndata: null\n\n');
    var refreshes = 0;
    fake.db.onUnauthorized = () async {
      refreshes++;
      fake.events = sse('put', {'-Nx1': true});
    };
    final values = <Set<String>>[];
    final sub = fake.api.watchIndex('sara').listen(values.add);
    await pumpEventQueue();
    expect(refreshes, 1);
    expect(values, [
      {'-Nx1'},
    ]);
    await sub.cancel();
  });
}

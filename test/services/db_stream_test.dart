import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/db_stream.dart';

const base = 'https://rooga-test.firebaseio.com';

/// A [DbApi] whose stream answers with [chunks] (each one sent as its own
/// piece of bytes, so lines and characters can be cut anywhere).
DbApi streamingDb(
  List<String> chunks, {
  int statusCode = 200,
  List<http.BaseRequest>? seen,
}) {
  return DbApi(
    baseUrl: base,
    token: 'abc',
    client: MockClient.streaming((request, _) async {
      seen?.add(request);
      return http.StreamedResponse(
        Stream.fromIterable([for (final c in chunks) utf8.encode(c)]),
        statusCode,
      );
    }),
  );
}

/// Applies every event of [events] to an empty tree.
Future<Object?> treeOf(Stream<DbEvent> events) =>
    events.fold<Object?>(null, applyEvent);

void main() {
  group('DbApi.events', () {
    test('asks for an event stream on the merged URL', () async {
      final seen = <http.BaseRequest>[];
      final db = streamingDb([], seen: seen);
      await db
          .events('outings', query: {'orderBy': 'venueId', 'equalTo': 'x'})
          .toList();
      final request = seen.single;
      expect(request.method, 'GET');
      expect(request.headers['Accept'], 'text/event-stream');
      expect(request.url.path, '/outings.json');
      expect(request.url.queryParameters, {
        'orderBy': '"venueId"',
        'equalTo': '"x"',
        'auth': 'abc',
      });
    });

    test('joins lines split across chunks (and a split character)', () async {
      // "Café" has a two-byte é; cut it in half between chunks.
      final text =
          'event: put\n'
          'data: {"path":"/","data":{"name":"Café Nile","n":1}}\n'
          '\n'
          'event: keep-alive\ndata: null\n\n';
      final bytes = utf8.encode(text);
      final cut =
          utf8
              .encode('event: put\ndata: {"path":"/","data":{"name":"Caf')
              .length +
          1;
      final db = DbApi(
        baseUrl: base,
        client: MockClient.streaming((request, _) async {
          return http.StreamedResponse(
            Stream.fromIterable([
              bytes.sublist(0, 5),
              bytes.sublist(5, cut),
              bytes.sublist(cut),
            ]),
            200,
          );
        }),
      );
      final events = await db.events('venues').toList();
      expect(events, hasLength(2));
      expect(events[0].type, DbEventType.put);
      expect(events[0].path, '/');
      expect(events[0].data, {'name': 'Café Nile', 'n': 1});
      expect(events[1].type, DbEventType.keepAlive);
    });

    test('handles CRLF line endings', () async {
      final db = streamingDb([
        'event: put\r\ndata: {"path":"/a","data":1}\r\n\r\n',
      ]);
      expect(await treeOf(db.events('x')), {'a': 1});
    });

    test('put /, put deep, patch with slash keys and null deletes', () async {
      final db = streamingDb([
        'event: put\n',
        'data: {"path":"/","data":{"o1":{"title":"Dinner",',
        '"votes":{"u1":"cafe-nile"}},"o2":{"title":"Padel"}}}\n\n',
        'event: put\ndata: {"path":"/o1/votes/u2","data":"strike-alley"}\n\n',
        'event: patch\ndata: {"path":"/o1","data":{"members/u1/paid":true,',
        '"title":"Friday dinner","votes/u1":null}}\n\n',
        'event: put\ndata: {"path":"/o2","data":null}\n\n',
      ]);
      expect(await treeOf(db.events('outings')), {
        'o1': {
          'title': 'Friday dinner',
          'votes': {'u2': 'strike-alley'},
          'members': {
            'u1': {'paid': true},
          },
        },
      });
    });

    test('keep-alive changes nothing', () async {
      final db = streamingDb([
        'event: put\ndata: {"path":"/","data":{"a":1}}\n\n',
        'event: keep-alive\ndata: null\n\n',
        ': a comment line\n\n',
      ]);
      final events = await db.events('x').toList();
      expect(events.map((e) => e.type), [
        DbEventType.put,
        DbEventType.keepAlive,
      ]);
      expect(events.fold<Object?>(null, applyEvent), {'a': 1});
    });

    test('auth_revoked ends the stream with AuthRevoked', () async {
      final db = streamingDb([
        'event: put\ndata: {"path":"/","data":1}\n\n',
        'event: auth_revoked\ndata: "credential is no longer valid"\n\n',
        'event: put\ndata: {"path":"/","data":2}\n\n',
      ]);
      final got = <DbEvent>[];
      await expectLater(
        db.events('x').forEach(got.add),
        throwsA(
          isA<AuthRevoked>().having(
            (e) => e.message,
            'message',
            'credential is no longer valid',
          ),
        ),
      );
      expect(got.map((e) => e.data), [1]);
    });

    test('cancel ends the stream with DbReadDenied', () async {
      final db = streamingDb(['event: cancel\ndata: null\n\n']);
      await expectLater(
        db.events('outings/o1').toList(),
        throwsA(isA<DbReadDenied>()),
      );
    });

    test('a non-200 response is a DbException', () async {
      final db = streamingDb([
        '{"error": "Permission denied"}',
      ], statusCode: 403);
      await expectLater(
        db.events('outings/o1').toList(),
        throwsA(
          isA<DbException>()
              .having((e) => e.statusCode, 'statusCode', 403)
              .having((e) => e.message, 'message', 'Permission denied'),
        ),
      );
    });

    test('a 401 refreshes the token and connects once more', () async {
      final tokens = <String?>[];
      final db = DbApi(
        baseUrl: base,
        token: 'old',
        client: MockClient.streaming((request, _) async {
          final token = request.url.queryParameters['auth'];
          tokens.add(token);
          final ok = token == 'new';
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                ok
                    ? 'event: put\ndata: {"path":"/","data":7}\n\n'
                    : '{"error":"Auth token is expired"}',
              ),
            ),
            ok ? 200 : 401,
          );
        }),
      );
      db.onUnauthorized = () async => db.token = 'new';
      expect(await treeOf(db.events('x')), 7);
      expect(tokens, ['old', 'new']);
    });

    test('cancelling the subscription aborts the request', () async {
      final body = StreamController<List<int>>();
      final db = DbApi(
        baseUrl: base,
        client: MockClient.streaming((request, _) async {
          (request as http.Abortable).abortTrigger!.then((_) => body.close());
          return http.StreamedResponse(body.stream, 200);
        }),
      );
      final first = Completer<DbEvent>();
      final sub = db.events('x').listen(first.complete);
      body.add(utf8.encode('event: put\ndata: {"path":"/","data":1}\n\n'));
      expect((await first.future).data, 1);
      await sub.cancel();
      await pumpEventQueue();
      expect(body.isClosed, isTrue);
    });

    test('a cancel while waiting for the next line aborts too', () async {
      final body = StreamController<List<int>>();
      final db = DbApi(
        baseUrl: base,
        client: MockClient.streaming((request, _) async {
          (request as http.Abortable).abortTrigger!.then((_) => body.close());
          return http.StreamedResponse(body.stream, 200);
        }),
      );
      final first = Completer<DbEvent>();
      final sub = db.events('x').listen(first.complete);
      body.add(utf8.encode('event: put\ndata: {"path":"/","data":1}\n\n'));
      await first.future;
      // Let the parser go back to waiting for the next line.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();
      await pumpEventQueue();
      expect(body.isClosed, isTrue);
    });

    test('a cancel while connecting aborts the request', () async {
      final answer = Completer<http.StreamedResponse>();
      var aborted = false;
      final db = DbApi(
        baseUrl: base,
        client: MockClient.streaming((request, _) {
          (request as http.Abortable).abortTrigger!.then((_) => aborted = true);
          return answer.future;
        }),
      );
      final events = <DbEvent>[];
      final sub = db.events('x').listen(events.add);
      await pumpEventQueue();
      await sub.cancel();
      await pumpEventQueue();
      expect(aborted, isTrue);
      answer.complete(
        http.StreamedResponse(
          Stream.value(
            utf8.encode('event: put\ndata: {"path":"/","data":1}\n\n'),
          ),
          200,
        ),
      );
      await pumpEventQueue();
      expect(events, isEmpty);
    });
  });

  group('applyEvent', () {
    const tree = {
      'a': {'b': 1, 'c': 2},
      'd': 3,
    };

    test('does not change the tree it is given', () {
      final copy = jsonDecode(jsonEncode(tree));
      applyEvent(tree, const DbEvent(DbEventType.put, path: '/a/b', data: 9));
      applyEvent(
        tree,
        const DbEvent(DbEventType.patch, path: '/', data: {'a/c': null}),
      );
      expect(tree, copy);
    });

    test('put / replaces everything, and put / null empties it', () {
      expect(applyEvent(tree, const DbEvent(DbEventType.put, data: {'x': 1})), {
        'x': 1,
      });
      expect(applyEvent(tree, const DbEvent(DbEventType.put)), isNull);
    });

    test('deleting the last child removes the parent too', () {
      final once = applyEvent(
        tree,
        const DbEvent(DbEventType.put, path: '/a/b', data: null),
      );
      final twice = applyEvent(
        once,
        const DbEvent(DbEventType.put, path: '/a/c', data: null),
      );
      expect(twice, {'d': 3});
    });

    test('put deep creates missing parents and replaces plain values', () {
      expect(
        applyEvent(
          tree,
          const DbEvent(DbEventType.put, path: '/d/e/f', data: true),
        ),
        {
          'a': {'b': 1, 'c': 2},
          'd': {
            'e': {'f': true},
          },
        },
      );
    });

    test('patch under a path sets each relative key', () {
      expect(
        applyEvent(
          tree,
          const DbEvent(
            DbEventType.patch,
            path: '/a',
            data: {'b': null, 'x/y': 'z'},
          ),
        ),
        {
          'a': {
            'c': 2,
            'x': {'y': 'z'},
          },
          'd': 3,
        },
      );
    });

    test('a list from the database is treated as a map of indexes', () {
      expect(
        applyEvent([
          'p',
          null,
          'q',
        ], const DbEvent(DbEventType.put, path: '/1', data: 'r')),
        {'0': 'p', '1': 'r', '2': 'q'},
      );
    });
  });

  group('parseEvents', () {
    test('joins several data lines and skips unknown events', () async {
      final events = await parseEvents(
        Stream.fromIterable([
          'event: something-new',
          'data: 1',
          '',
          'event: put',
          'data: {"path":"/",',
          'data: "data":5}',
          '',
          'event: put',
          'data: {"path":"/","data":6}',
          // No blank line: an unfinished event at the end is dropped.
        ]),
      ).toList();
      expect(events.single.data, 5);
    });
  });
}

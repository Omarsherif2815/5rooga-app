import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/db_stream.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/venues_api.dart';

const base = 'https://rooga-test.firebaseio.com';

void main() {
  test('builds URLs with .json and ?auth=<token>', () {
    final db = DbApi(baseUrl: base);
    expect(db.url('venues').toString(), '$base/venues.json');
    db.token = 'abc';
    expect(
      db.url('menus/cafe-nile').toString(),
      '$base/menus/cafe-nile.json?auth=abc',
    );
    db.token = null;
    expect(db.url('venues').toString(), '$base/venues.json');
  });

  test('merges the query with auth and JSON-quotes orderBy and equalTo', () {
    final db = DbApi(baseUrl: base, token: 'abc');
    final uri = db.url(
      'outings',
      query: {'orderBy': 'venueId', 'equalTo': 'cafe-nile', 'limitToLast': '5'},
    );
    expect(uri.path, '/outings.json');
    expect(uri.queryParameters, {
      'orderBy': '"venueId"',
      'equalTo': '"cafe-nile"',
      'limitToLast': '5',
      'auth': 'abc',
    });
    expect(uri.query, contains('orderBy=%22venueId%22'));
    expect(uri.query, contains('equalTo=%22cafe-nile%22'));
  });

  test('a request whose answer never comes fails after the timeout', () async {
    final db = DbApi(
      baseUrl: base,
      // The answer is lost: the future never completes.
      client: MockClient((_) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 10),
    );
    expect(db.timeout, const Duration(milliseconds: 10));
    await expectLater(
      db.update({'outings/-N1/votes/u1': 'cafe-nile'}),
      throwsA(isA<TimeoutException>()),
    );
    await expectLater(db.get('venues'), throwsA(isA<TimeoutException>()));
    expect(DbApi(baseUrl: base).timeout, const Duration(seconds: 20));
  });

  test('get sends the query', () async {
    late Uri seen;
    final db = DbApi(
      baseUrl: base,
      client: MockClient((request) async {
        seen = request.url;
        return http.Response('{}', 200);
      }),
    );
    await db.get('outings', query: {'orderBy': 'venueId', 'equalTo': 'x'});
    expect(seen.queryParameters, {'orderBy': '"venueId"', 'equalTo': '"x"'});
  });

  test('update sends one multi-path PATCH to the root', () async {
    final seen = <http.Request>[];
    final db = DbApi(
      baseUrl: base,
      token: 'abc',
      client: MockClient((request) async {
        seen.add(request);
        return http.Response('{}', 200);
      }),
    );
    final paths = {'users/u1/name': 'Sara', 'usernames/sara': 'u1'};
    await db.update(paths);
    expect(seen, hasLength(1));
    expect(seen.single.method, 'PATCH');
    expect(seen.single.url.toString(), '$base/.json?auth=abc');
    expect(jsonDecode(seen.single.body), paths);
  });

  test('a 401 refreshes the token and retries once', () async {
    final tokens = <String?>[];
    final db = DbApi(
      baseUrl: base,
      token: 'old',
      client: MockClient((request) async {
        tokens.add(request.url.queryParameters['auth']);
        return request.url.queryParameters['auth'] == 'new'
            ? http.Response('{"a":1}', 200)
            : http.Response('{"error":"Auth token is expired"}', 401);
      }),
    );
    var refreshes = 0;
    db.onUnauthorized = () async {
      refreshes++;
      db.token = 'new';
    };
    expect(await db.get('x'), {'a': 1});
    expect(refreshes, 1);
    expect(tokens, ['old', 'new']);
  });

  test('a second 401 after the refresh is not retried again', () async {
    var requests = 0;
    var refreshes = 0;
    final db = DbApi(
      baseUrl: base,
      client: MockClient((_) async {
        requests++;
        return http.Response('{"error":"Permission denied"}', 401);
      }),
    )..onUnauthorized = () async => refreshes++;
    await expectLater(
      db.patch('x', {'a': 1}),
      throwsA(isA<DbException>().having((e) => e.statusCode, 'code', 401)),
    );
    expect(requests, 2);
    expect(refreshes, 1);
  });

  test('a failed refresh reports the original 401', () async {
    var requests = 0;
    final db = DbApi(
      baseUrl: base,
      client: MockClient((_) async {
        requests++;
        return http.Response('{"error":"Auth token is expired"}', 401);
      }),
    )..onUnauthorized = () async => throw Exception('offline');
    await expectLater(
      db.get('x'),
      throwsA(isA<DbException>().having((e) => e.statusCode, 'code', 401)),
    );
    expect(requests, 1);
  });

  test('a read still refused after a good refresh is DbReadDenied', () async {
    var refreshes = 0;
    final db = DbApi(
      baseUrl: base,
      client: MockClient(
        (_) async => http.Response('{"error":"Permission denied"}', 401),
      ),
    )..onUnauthorized = () async => refreshes++;
    await expectLater(
      db.get('outings/-N1'),
      throwsA(
        isA<DbReadDenied>().having(
          (e) => e.message,
          'message',
          'Permission '
              'denied',
        ),
      ),
    );
    expect(refreshes, 1, reason: 'one refresh, then final');
  });

  test(
    'a stream refused after a good refresh ends with DbReadDenied',
    () async {
      var connects = 0;
      var refreshes = 0;
      final db = DbApi(
        baseUrl: base,
        client: MockClient.streaming((request, _) async {
          connects++;
          return http.StreamedResponse(
            Stream.value(utf8.encode('{"error":"Permission denied"}')),
            401,
          );
        }),
      )..onUnauthorized = () async => refreshes++;
      await expectLater(
        db.events('outings', query: {'orderBy': 'venueId', 'equalTo': 'x'}),
        emitsError(isA<DbReadDenied>()),
      );
      expect(connects, 2);
      expect(refreshes, 1);
    },
  );

  test('a stream refused when the refresh fails stays a DbException', () async {
    final db = DbApi(
      baseUrl: base,
      client: MockClient.streaming(
        (request, _) async => http.StreamedResponse(
          Stream.value(utf8.encode('{"error":"Auth token is expired"}')),
          401,
        ),
      ),
    )..onUnauthorized = () async => throw Exception('offline');
    await expectLater(
      db.events('x'),
      emitsError(
        isA<DbException>().having((e) => e.statusCode, 'statusCode', 401),
      ),
    );
  });

  test('get, put, patch, post and delete send the right requests', () async {
    final seen = <String>[];
    final db = DbApi(
      baseUrl: base,
      client: MockClient((request) async {
        seen.add('${request.method} ${request.url.path} ${request.body}');
        return switch (request.method) {
          'GET' => http.Response('{"a":1}', 200),
          'POST' => http.Response('{"name":"-Nabc"}', 200),
          _ => http.Response('null', 200),
        };
      }),
    );
    expect(await db.get('x'), {'a': 1});
    await db.put('x', {'b': 2});
    await db.patch('x', {'c': 3});
    expect(await db.post('x', {'d': 4}), '-Nabc');
    await db.delete('x');
    expect(seen, [
      'GET /x.json ',
      'PUT /x.json {"b":2}',
      'PATCH /x.json {"c":3}',
      'POST /x.json {"d":4}',
      'DELETE /x.json ',
    ]);
  });

  test('error responses become a DbException', () async {
    final db = DbApi(
      baseUrl: base,
      client: MockClient(
        (_) async => http.Response('{"error":"Permission denied"}', 401),
      ),
    );
    expect(
      () => db.get('venues'),
      throwsA(
        isA<DbException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.message, 'message', 'Permission denied'),
      ),
    );
  });

  test('VenuesProvider loads the seeded venues and menus', () async {
    final seed = {
      'venues': {'cafe-nile': FakeData.cafeNile.toJson()},
      'menus': {'cafe-nile': FakeData.cafeNile.menuToJson()},
    };
    final db = DbApi(
      baseUrl: base,
      client: MockClient((request) async {
        final key = request.url.path.replaceAll(RegExp(r'^/|\.json$'), '');
        return http.Response(jsonEncode(seed[key]), 200);
      }),
    );
    final venues = VenuesProvider(null, VenuesApi(db));
    await venues.load();
    expect(venues.loadError, isNull);
    expect(venues.venues, hasLength(1));
    expect(
      venues.byId('cafe-nile').menu,
      hasLength(FakeData.cafeNile.menu.length),
    );
  });

  test('VenuesProvider keeps its venues when loading fails', () async {
    var down = false;
    final db = DbApi(
      baseUrl: base,
      client: MockClient((request) async {
        if (down) return http.Response('{"error":"down"}', 503);
        return http.Response(
          request.url.path == '/venues.json'
              ? jsonEncode({'cafe-nile': FakeData.cafeNile.toJson()})
              : 'null',
          200,
        );
      }),
    );
    final venues = VenuesProvider(null, VenuesApi(db));
    // Live: never the fake venues, even before the first load.
    expect(venues.venues, isEmpty);
    expect(venues.loaded, isFalse);
    await venues.load();
    expect(venues.venues.map((v) => v.id), ['cafe-nile']);
    expect(venues.loaded, isTrue);

    down = true;
    await venues.load();
    expect(venues.loadError, contains('down'));
    expect(venues.venues.map((v) => v.id), ['cafe-nile']);
  });

  test(
    'VenuesProvider: a live load that fails first shows no venues',
    () async {
      final db = DbApi(
        baseUrl: base,
        client: MockClient((_) async => http.Response('{"error":"down"}', 503)),
      );
      final venues = VenuesProvider(null, VenuesApi(db));
      await venues.load();
      expect(venues.loadError, contains('down'));
      expect(venues.venues, isEmpty);
      expect(venues.loaded, isFalse);
    },
  );

  test('VenuesProvider: an empty database means no venues', () async {
    final db = DbApi(
      baseUrl: base,
      client: MockClient((_) async => http.Response('null', 200)),
    );
    final venues = VenuesProvider(null, VenuesApi(db));
    await venues.load();
    expect(venues.loadError, isNull);
    expect(venues.venues, isEmpty);
    expect(venues.loaded, isTrue);
  });

  group('closing a stream (change #15)', () {
    test('after it connected logs no error', () async {
      final uncaught = <Object>[];
      await runZonedGuarded(() async {
        final db = DbApi(
          baseUrl: base,
          token: 'secret-token',
          client: _AbortingClient(),
        );
        final first = Completer<void>();
        final sub = db.events('outings/-N1').listen((_) {
          if (!first.isCompleted) first.complete();
        });
        await first.future;
        await sub.cancel();
        // Let the abort reach the response stream.
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }, (error, _) => uncaught.add(error));
      expect(uncaught, isEmpty);
    });

    test('while it is still connecting logs no error', () async {
      final uncaught = <Object>[];
      await runZonedGuarded(() async {
        final db = DbApi(
          baseUrl: base,
          token: 'secret-token',
          client: _AbortingClient(answer: false),
        );
        final sub = db.events('outings/-N1').listen((_) {});
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await sub.cancel();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }, (error, _) => uncaught.add(error));
      expect(uncaught, isEmpty);
    });

    test('a network error never shows the auth token', () async {
      final db = DbApi(
        baseUrl: base,
        token: 'secret-token',
        client: MockClient(
          (request) async =>
              throw http.ClientException('Connection failed', request.url),
        ),
      );
      await expectLater(
        db.get('venues'),
        throwsA(
          isA<http.ClientException>().having(
            (e) => '$e',
            'text',
            isNot(contains('secret-token')),
          ),
        ),
      );
    });
  });
}

/// Acts like the real client when a request is aborted: before the answer
/// the send fails, after it the body ends with a [http.RequestAbortedException].
class _AbortingClient extends http.BaseClient {
  _AbortingClient({this.answer = true});

  /// False: the answer never comes (the request is still connecting).
  final bool answer;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final abort = (request as http.Abortable).abortTrigger!;
    if (!answer) {
      await abort;
      throw http.RequestAbortedException(request.url);
    }
    final body = StreamController<List<int>>();
    body.add(utf8.encode('event: put\ndata: {"path":"/","data":1}\n\n'));
    unawaited(
      abort.whenComplete(() {
        body
          ..addError(http.RequestAbortedException(request.url))
          ..close();
      }),
    );
    return http.StreamedResponse(body.stream, 200);
  }
}

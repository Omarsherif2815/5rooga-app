import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/db_stream.dart';
import 'package:rooga/services/live_value.dart';

const base = 'https://rooga-test.firebaseio.com';

/// The text of a `put` event.
String put(Object? data, [String path = '/']) =>
    'event: put\ndata: ${jsonEncode({'path': path, 'data': data})}\n\n';

/// What one live connection answers.
typedef Answer = http.StreamedResponse Function(http.BaseRequest request);

/// A connection that sends [text] and stays open until the request is
/// aborted. [aborted] completes then.
Answer open(String text, {Completer<void>? aborted}) => (request) {
  final body = StreamController<List<int>>();
  if (text.isNotEmpty) body.add(utf8.encode(text));
  (request as http.Abortable).abortTrigger!.then((_) {
    aborted?.complete();
    body.close();
  });
  return http.StreamedResponse(body.stream, 200);
};

/// A connection that sends [text] and then ends.
Answer ended(String text) =>
    (_) => http.StreamedResponse(Stream.value(utf8.encode(text)), 200);

/// A connection the server refuses.
Answer refused([int statusCode = 500]) =>
    (_) => http.StreamedResponse(
      Stream.value(utf8.encode('{"error":"boom"}')),
      statusCode,
    );

/// A fake database: live connections get the next of [answers] (refused
/// once they run out), a plain `GET` gets [getValue].
class FakeDb {
  FakeDb(this.answers, {this.getValue});

  final List<Answer> answers;
  Object? getValue;

  /// The status a plain `GET` answers with (401: "Permission denied").
  int getStatus = 200;
  int connections = 0;
  int gets = 0;
  final requests = <http.BaseRequest>[];

  late final db = DbApi(
    baseUrl: base,
    token: 'abc',
    client: MockClient.streaming((request, _) async {
      requests.add(request);
      if (request.headers['Accept'] == 'text/event-stream') {
        final answer = connections < answers.length
            ? answers[connections]
            : refused();
        connections++;
        return answer(request);
      }
      gets++;
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            getStatus == 200
                ? jsonEncode(getValue)
                : '{"error":"Permission denied"}',
          ),
        ),
        getStatus,
      );
    }),
  );
}

/// Listens to a watch and keeps what it emits.
class Watcher {
  Watcher(Stream<Object?> stream) {
    sub = stream.listen(
      values.add,
      onError: errors.add,
      onDone: () => done = true,
    );
  }

  late final StreamSubscription<Object?> sub;
  final values = <Object?>[];
  final errors = <Object>[];
  bool done = false;
}

/// Waits (up to 2 s) until [condition] is true.
Future<void> until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

Duration zero(int failures) => Duration.zero;

Future<void> noRefresh({bool force = false}) async {}

void main() {
  test('defaultBackoff doubles from 1 s up to 30 s', () {
    expect(
      [for (var i = 1; i <= 7; i++) defaultBackoff(i).inSeconds],
      [1, 2, 4, 8, 16, 30, 30],
    );
  });

  test('emits the whole tree after each change, skipping repeats', () async {
    final fake = FakeDb([
      open(
        '${put({'a': 1})}'
        'event: patch\ndata: {"path":"/","data":{"b/c":2}}\n\n'
        'event: keep-alive\ndata: null\n\n'
        '${put(1, '/a')}',
      ),
    ]);
    final w = Watcher(
      watchPath(fake.db, 'outings/o1', refreshToken: noRefresh, backoff: zero),
    );
    await until(() => w.values.length == 2);
    await pumpEventQueue();
    expect(w.values, [
      {'a': 1},
      {
        'a': 1,
        'b': {'c': 2},
      },
    ]);
    expect(fake.requests.single.url.path, '/outings/o1.json');
    await w.sub.cancel();
  });

  test('auth_revoked refreshes the token (forced) and reconnects', () async {
    final forces = <bool>[];
    final fake = FakeDb([
      ended('${put(1)}event: auth_revoked\ndata: "token expired"\n\n'),
      open(put(2)),
    ]);
    final w = Watcher(
      watchPath(
        fake.db,
        'x',
        refreshToken: ({bool force = false}) async => forces.add(force),
        backoff: (_) => fail('a revoke reconnects at once'),
      ),
    );
    await until(() => w.values.length == 2);
    expect(w.values, [1, 2]);
    expect(forces, [true]);
    expect(fake.connections, 2);
    expect(w.errors, isEmpty);
    await w.sub.cancel();
  });

  test('a connection that ends reconnects with backoff from scratch', () async {
    final failures = <int>[];
    final fake = FakeDb([
      ended(put({'a': 1, 'b': 1})),
      open(put({'a': 1})),
    ]);
    final w = Watcher(
      watchPath(
        fake.db,
        'x',
        refreshToken: noRefresh,
        backoff: (n) {
          failures.add(n);
          return Duration.zero;
        },
      ),
    );
    await until(() => w.values.length == 2);
    // The new connection's full value replaces the old tree.
    expect(w.values, [
      {'a': 1, 'b': 1},
      {'a': 1},
    ]);
    expect(failures, [1]);
    await w.sub.cancel();
  });

  test('after 3 failed connects it polls with GET', () async {
    final fake = FakeDb([], getValue: {'a': 1});
    final w = Watcher(
      watchPath(
        fake.db,
        'x',
        refreshToken: noRefresh,
        backoff: zero,
        pollEvery: const Duration(milliseconds: 5),
        retryLiveEvery: const Duration(hours: 1),
      ),
    );
    await until(() => fake.gets >= 3);
    expect(fake.connections, 3);
    // Polling the same value emits it once, like the live stream would.
    expect(w.values, [
      {'a': 1},
    ]);
    final get = fake.requests.last;
    expect(get.method, 'GET');
    expect(get.headers['Accept'], isNot('text/event-stream'));
    expect(w.errors, isEmpty);

    fake.getValue = {'a': 2};
    await until(() => w.values.length == 2);
    expect(w.values.last, {'a': 2});
    await w.sub.cancel();
  });

  test('polling stops once the live connection works again', () async {
    final fake = FakeDb([
      refused(),
      refused(),
      refused(),
      open(put('live')),
    ], getValue: 'polled');
    final w = Watcher(
      watchPath(
        fake.db,
        'x',
        refreshToken: noRefresh,
        backoff: zero,
        pollEvery: const Duration(milliseconds: 5),
        retryLiveEvery: const Duration(milliseconds: 40),
      ),
    );
    await until(() => w.values.contains('live'));
    expect(w.values, ['polled', 'live']);
    final gets = fake.gets;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(fake.gets, gets);
    expect(fake.connections, 4);
    await w.sub.cancel();
  });

  test('useLiveStream off (live: false) only polls', () async {
    final fake = FakeDb([], getValue: 7);
    final w = Watcher(
      watchPath(fake.db, 'x', refreshToken: noRefresh, live: false),
    );
    await until(() => w.values.isNotEmpty);
    expect(w.values, [7]);
    expect(fake.connections, 0);
    await w.sub.cancel();
  });

  test('cancel emits DbReadDenied and stops for good', () async {
    final fake = FakeDb([
      ended('${put(1)}event: cancel\ndata: null\n\n'),
      open(put(2)),
    ]);
    final w = Watcher(
      watchPath(fake.db, 'x', refreshToken: noRefresh, backoff: zero),
    );
    await until(() => w.done);
    expect(w.values, [1]);
    expect(w.errors.single, isA<DbReadDenied>());
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(fake.connections, 1);
  });

  test('denied at connect (401 after a refresh) stops for good', () async {
    var refreshes = 0;
    final fake = FakeDb([refused(401), refused(401), open(put(2))]);
    fake.db.onUnauthorized = () async => refreshes++;
    final w = Watcher(
      watchPath(
        fake.db,
        'x',
        refreshToken: noRefresh,
        backoff: zero,
        pollEvery: const Duration(milliseconds: 5),
      ),
    );
    await until(() => w.done);
    expect(w.values, isEmpty);
    expect(w.errors.single, isA<DbReadDenied>());
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(fake.gets, 0, reason: 'no polling');
    expect(refreshes, 1, reason: 'no refresh loop');
  });

  test('denied while polling stops for good', () async {
    var refreshes = 0;
    final fake = FakeDb([])..getStatus = 401;
    fake.db.onUnauthorized = () async => refreshes++;
    final w = Watcher(
      watchPath(
        fake.db,
        'x',
        refreshToken: noRefresh,
        backoff: zero,
        pollEvery: const Duration(milliseconds: 5),
        retryLiveEvery: const Duration(hours: 1),
      ),
    );
    await until(() => w.done);
    expect(w.errors.single, isA<DbReadDenied>());
    final gets = fake.gets;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(fake.gets, gets, reason: 'polling stopped');
  });

  test(
    'a new connection always sends its whole value, even unchanged',
    () async {
      // So a screen that showed an unsaved change gets the database's copy
      // back once the connection returns.
      final fake = FakeDb([
        ended(put({'a': 1})),
        open(put({'a': 1})),
      ]);
      final w = Watcher(
        watchPath(fake.db, 'x', refreshToken: noRefresh, backoff: zero),
      );
      await until(() => w.values.length == 2);
      expect(w.values, [
        {'a': 1},
        {'a': 1},
      ]);
      await w.sub.cancel();
    },
  );

  test('cancelling the subscription closes the request', () async {
    final aborted = Completer<void>();
    final fake = FakeDb([open(put(1), aborted: aborted)]);
    final w = Watcher(
      watchPath(fake.db, 'x', refreshToken: noRefresh, backoff: zero),
    );
    await until(() => w.values.isNotEmpty);
    await w.sub.cancel();
    await until(() => aborted.isCompleted);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(fake.connections, 1);
  });

  test('a silent connection is dropped and reconnected', () async {
    final firstAborted = Completer<void>();
    final fake = FakeDb([open(put(1), aborted: firstAborted), open(put(2))]);
    final w = Watcher(
      watchPath(
        fake.db,
        'x',
        refreshToken: noRefresh,
        backoff: zero,
        idleTimeout: const Duration(milliseconds: 30),
      ),
    );
    await until(() => w.values.length == 2);
    expect(w.values, [1, 2]);
    expect(firstAborted.isCompleted, isTrue);
    await w.sub.cancel();
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'db_stream.dart';

/// A failed database request, e.g. 401 when the token is missing or
/// expired, or 404 for a wrong URL.
class DbException implements Exception {
  const DbException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'DbException($statusCode): $message';
}

/// The Firebase Realtime Database over REST (Lecture 7).
///
/// This is the only place that builds database URLs. Paths have no leading
/// slash, e.g. `venues` or `menus/cafe-nile`. When a [token] is set it is
/// added as `?auth=<token>`. Error responses become a [DbException], except
/// a read still refused with 401 after a successful token refresh, which is
/// a [DbReadDenied] (the rules deny it).
///
/// The app shares one [DbApi]: signing in, refreshing and signing out change
/// its [token]. On a 401 it calls [onUnauthorized] (which refreshes the
/// token) and tries the request once more.
class DbApi {
  DbApi({
    required this.baseUrl,
    this.token,
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client();

  /// How long one request (not a live stream) may wait for its answer.
  /// On a flaky mobile connection an answer can be lost for good; without
  /// a limit the request would never finish, and the provider's writes,
  /// which run one after the other, would all wait behind it. After the
  /// limit the request fails with a [TimeoutException].
  final Duration timeout;

  /// e.g. `https://rooga-12345-default-rtdb.firebaseio.com`, no trailing
  /// slash.
  final String baseUrl;

  /// The signed-in user's ID token. Null when signed out (or in test mode).
  String? token;

  /// Called once when a request gets a 401, before it is retried. The
  /// AuthProvider sets it to refresh the token.
  Future<void> Function()? onUnauthorized;

  final http.Client _client;

  /// The REST URL of [path], with the [query] and the `auth` token.
  ///
  /// `orderBy` and `equalTo` values are JSON-quoted, as Firebase expects:
  /// `{'orderBy': 'venueId', 'equalTo': 'cafe-nile'}` becomes
  /// `orderBy="venueId"&equalTo="cafe-nile"`. An empty [path] is the root.
  Uri url(String path, {Map<String, String> query = const {}}) {
    final uri = Uri.parse('$baseUrl/$path.json');
    final params = <String, String>{
      for (final entry in query.entries)
        entry.key: _quoted.contains(entry.key)
            ? jsonEncode(entry.value)
            : entry.value,
    };
    final auth = token;
    if (auth != null) params['auth'] = auth;
    return params.isEmpty ? uri : uri.replace(queryParameters: params);
  }

  static const _quoted = {'orderBy', 'equalTo'};

  /// Reads the value at [path]; null when nothing is there.
  Future<Object?> get(String path, {Map<String, String> query = const {}}) =>
      _request('GET', path, query: query);

  /// Replaces the value at [path].
  Future<void> put(String path, Object? value) =>
      _request('PUT', path, body: jsonEncode(value));

  /// Changes only the given children of [path].
  Future<void> patch(String path, Map<String, Object?> values) =>
      _request('PATCH', path, body: jsonEncode(values));

  /// Writes several places at once: one `PATCH` of the root, keyed by full
  /// paths, e.g. `{'users/u1/name': 'Sara', 'usernames/sara': 'u1'}`.
  /// Either every path is written or none (the rules check each one).
  Future<void> update(Map<String, Object?> paths) => patch('', paths);

  /// Adds [value] under [path] with a new generated key, and returns that
  /// key.
  Future<String> post(String path, Object? value) async {
    final body = await _request('POST', path, body: jsonEncode(value));
    return (body as Map)['name'] as String;
  }

  Future<void> delete(String path) => _request('DELETE', path);

  /// The live stream of [path] (Server-Sent Events).
  ///
  /// The first event is a `put` of `/` with the whole value; after that one
  /// event per change. Apply them with `applyEvent`. The stream ends with
  /// [AuthRevoked] when the token expires, [DbReadDenied] when the rules stop
  /// allowing the read (or deny it from the start), or [DbException] when
  /// the connection is refused for another reason.
  /// Cancelling the subscription closes the connection.
  ///
  /// (A plain controller rather than `async*`: an `async*` stream stops only
  /// at its next `yield`, so a cancel while waiting for the next line would
  /// keep the connection open until the next keep-alive.)
  Stream<DbEvent> events(String path, {Map<String, String> query = const {}}) {
    // Completing it aborts the request.
    final closed = Completer<void>();
    void close() {
      if (!closed.isCompleted) closed.complete();
    }

    StreamSubscription<DbEvent>? parsed;
    late final StreamController<DbEvent> controller;
    controller = StreamController<DbEvent>(
      onListen: () async {
        try {
          final response = await _openEvents(path, query, closed.future);
          if (closed.isCompleted) return; // cancelled while connecting
          final lines = response.stream
              // Closing aborts the request and the body ends with
              // "Request aborted": expected, so it is dropped.
              .handleError((Object _) {}, test: (_) => closed.isCompleted)
              .transform(utf8.decoder)
              .transform(const LineSplitter());
          parsed = parseEvents(lines).listen(
            controller.add,
            onError: (Object error, StackTrace stack) =>
                controller.addError(hideToken(error), stack),
            onDone: () {
              close();
              controller.close();
            },
          );
        } catch (error, stack) {
          if (closed.isCompleted) return; // aborted by closing: expected
          close();
          controller.addError(hideToken(error), stack);
          await controller.close();
        }
      },
      onPause: () => parsed?.pause(),
      onResume: () => parsed?.resume(),
      onCancel: () {
        close();
        // The abort ends the parser; no need to wait for it. An error it
        // ends with comes after closing, so it is ignored.
        parsed?.cancel().ignore();
      },
    );
    return controller.stream;
  }

  /// Opens the event stream; on a 401 refreshes the token and tries once
  /// more. Throws [DbReadDenied] when it is still 401 with a fresh token
  /// (the rules deny the read), otherwise a [DbException] unless the
  /// answer is 200.
  Future<http.StreamedResponse> _openEvents(
    String path,
    Map<String, String> query,
    Future<void> abortTrigger,
  ) async {
    var response = await _openStream(path, query, abortTrigger);
    final refresh = onUnauthorized;
    var refreshed = false;
    if (response.statusCode == 401 && refresh != null) {
      refreshed = true;
      try {
        await refresh();
      } on Exception {
        refreshed = false;
      }
      if (refreshed) {
        await response.stream.drain<void>();
        response = await _openStream(path, query, abortTrigger);
      }
    }
    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      throw _readError(
        response.statusCode,
        body,
        response.reasonPhrase,
        refreshed: refreshed,
      );
    }
    return response;
  }

  /// The error for a failed read. Firebase answers a read the rules deny
  /// with 401 "Permission denied", the same code as an expired token. So a
  /// 401 that is still there after a successful refresh (the token is
  /// fine) is a [DbReadDenied]: final, not worth retrying.
  Exception _readError(
    int statusCode,
    String body,
    String? reasonPhrase, {
    required bool refreshed,
  }) {
    final error = _error(statusCode, body, reasonPhrase);
    if (statusCode == 401 && refreshed) {
      return DbReadDenied(error.message);
    }
    return error;
  }

  Future<http.StreamedResponse> _openStream(
    String path,
    Map<String, String> query,
    Future<void> abortTrigger,
  ) {
    final request = http.AbortableRequest(
      'GET',
      url(path, query: query),
      abortTrigger: abortTrigger,
    )..headers['Accept'] = 'text/event-stream';
    return _client.send(request);
  }

  /// Sends one request; on a 401 refreshes the token and tries once more.
  Future<Object?> _request(
    String method,
    String path, {
    Map<String, String> query = const {},
    String? body,
  }) async {
    var response = await _send(method, url(path, query: query), body);
    final refresh = onUnauthorized;
    var refreshed = false;
    if (response.statusCode == 401 && refresh != null) {
      refreshed = true;
      try {
        await refresh();
      } on Exception {
        // Could not refresh (e.g. offline): report the original 401.
        refreshed = false;
      }
      if (refreshed) {
        response = await _send(method, url(path, query: query), body);
      }
    }
    // A read still refused with a fresh token is denied by the rules.
    if (method == 'GET' && response.statusCode == 401) {
      throw _readError(
        response.statusCode,
        response.body,
        response.reasonPhrase,
        refreshed: refreshed,
      );
    }
    return _decode(response);
  }

  Future<http.Response> _send(String method, Uri uri, String? body) async {
    final Future<http.Response> response = switch (method) {
      'GET' => _client.get(uri),
      'PUT' => _client.put(uri, body: body),
      'PATCH' => _client.patch(uri, body: body),
      'POST' => _client.post(uri, body: body),
      'DELETE' => _client.delete(uri),
      _ => throw ArgumentError.value(method, 'method'),
    };
    try {
      return await response.timeout(timeout);
    } on http.ClientException catch (error) {
      throw hideToken(error);
    }
  }

  /// [error] without the sign-in token: a network error carries the request
  /// address, which has `?auth=<token>`, and errors end up in the debug log.
  static Object hideToken(Object error) {
    if (error is! http.ClientException) return error;
    final uri = error.uri;
    if (uri == null || !uri.queryParameters.containsKey('auth')) return error;
    final safe = uri.replace(
      queryParameters: {...uri.queryParameters, 'auth': 'hidden'},
    );
    return error is http.RequestAbortedException
        ? http.RequestAbortedException(safe)
        : http.ClientException(error.message, safe);
  }

  Object? _decode(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.body.isEmpty ? null : jsonDecode(response.body);
    }
    throw _error(response.statusCode, response.body, response.reasonPhrase);
  }

  /// The [DbException] for an error response; Firebase sends
  /// `{"error": "..."}`.
  DbException _error(int statusCode, String body, String? reasonPhrase) {
    Object? decoded;
    try {
      decoded = body.isEmpty ? null : jsonDecode(body);
    } on FormatException {
      decoded = null;
    }
    final message = decoded is Map && decoded['error'] != null
        ? '${decoded['error']}'
        : reasonPhrase ?? 'Request failed';
    return DbException(statusCode, message);
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'db_api.dart';
import 'db_stream.dart';

/// Demo emergency switch: set it to false and every [watchPath] reads with a
/// `GET` every few seconds instead of keeping a live connection open.
const useLiveStream = true;

/// How long to wait before reconnecting after [failures] failed connects in
/// a row: 1, 2, 4, 8, 16, then 30 seconds.
Duration defaultBackoff(int failures) {
  final seconds = 1 << math.max(0, math.min(failures - 1, 5));
  return Duration(seconds: math.min(seconds, 30));
}

/// The value at [path] (with an optional [query]), now and after every
/// change. A single-subscription stream of whole JSON trees.
///
/// It keeps a live connection (`DbApi.events`) and:
/// - reconnects with [backoff] when the connection ends or fails;
/// - on `auth_revoked` calls `refreshToken(force: true)` and reconnects at
///   once;
/// - when the rules deny the read (a `cancel` event, or a 401 that stays
///   after a token refresh, at connect or while polling) emits
///   [DbReadDenied] and closes;
/// - after 3 failed connects in a row reads with a `GET` every [pollEvery]
///   and tries the live connection again every [retryLiveEvery];
/// - treats a connection with no event (not even the keep-alive Firebase
///   sends every 30 s) for [idleTimeout] as lost.
///
/// A new connection always starts with the whole value, so no change is
/// missed, and that first value is always emitted (also when it equals the
/// last one): a listener that shows a change the database never saved (e.g.
/// a write that failed while offline) gets the database's copy back once
/// the connection returns. The same goes for the first value of a run of
/// polling. Otherwise the same value is never emitted twice in a row.
/// Cancelling the subscription closes the connection and stops every
/// timer.
Stream<Object?> watchPath(
  DbApi db,
  String path, {
  Map<String, String> query = const {},
  required Future<void> Function({bool force}) refreshToken,
  Duration pollEvery = const Duration(seconds: 5),
  Duration retryLiveEvery = const Duration(seconds: 60),
  Duration idleTimeout = const Duration(seconds: 90),
  Duration Function(int failures) backoff = defaultBackoff,
  bool live = useLiveStream,
}) {
  return _PathWatch(
    db: db,
    path: path,
    query: query,
    refreshToken: refreshToken,
    pollEvery: pollEvery,
    retryLiveEvery: retryLiveEvery,
    idleTimeout: idleTimeout,
    backoff: backoff,
    live: live,
  ).controller.stream;
}

/// The state of one [watchPath] stream.
class _PathWatch {
  _PathWatch({
    required this.db,
    required this.path,
    required this.query,
    required this.refreshToken,
    required this.pollEvery,
    required this.retryLiveEvery,
    required this.idleTimeout,
    required this.backoff,
    required this.live,
  }) {
    controller = StreamController<Object?>(onListen: _start, onCancel: _stop);
  }

  final DbApi db;
  final String path;
  final Map<String, String> query;
  final Future<void> Function({bool force}) refreshToken;
  final Duration pollEvery;
  final Duration retryLiveEvery;
  final Duration idleTimeout;
  final Duration Function(int failures) backoff;
  final bool live;

  late final StreamController<Object?> controller;

  /// The open live connection, if any.
  StreamSubscription<DbEvent>? _connection;
  Timer? _reconnect;
  Timer? _idle;
  Timer? _poll;
  Timer? _retryLive;

  bool _closed = false;
  bool _polling = false;
  bool _pollRunning = false;

  /// True until the current run of polling has emitted its first value.
  bool _pollFirst = false;

  /// Failed connects in a row; reset by the first event of a connection.
  int _failures = 0;

  bool _hasValue = false;
  Object? _last;

  void _start() => live ? _connect() : _startPolling();

  void _connect() {
    if (_closed || _connection != null) return;
    _reconnect = null;
    Object? tree;
    var gotData = false;
    _resetIdle();
    _connection = db
        .events(path, query: query)
        .listen(
          (event) {
            _resetIdle();
            if (event.type == DbEventType.keepAlive) return;
            final first = !gotData;
            if (first) {
              // Connected: the first event is the whole value.
              gotData = true;
              _failures = 0;
              _stopPolling();
            }
            tree = applyEvent(tree, event);
            _emit(tree, always: first);
          },
          onError: (Object error) {
            _lost();
            if (error is DbReadDenied) {
              _finish(error);
            } else if (error is AuthRevoked) {
              _reauthorize(gotData);
            } else {
              _failed();
            }
          },
          onDone: () {
            _lost();
            _failed();
          },
          cancelOnError: true,
        );
  }

  /// The connection has ended (it calls no more callbacks).
  void _lost() {
    _connection = null;
    _idle?.cancel();
  }

  Future<void> _reauthorize(bool gotData) async {
    try {
      await refreshToken(force: true);
    } on Object {
      // No new token (e.g. offline): the next connect fails and backs off.
    }
    if (_closed) return;
    // A revoke right after connecting counts as a failure, so a server that
    // keeps revoking can't make it reconnect in a tight loop.
    if (gotData) {
      _connect();
    } else {
      _failed();
    }
  }

  void _failed() {
    if (_closed) return;
    _failures++;
    if (live && _failures >= 3) {
      _startPolling();
    } else {
      _reconnect = Timer(backoff(_failures), _connect);
    }
  }

  /// No event for [idleTimeout]: the connection is dead without saying so.
  void _resetIdle() {
    _idle?.cancel();
    _idle = Timer(idleTimeout, () {
      final connection = _connection;
      _connection = null;
      unawaited(connection?.cancel());
      _failed();
    });
  }

  void _startPolling() {
    if (_closed || _polling) return;
    _polling = true;
    _pollFirst = true;
    _pollOnce();
    _poll = Timer.periodic(pollEvery, (_) => _pollOnce());
    if (live) _retryLive = Timer.periodic(retryLiveEvery, (_) => _connect());
  }

  void _stopPolling() {
    if (!_polling) return;
    _polling = false;
    _poll?.cancel();
    _retryLive?.cancel();
  }

  Future<void> _pollOnce() async {
    if (_closed || _pollRunning) return;
    _pollRunning = true;
    try {
      final value = await db.get(path, query: query);
      if (_polling && !_closed) {
        _emit(value, always: _pollFirst);
        _pollFirst = false;
      }
    } on DbReadDenied catch (error) {
      if (!_closed) _finish(error);
    } on Object {
      // Keep the last value and try again on the next tick.
    } finally {
      _pollRunning = false;
    }
  }

  /// Sends [value] unless it equals the last one sent; [always] sends it
  /// anyway (the first value of a new connection or of polling).
  void _emit(Object? value, {bool always = false}) {
    if (_closed) return;
    if (!always && _hasValue && _sameJson(value, _last)) return;
    _hasValue = true;
    _last = value;
    controller.add(value);
  }

  /// Ends the stream with [error] (final, no reconnect).
  void _finish(Object error) {
    _cancelTimers();
    _closed = true;
    controller.addError(error);
    unawaited(controller.close());
  }

  /// The listener cancelled: close the connection and stop.
  void _stop() {
    _closed = true;
    _cancelTimers();
    final connection = _connection;
    _connection = null;
    // Not awaited: a connection still waiting for its answer finishes
    // cancelling only once the answer arrives.
    unawaited(connection?.cancel());
  }

  void _cancelTimers() {
    _reconnect?.cancel();
    _idle?.cancel();
    _poll?.cancel();
    _retryLive?.cancel();
  }
}

/// Whether two JSON values are equal (maps and lists compared by content).
bool _sameJson(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((key) => b.containsKey(key) && _sameJson(a[key], b[key]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

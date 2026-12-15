import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logic/money.dart';
import '../logic/split.dart';
import '../models/models.dart';
import '../services/backend_api.dart';
import '../services/db_stream.dart';
import '../services/fake_data.dart';
import '../services/local_cache.dart';
import '../services/outing_writes.dart';
import '../services/outings_api.dart';
import '../services/push_id.dart';
import 'last_error.dart';
import 'todos.dart';
import 'venues_provider.dart' show managedVenueId;

/// Every outing the user is in or invited to; all screens read from here,
/// so a change on one shows on the others.
///
/// **Demo** (no [OutingsApi]: no database, and widget tests): the fake
/// outings, kept in memory. Friends reply at once (votes, orders and
/// deposits are filled in for them).
///
/// **Live** (with an [OutingsApi]): it follows the session (see
/// [useSession]).
/// - A member streams their index `userOutings/{uid}` and one
///   `outings/{id}` per open outing (the newest [maxStreams]; older ones
///   are read once). Each event replaces that outing.
/// - A venue manager streams the outings at their venue into a separate
///   list ([bookingsAt], [bookingsStream]), so they never show up as
///   invites or to-dos.
/// - Every action changes what is shown at once and writes only the
///   user's own part of the outing in the background (`OutingWrites`), one
///   write after the other. If a write fails, the outing is read again and
///   [lastError] says so.
/// - A step finishes with "write, re-read, advance": after the last order
///   is confirmed, whoever confirmed it moves the outing on. There are no
///   fake replies.
/// - After a write that others should hear about (invited, booking
///   answered, bill closed, cash...), it asks the backend to tell them
///   ([_notify], phase 5).
class OutingsProvider extends ChangeNotifier with LastError {
  OutingsProvider([
    List<Outing>? initial,
    this._api,
    this._cache,
    this._backend,
  ]) : _outings = initial ?? (_api == null ? FakeData.outings : const []);

  /// The most outings streamed at once (newest first). Older ones, and
  /// settled or cancelled ones, are read once.
  static const maxStreams = 10;

  final OutingsApi? _api;

  /// Keeps cart drafts on the phone ([saveDraft]); null in the demo.
  final LocalCache? _cache;

  /// Our Vercel backend, told about each event ([_notify]); null in the
  /// demo and while `BACKEND_URL` isn't set (then nobody is told).
  final BackendApi? _backend;
  List<Outing> _outings;

  /// Live, venue manager: the outings at their venue, soonest first.
  List<Outing> _bookings = const [];
  var _created = 0;

  Session? _session;
  Member? _me;

  /// The session (uid, role, venue) the streams were started for.
  String? _startedKey;
  String? _startedUid;
  var _scheduled = false;
  var _paused = false;
  var _disposed = false;

  StreamSubscription<Set<String>>? _indexSub;
  StreamSubscription<List<Outing>>? _bookingsSub;

  /// One live stream per outing id.
  final _subs = <String, StreamSubscription<Outing?>>{};

  /// The last copy each running outing stream delivered (null: it no
  /// longer exists). See [_streamedCopy].
  final _streamed = <String, Outing?>{};

  /// The last list the venue manager's bookings stream delivered.
  List<Outing>? _streamedBookings;

  /// The ids in `userOutings/{uid}`.
  Set<String> _index = const {};

  /// Outings a screen is watching ([watch]) and how many times.
  final _watched = <String, int>{};

  /// Outings created here whose write hasn't landed yet.
  final _unsaved = <String>{};

  /// Outings the rules no longer let this user read.
  final _denied = <String>{};

  /// Outings being read once ([fetch]).
  final _fetching = <String>{};

  /// True when outings come from the database.
  bool get isLive => _api != null;

  /// How long Home, Outings and Bookings wait for the list before saying it
  /// couldn't load (the live stream itself keeps reconnecting meanwhile).
  static const listTimeout = Duration(seconds: 15);

  /// Live: whether the list (the manager's bookings, or the member's
  /// `userOutings` index and the first of its outings) has arrived since
  /// the streams started.
  var _listArrived = false;
  String? _listError;
  Timer? _listTimer;

  /// True while the list is still on its way (never in the demo). Screens
  /// show a spinner instead of "No outings yet".
  bool get listLoading => _api != null && !_listArrived && _listError == null;

  /// Why the list couldn't load (shown with Retry, see [retryList]).
  String? get listError => _listError;

  /// Retry: starts the live streams again (they reconnect at once).
  void retryList() {
    if (_api == null || _session == null || _paused || _disposed) return;
    _stopLive();
    _listError = null;
    _startLive();
    notifyListeners();
  }

  void _listHasArrived() {
    _listArrived = true;
    _listError = null;
    _listTimer?.cancel();
  }

  List<Outing> get outings => _outings;

  List<Outing> get _state => _outings;
  set _state(List<Outing> value) {
    _outings = value;
    notifyListeners();
  }

  /// One outing by id (a member's or a venue booking). Throws a
  /// [StateError] when there is none; see [tryById].
  Outing byId(String id) =>
      tryById(id) ?? (throw StateError('No outing with id $id'));

  /// One outing by id, or null when it isn't loaded (or doesn't exist).
  Outing? tryById(String id) {
    for (final o in _outings) {
      if (o.id == id) return o;
    }
    for (final o in _bookings) {
      if (o.id == id) return o;
    }
    return null;
  }

  /// Outings the user has joined that aren't over: dated ones first
  /// (soonest first), then the ones whose date is still to be decided.
  List<Outing> get upcoming => [
    for (final o in _outings)
      if (o.hasJoined && !_isOver(o)) o,
  ]..sort(_soonestFirst);

  /// Joined outings that are over (everyone paid, or cancelled), newest
  /// first, then undated ones. The Outings tab shows them under "Past".
  List<Outing> get past =>
      [
        for (final o in _outings)
          if (o.hasJoined && _isOver(o)) o,
      ]..sort(
        (a, b) => a.date == null || b.date == null
            ? _soonestFirst(a, b)
            : b.date!.compareTo(a.date!),
      );

  static bool _isOver(Outing o) =>
      o.status == OutingStatus.settled || o.status == OutingStatus.cancelled;

  /// Invites the user hasn't accepted or declined yet.
  List<Outing> get invites => [
    for (final o in _outings)
      if (!o.hasJoined && !o.declined && o.status != OutingStatus.cancelled) o,
  ];

  /// Everything waiting for the user (shown under "Needs you" on Home).
  List<Todo> get todos => todosFor(_outings);

  /// Outings booked at [venueId] (for the venue manager), soonest first.
  /// Live, these are the manager's own bookings, never their outings as a
  /// member.
  List<Outing> bookingsAt(String venueId) => [
    for (final o in _api == null ? _outings : _bookings)
      if (o.venueId == venueId) o,
  ]..sort(_soonestFirst);

  /// The venue manager's bookings: live, everything at their venue; in
  /// the demo, Café Nile's.
  List<Outing> get bookings =>
      _api == null ? bookingsAt(managedVenueId) : _bookings;

  static int _soonestFirst(Outing a, Outing b) {
    final da = a.date, db = b.date;
    if (da == null && db == null) return 0;
    if (da == null) return 1;
    if (db == null) return -1;
    return da.compareTo(db);
  }

  /// Changes the outing [id] (in either list). Returns false when [change]
  /// left it as it was (or there is no such outing).
  bool _update(String id, Outing Function(Outing) change) {
    var changed = false;
    Outing changeOne(Outing o) {
      final next = change(o);
      if (!identical(next, o)) changed = true;
      return next;
    }

    _bookings = [
      for (final o in _bookings)
        if (o.id == id) changeOne(o) else o,
    ];
    _state = [
      for (final o in _state)
        if (o.id == id) changeOne(o) else o,
    ];
    return changed;
  }

  // ---- The session and the live streams ----

  /// Called by the provider tree whenever the `AuthProvider` or the
  /// `UserProvider` changes. [me] is the signed-in user as a member (the
  /// organizer of the outings they create).
  ///
  /// A new session (another user, or a manager's new venue) stops the old
  /// streams and starts new ones; a new user also clears the outings. The
  /// same session again (e.g. a new token) changes nothing. This runs while
  /// widgets build, so the work runs in a microtask, after the build.
  /// Nothing happens in the demo.
  void useSession(Session? session, {Member? me}) {
    if (_api == null) return;
    _session = session;
    if (me != null) _me = me;
    if (_keyOf(session) == _startedKey || _scheduled) return;
    _scheduled = true;
    Future.microtask(_followSession);
  }

  static String? _keyOf(Session? s) =>
      s == null ? null : '${s.uid} ${s.role.name} ${s.venueId}';

  void _followSession() {
    _scheduled = false;
    if (_disposed) return;
    final session = _session;
    final key = _keyOf(session);
    if (key == _startedKey) return;
    _stopLive();
    // Another user: the last one's outings go. (Not on the first start: a
    // page opened before it, e.g. from a notification, keeps its outing.)
    if (_startedUid != null && session?.uid != _startedUid) {
      _outings = const [];
      _bookings = const [];
      _index = const {};
      _watched.clear();
      _unsaved.clear();
      _denied.clear();
      _fetching.clear();
      clearLastError();
    }
    _startedKey = key;
    _startedUid = session?.uid;
    _listArrived = false;
    _listError = null;
    if (session != null && !_paused) _startLive();
    notifyListeners();
  }

  /// The app went to the background: closes every live connection. The
  /// outings stay on screen.
  void pauseLive() {
    if (_api == null || _paused) return;
    _paused = true;
    _stopLive();
  }

  /// The app is back: opens the live connections again. Each starts with
  /// the whole value, so nothing missed meanwhile is lost.
  void resumeLive() {
    if (_api == null || !_paused) return;
    _paused = false;
    if (_session != null && !_disposed) _startLive();
  }

  void _startLive() {
    final api = _api!;
    final session = _session!;
    if (!_listArrived) {
      _listTimer = Timer(listTimeout, () {
        final what = session.isManager ? 'bookings' : 'outings';
        _listError = "Couldn't load your $what. Check your connection.";
        notifyListeners();
      });
    }
    if (session.isManager) {
      final venueId = session.venueId;
      if (venueId == null) return _listHasArrived();
      _bookingsSub = api
          .watchBookings(venueId, managerUid: session.uid)
          .listen(
            (list) {
              _listHasArrived();
              _streamedBookings = list;
              _bookings = list;
              notifyListeners();
            },
            onError: (Object e) {
              debugPrint('Bookings stream stopped: $e');
              // Final: the rules refuse the venue's bookings query.
              if (e is DbReadDenied) {
                _listFailed("Couldn't load your venue's bookings.");
              }
            },
          );
      return;
    }
    _indexSub = api
        .watchIndex(session.uid)
        .listen(
          _onIndex,
          onError: (Object e) {
            debugPrint('Outings index stopped: $e');
            _listFailed("Couldn't load your outings.");
          },
        );
    _syncStreams();
  }

  /// The list stream ended for good (e.g. the rules refused it).
  void _listFailed(String message) {
    _listTimer?.cancel();
    _listError = message;
    notifyListeners();
  }

  void _stopLive() {
    _listTimer?.cancel();
    unawaited(_indexSub?.cancel());
    _indexSub = null;
    unawaited(_bookingsSub?.cancel());
    _bookingsSub = null;
    for (final sub in _subs.values) {
      unawaited(sub.cancel());
    }
    _subs.clear();
    _streamed.clear();
    _streamedBookings = null;
  }

  void _onIndex(Set<String> ids) {
    _index = ids;
    // With outings still to load, the list arrives with the first of them
    // (in [_onOuting] or [fetch]), so Home never says "No outings yet" first.
    if (!ids.any((id) => tryById(id) == null && !_denied.contains(id))) {
      _listHasArrived();
    }
    // Outings the user was taken out of go (but not one created here that
    // hasn't reached the index yet, or one a screen is showing).
    _outings = [
      for (final o in _outings)
        if (ids.contains(o.id) ||
            _unsaved.contains(o.id) ||
            _watched.containsKey(o.id))
          o,
    ];
    _syncStreams();
    notifyListeners();
  }

  /// Starts and stops the outing streams to match [_index] and [_watched],
  /// and reads the rest of the index once.
  void _syncStreams() {
    final api = _api;
    final session = _session;
    if (api == null || session == null || session.isManager) return;
    if (_paused || _disposed) return;
    final wanted = _wantedStreams();
    for (final id in [..._subs.keys]) {
      if (!wanted.contains(id)) {
        unawaited(_subs.remove(id)!.cancel());
        _streamed.remove(id);
      }
    }
    for (final id in wanted) {
      _subs[id] ??= api
          .watchOuting(id, currentUserId: session.uid)
          .listen(
            (o) => _onOuting(id, o),
            onError: (Object e) => _onOutingError(id, e),
          );
    }
    for (final id in _index) {
      if (!wanted.contains(id) &&
          tryById(id) == null &&
          !_denied.contains(id) &&
          !_unsaved.contains(id)) {
        unawaited(fetch(id));
      }
    }
  }

  /// The newest [maxStreams] open outings in the index, plus every outing
  /// a screen is watching.
  Set<String> _wantedStreams() {
    bool readable(String id) => !_denied.contains(id) && !_unsaved.contains(id);
    bool open(String id) {
      final status = tryById(id)?.status;
      return status != OutingStatus.settled && status != OutingStatus.cancelled;
    }

    // Push ids sort by creation time.
    final newest = [
      for (final id in _index)
        if (readable(id) && open(id)) id,
    ]..sort((a, b) => b.compareTo(a));
    return {
      ...newest.take(maxStreams),
      for (final id in _watched.keys)
        if (readable(id)) id,
    };
  }

  void _onOuting(String id, Outing? outing) {
    if (_index.contains(id)) _listHasArrived();
    _streamed[id] = outing;
    if (outing != null) {
      _put(outing);
    } else if (!_unsaved.contains(id)) {
      _remove(id);
    }
    // A settled or cancelled outing stops streaming.
    _syncStreams();
    notifyListeners();
  }

  void _onOutingError(String id, Object error) {
    // The stream has ended, so one-off reads are the best copy again.
    _streamed.remove(id);
    if (error is! DbReadDenied) {
      debugPrint('Outing stream $id: $error');
      return;
    }
    if (_index.contains(id)) _listHasArrived();
    _subs.remove(id);
    _denied.add(id);
    _remove(id);
    reportError("You're no longer in this outing.");
  }

  /// What the live stream last said about the outing [id]. `known` is
  /// false when no running stream has delivered it yet; then a one-off read
  /// is the best copy there is.
  ///
  /// A one-off read (`GET`) and the stream use different connections, so a
  /// read answered before someone else's write can arrive after the
  /// stream's event for that write. The stream never sends the same value
  /// twice, so if the read replaced the stream's copy, the older copy would
  /// stay on screen until the next change. That is why one-off reads never
  /// replace an outing a stream has delivered: the stream's copy is as new
  /// as anything read, and anything newer comes through it.
  ({bool known, Outing? outing}) _streamedCopy(String id) {
    if (_subs.containsKey(id) && _streamed.containsKey(id)) {
      return (known: true, outing: _streamed[id]);
    }
    final bookings = _streamedBookings;
    if (_bookingsSub != null && bookings != null) {
      for (final o in bookings) {
        if (o.id == id) return (known: true, outing: o);
      }
    }
    return (known: false, outing: null);
  }

  /// Adds [outing] or replaces the copy shown.
  void _put(Outing outing) {
    List<Outing> putInto(List<Outing> list, int Function(Outing, Outing) by) {
      if (!list.any((o) => o.id == outing.id)) {
        return [...list, outing]..sort(by);
      }
      return [
        for (final o in list)
          if (o.id == outing.id) outing else o,
      ];
    }

    if (_session?.isManager ?? false) {
      _bookings = putInto(_bookings, _soonestFirst);
    } else {
      // Newest first (push ids sort by creation time).
      _outings = putInto(_outings, (a, b) => b.id.compareTo(a.id));
    }
  }

  void _remove(String id) {
    _outings = [
      for (final o in _outings)
        if (o.id != id) o,
    ];
    _bookings = [
      for (final o in _bookings)
        if (o.id != id) o,
    ];
  }

  /// The outing [id] now and after every change (null while it isn't
  /// loaded or no longer exists). For `StreamProvider`s on a screen.
  ///
  /// Live, it also makes sure the outing is streamed (e.g. opened from a
  /// notification before the index loaded) and reads it once if it isn't
  /// loaded yet. In the demo it follows the in-memory changes.
  Stream<Outing?> watch(String id) {
    late final StreamController<Outing?> controller;
    Outing? last;
    var sent = false;
    void push() {
      final now = tryById(id);
      if (sent && identical(now, last)) return;
      sent = true;
      last = now;
      controller.add(now);
    }

    controller = StreamController<Outing?>(
      onListen: () {
        addListener(push);
        push();
        if (_api == null) return;
        _watched[id] = (_watched[id] ?? 0) + 1;
        _syncStreams();
        if (tryById(id) == null) unawaited(fetch(id));
      },
      onCancel: () {
        if (_disposed) return;
        removeListener(push);
        if (_api == null) return;
        final count = (_watched[id] ?? 1) - 1;
        if (count > 0) {
          _watched[id] = count;
        } else {
          _watched.remove(id);
          _syncStreams();
        }
      },
    );
    return controller.stream;
  }

  /// The venue manager's [bookings] now and after every change.
  Stream<List<Outing>> get bookingsStream {
    late final StreamController<List<Outing>> controller;
    List<Outing>? last;
    void push() {
      final now = bookings;
      if (last != null && listEquals(now, last)) return;
      last = now;
      controller.add(now);
    }

    controller = StreamController<List<Outing>>(
      onListen: () {
        addListener(push);
        push();
      },
      onCancel: () {
        if (!_disposed) removeListener(push);
      },
    );
    return controller.stream;
  }

  /// Reads the outing [id] from the database once and shows it. Returns
  /// it, or null when it doesn't exist. If it can't be read (offline) the
  /// copy shown stays and is returned. In the demo it returns the
  /// in-memory outing.
  ///
  /// Listeners are told when it finishes, also when it failed, so a page
  /// waiting for it ([isFetching]) can stop its spinner.
  Future<Outing?> fetch(String id) async {
    final api = _api;
    final uid = _session?.uid;
    if (api == null || uid == null || !_fetching.add(id)) return tryById(id);
    Outing? outing;
    var read = false;
    var denied = false;
    try {
      outing = await api.fetch(id, currentUserId: uid);
      read = true;
    } on DbReadDenied {
      // The rules don't let this user read it (e.g. an old link): the same
      // as gone.
      denied = true;
    } catch (e) {
      if (e is! Exception) debugPrint('Could not read outing $id: $e');
    }
    _fetching.remove(id);
    if (_disposed || uid != _session?.uid) return null;
    if ((read || denied) && _index.contains(id)) _listHasArrived();
    // (An outing created here and not saved yet reads as denied too: the
    // rules can't find its members. It stays.)
    if (denied && !_unsaved.contains(id)) {
      _denied.add(id);
      unawaited(_subs.remove(id)?.cancel());
      _streamed.remove(id);
      _remove(id);
      notifyListeners();
      return null;
    }
    if (denied) {
      notifyListeners();
      return tryById(id);
    }
    // A live stream already delivered it: its copy is at least as new.
    if (!read || _streamedCopy(id).known) {
      notifyListeners();
      return tryById(id);
    }
    if (outing != null) {
      _put(outing);
    } else if (!_unsaved.contains(id)) {
      _remove(id);
    }
    notifyListeners();
    return outing;
  }

  /// True while the outing [id] is being read once ([fetch]). A page
  /// waiting for an outing that isn't loaded shows a spinner meanwhile,
  /// then "no longer available" if it never came.
  bool isFetching(String id) => _fetching.contains(id);

  // ---- Writing in the background (live only) ----

  /// The writes still running, one after the other. Tests await it.
  Future<void> _writes = Future.value();

  @visibleForTesting
  Future<void> get pendingWrites => _writes;

  /// Queues [send] after the writes before it. If it fails, the outing is
  /// read again (a new outing that never got saved goes) and [lastError]
  /// is [failure].
  ///
  /// Completes with true once [send] has landed, false when it failed or
  /// didn't run. Most actions don't wait for it; the booking handshake
  /// does.
  Future<bool> _write(
    String outingId,
    String failure,
    Future<void> Function(OutingsApi api, String uid) send,
  ) {
    final api = _api;
    final uid = _session?.uid;
    if (api == null || uid == null) return Future.value(false);
    final saved = _writes.then(
      (_) => _runWrite(api, uid, outingId, failure, send),
    );
    _writes = saved.then<void>(
      (_) {},
      onError: (Object e) => debugPrint('Save failed: $e'),
    );
    return saved.catchError((Object _) => false);
  }

  Future<bool> _runWrite(
    OutingsApi api,
    String uid,
    String outingId,
    String failure,
    Future<void> Function(OutingsApi api, String uid) send,
  ) async {
    bool current() => !_disposed && uid == _session?.uid;
    if (!current() || tryById(outingId) == null) return false;
    try {
      await send(api, uid);
      return true;
    } catch (e) {
      if (e is! Exception) debugPrint('Save failed: $e');
      if (!current()) return false;
      if (_unsaved.remove(outingId)) {
        _remove(outingId);
      } else {
        await _reread(api, uid, outingId);
        if (!current()) return false;
      }
      reportError(failure);
      return false;
    }
  }

  /// After a failed write: shows the database's copy of the outing again.
  /// That is the live stream's last copy when it has one ([_streamedCopy]),
  /// otherwise the outing is read once. If it can't be read either
  /// (offline), what is shown stays.
  Future<void> _reread(OutingsApi api, String uid, String id) async {
    if (_restoreStreamed(id)) return;
    final Outing? saved;
    try {
      saved = await api.fetch(id, currentUserId: uid);
    } catch (_) {
      return;
    }
    if (_disposed || uid != _session?.uid) return;
    // The stream may have delivered while the read was on its way.
    if (_restoreStreamed(id)) return;
    if (saved == null) {
      _remove(id);
    } else {
      _put(saved);
    }
  }

  /// Shows the live stream's last copy of [id] again, dropping changes
  /// shown here that were never saved. False when no stream has it.
  bool _restoreStreamed(String id) {
    final live = _streamedCopy(id);
    if (!live.known) return false;
    final outing = live.outing;
    if (outing == null) {
      _remove(id);
    } else {
      _put(outing);
    }
    return true;
  }

  /// Write, re-read, advance: after the user's own write, reads the outing
  /// again and, if it is still at [from] and [complete] (e.g. everyone
  /// going has ordered), moves it to the next status. Writing the same
  /// status twice is allowed, so two people finishing at once is harmless.
  Future<void> _advanceIfComplete(
    OutingsApi api,
    String uid,
    String id,
    OutingStatus from,
    bool Function(Outing) complete,
  ) async {
    final fresh = await api.fetch(id, currentUserId: uid);
    if (fresh == null || _disposed || uid != _session?.uid) return;
    var next = fresh.status;
    final venue = fresh.venue;
    if (fresh.status == from && venue != null && complete(fresh)) {
      next = OutingWrites.statusAfter(from, venue);
      if (next != from) {
        await api.update(OutingWrites.advance(id, next));
        _notifyIfRequested(id, next);
      }
    }
    if (_disposed || uid != _session?.uid) return;
    if (_streamedCopy(id).known) {
      // Streamed: the read may be older than what the stream has shown
      // meanwhile, so only the new status is applied. The stream brings
      // the rest.
      _settleStatus(id, from, next);
    } else {
      _put(fresh.copyWith(status: next));
    }
    notifyListeners();
  }

  /// [_advanceIfComplete] after the user's own write has landed. If moving
  /// on fails, the user's write is still saved, so this says that instead
  /// of "couldn't save" ([failure]; null to stay quiet) and shows the
  /// database's copy again. The organizer can move the outing on later
  /// ([closeOrders], [confirmBooking]).
  Future<void> _advanceOrReport(
    OutingsApi api,
    String uid,
    String id,
    OutingStatus from,
    bool Function(Outing) complete, {
    String? failure,
  }) async {
    try {
      await _advanceIfComplete(api, uid, id, from, complete);
    } catch (e) {
      if (e is! Exception) debugPrint('Advance failed: $e');
      if (_disposed || uid != _session?.uid) return;
      await _reread(api, uid, id);
      if (_disposed || uid != _session?.uid) return;
      if (failure != null) {
        reportError(failure);
      } else {
        notifyListeners();
      }
    }
  }

  /// Shows [to] instead of [from] once the database has the real status.
  void _settleStatus(String id, OutingStatus from, OutingStatus to) {
    if (from == to) return;
    _update(id, (o) => o.status == from ? o.copyWith(status: to) : o);
  }

  /// Live, after the user's write has landed: asks the backend to tell the
  /// others about [event] (a notification and a push, architecture §7.4).
  /// Fire and forget: if it fails, the user's change is still saved and
  /// nothing is shown. Nothing happens in the demo or without a backend.
  void _notify(String event, String outingId, {List<String>? to}) {
    final backend = _backend;
    if (backend == null || _api == null) return;
    unawaited(
      backend.notify(event, outingId, to: to).catchError((Object e) {
        debugPrint('Notify $event failed: $e');
      }),
    );
  }

  /// The steps where the venue already has the booking request, so its
  /// manager hears when someone says no or the outing is cancelled.
  static const _atVenue = {
    OutingStatus.pendingVenue,
    OutingStatus.rejected,
    OutingStatus.deposits,
    OutingStatus.confirmed,
  };

  /// Tells the venue manager when this client moved the outing to the
  /// venue's answer.
  void _notifyIfRequested(String id, OutingStatus next) {
    if (next == OutingStatus.pendingVenue) _notify('bookingRequested', id);
  }

  /// The signed-in user as the organizer of a new outing. Before their
  /// profile has loaded, the start of their email stands in for the name.
  Member get _organizer {
    final session = _session!;
    final name = _me?.id == session.uid ? _me!.name.trim() : '';
    final fallback = session.email.split('@').first;
    return Member(
      id: session.uid,
      name: name.isNotEmpty
          ? name
          : (fallback.isNotEmpty ? fallback : 'Someone'),
      colorIndex: 0,
    );
  }

  static const _offline = 'Check your connection.';

  // ---- Actions ----

  /// Creates an outing organised by the current user and returns its id.
  ///
  /// With more than one place it starts with a vote. In the demo the
  /// invited friends' votes are filled in straight away. Live, the outing
  /// and every member's index entry are written in one go.
  String create({
    required String name,
    required DateTime? date,
    required List<Venue> places,
    required List<Member> friends,
  }) {
    assert(places.isNotEmpty && friends.isNotEmpty);
    if (_api != null) {
      return _createLive(
        name: name,
        date: date,
        places: places,
        friends: friends,
      );
    }
    _created++;
    final id = 'new-$_created';
    final me = FakeData.youssef;

    var outing = Outing(
      id: id,
      name: name,
      date: date,
      organizerId: me.id,
      status: OutingStatus.vote,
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

  String _createLive({
    required String name,
    required DateTime? date,
    required List<Venue> places,
    required List<Member> friends,
  }) {
    final session = _session;
    if (session == null) throw StateError('Sign in to create an outing.');
    final uid = session.uid;
    final id = newPushId();
    final others = [
      for (final f in friends)
        if (f.id != uid) f,
    ];
    // Colour = position in the outing (the organizer first).
    final outing = Outing(
      id: id,
      name: name,
      date: date,
      organizerId: uid,
      status: OutingWrites.firstStatus(places),
      members: [
        _organizer,
        for (final (i, f) in others.indexed)
          Member(id: f.id, name: f.name, colorIndex: i + 1),
      ],
      currentUserId: uid,
      candidates: places,
      venue: places.length == 1 ? places.single : null,
      createdAt: DateTime.now().toUtc(),
      joinedIds: {uid},
      declinedIds: const {},
    );
    _unsaved.add(id);
    _state = [outing, ..._state];
    _write(id, "Couldn't create the outing. $_offline", (api, _) async {
      await api.update(OutingWrites.create(outing));
      _unsaved.remove(id);
      _syncStreams();
      if (others.isNotEmpty) {
        _notify('invited', id, to: [for (final f in others) f.id]);
      }
      _notifyIfRequested(id, outing.status);
    });
    return id;
  }

  /// Accepts an invite.
  void join(String id) {
    if (_update(id, (o) => o.copyWith(hasJoined: true))) {
      _write(
        id,
        "Couldn't save your answer. $_offline",
        (api, uid) => api.update(OutingWrites.join(id, uid)),
      );
    }
  }

  /// Undo for [join]: back to being an invite (never for the organizer).
  void unjoin(String id) {
    final changed = _update(
      id,
      (o) => o.isOrganizer ? o : o.copyWith(hasJoined: false),
    );
    if (changed) {
      _write(
        id,
        "Couldn't save your answer. $_offline",
        (api, uid) => api.update(OutingWrites.unjoin(id, uid)),
      );
    }
  }

  /// Turns down an invite: it disappears from Home.
  ///
  /// Live, an unanswered invite holds up the order step (see
  /// `Outing.awaitedIds`), so after declining it the outing moves on if
  /// everyone else has ordered. The deposit step is not moved here: only
  /// the backend and the organizer may move it ("Confirm the booking").
  void decline(String id) {
    final changed = _update(
      id,
      (o) => o.hasJoined ? o : o.copyWith(declined: true),
    );
    if (changed) {
      _write(id, "Couldn't save your answer. $_offline", (api, uid) async {
        await api.update(OutingWrites.decline(id, uid));
        // The venue already has the booking: its manager hears the "no".
        if (_atVenue.contains(tryById(id)?.status)) {
          _notify('memberDeclined', id);
        }
        if (tryById(id)?.status == OutingStatus.order) {
          await _advanceOrReport(
            api,
            uid,
            id,
            OutingStatus.order,
            (o) => o.awaitedIds.every(o.hasConfirmedOrder),
          );
        }
      });
    }
  }

  /// Undo for [decline].
  void undecline(String id) {
    if (_update(id, (o) => o.copyWith(declined: false))) {
      _write(
        id,
        "Couldn't save your answer. $_offline",
        (api, uid) => api.update(OutingWrites.undecline(id, uid)),
      );
    }
  }

  /// Undo for [vote]: puts back [previous] (null means "hadn't voted").
  void restoreVote(String id, String? previous) {
    final changed = _update(id, (o) {
      if (!o.isVoting) return o;
      final votes = {...o.votes}..remove(o.currentUserId);
      if (previous != null) votes[o.currentUserId] = previous;
      return o.copyWith(votes: votes);
    });
    if (changed) {
      _write(
        id,
        "Couldn't save your vote. $_offline",
        (api, uid) => api.update(OutingWrites.vote(id, uid, previous)),
      );
    }
  }

  /// Organizer only: sets or clears the date.
  void setDate(String id, DateTime? date) {
    final changed = _update(id, (o) {
      if (!o.isOrganizer) return o;
      return o.copyWith(date: date, clearDate: date == null);
    });
    if (changed) {
      _write(
        id,
        "Couldn't save the date. $_offline",
        (api, _) => api.update(OutingWrites.setDate(id, date)),
      );
    }
  }

  /// Organizer only: invites more friends. In the demo they catch up
  /// straight away (vote, order and deposit as far as the outing has got);
  /// live, they get an invite and answer it themselves.
  void invite(String id, List<Member> friends) {
    if (_api != null) {
      _inviteLive(id, friends);
      return;
    }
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

  void _inviteLive(String id, List<Member> friends) {
    final before = tryById(id);
    if (before == null || !before.isOrganizer) return;
    final known = {for (final m in before.members) m.id};
    final added = [
      for (final f in friends)
        if (known.add(f.id)) f,
    ];
    if (added.isEmpty) return;
    // Colour = position in the outing.
    final newcomers = [
      for (final (i, f) in added.indexed)
        Member(id: f.id, name: f.name, colorIndex: before.members.length + i),
    ];
    _update(id, (o) => o.copyWith(members: [...o.members, ...newcomers]));
    _write(id, "Couldn't invite your friends. $_offline", (api, _) async {
      await api.update(OutingWrites.invite(before, newcomers));
      _notify('invited', id, to: [for (final m in newcomers) m.id]);
    });
  }

  /// Organizer only: who pays 0 and why (e.g. {'omar': 'Birthday'}).
  /// Only people going count; someone who already paid can't be added, and
  /// at least one person going has to pay.
  ///
  /// Returns true when the outing changed (false when it was refused or
  /// nothing was different), so the sheet only says "split again" when it
  /// was.
  bool setExceptions(String id, Map<String, String> reasons, {String? note}) {
    final changed = _update(id, (o) {
      if (!o.canEditExceptions) return o;
      final going = o.goingIds;
      final allowed = {
        for (final e in reasons.entries)
          if (going.contains(e.key) && !o.statusOf(e.key).isSettled)
            e.key: e.value,
      };
      if (allowed.length >= going.length) return o;
      if (mapEquals(allowed, o.exceptionReasons) && o.exceptionsNote == note) {
        return o;
      }
      return o.copyWith(
        exceptionReasons: allowed,
        exceptionsNote: note,
        clearExceptionsNote: note == null,
      );
    });
    final saved = tryById(id);
    if (changed && saved != null) {
      _write(
        id,
        "Couldn't save who pays 0. $_offline",
        (api, _) => api.update(
          OutingWrites.setExceptions(
            id,
            saved.exceptionReasons,
            note: saved.exceptionsNote,
          ),
        ),
      );
    }
    return changed;
  }

  /// The current user's vote.
  void vote(String id, String venueId) {
    final changed = _update(id, (o) {
      if (!o.isVoting) return o;
      return o.copyWith(votes: {...o.votes, o.currentUserId: venueId});
    });
    if (changed) {
      _write(
        id,
        "Couldn't save your vote. $_offline",
        (api, uid) => api.update(OutingWrites.vote(id, uid, venueId)),
      );
    }
  }

  /// Organizer only: closes the vote and goes with the leading place.
  void closeVote(String id) {
    final live = _api != null;
    final changed = _update(id, (o) {
      if (!o.isVoting || !o.isOrganizer) return o;
      final chosen = o.copyWith(venue: o.leadingVenue);
      if (!live) return _enterStage(chosen, chosen.nextStage(OutingStage.vote));
      return chosen.copyWith(
        venueId: o.leadingVenue.id,
        status: OutingWrites.statusAfter(OutingStatus.vote, o.leadingVenue),
      );
    });
    if (!changed || !live) return;
    final shown = byId(id);
    final venue = shown.venue!;
    _write(id, "Couldn't close the vote. $_offline", (api, _) async {
      final next = OutingWrites.statusAfter(OutingStatus.vote, venue);
      await api.update(OutingWrites.closeVote(id, venue, next));
      _settleStatus(id, shown.status, next);
      _notify('placeChosen', id);
      _notifyIfRequested(id, next);
    });
  }

  // ---- Cart drafts (kept on the phone with Hive) ----

  /// Keeps the current user's unconfirmed order for the outing [id], so it
  /// is still there when they leave the menu and come back (also after
  /// closing the app). Nothing is kept in the demo (no cache).
  void saveDraft(
    String id, {
    required Map<String, int> own,
    required Map<String, int> shared,
    Map<String, Set<String>> sharedWith = const {},
  }) {
    final o = tryById(id);
    if (o == null || _cache == null) return;
    unawaited(_cache.saveDraft(o.currentUserId, id, own, shared, sharedWith));
  }

  /// The current user's draft for the outing [id] ([saveDraft]), or null
  /// when there is none. Dishes no longer on the outing's menu are left out.
  ({
    Map<String, int> own,
    Map<String, int> shared,
    Map<String, Set<String>> sharedWith,
  })?
  loadDraft(String id) {
    final o = tryById(id);
    final draft = o == null ? null : _cache?.loadDraft(o.currentUserId, id);
    if (o == null || draft == null) return null;
    final menu = {for (final m in o.likelyVenue.menu) m.id};
    Map<String, int> onMenu(Map<String, int> lines) => _withoutZeros({
      for (final e in lines.entries)
        if (menu.contains(e.key)) e.key: e.value,
    });
    final shared = onMenu(draft.shared);
    return (
      own: onMenu(draft.own),
      shared: shared,
      sharedWith: {
        for (final e in draft.sharedWith.entries)
          if (shared.containsKey(e.key)) e.key: e.value,
      },
    );
  }

  /// Saves the current user's order and confirms it, and forgets their
  /// draft ([saveDraft]). When everyone invited (who hasn't declined,
  /// `Outing.awaitedIds`) has ordered, the outing moves on (live: whoever
  /// confirms last moves it, after reading it again). The organizer can
  /// also move on earlier ([closeOrders]).
  ///
  /// Once the outing is booked (`confirmed`) this is ordering at the table:
  /// the new dishes simply join the bill and the status stays.
  void confirmMyOrder(
    String id, {
    required Map<String, int> own,
    required Map<String, int> shared,
    Map<String, Set<String>> sharedWith = const {},
  }) {
    final o = tryById(id);
    if (o != null) unawaited(_cache?.clearDraft(o.currentUserId, id));
    final groups = {
      for (final e in sharedWith.entries)
        if (e.value.isNotEmpty && (shared[e.key] ?? 0) > 0) e.key: e.value,
    };
    final live = _api != null;
    final changed = _update(id, (o) {
      final me = o.currentUserId;
      // At a venue that takes full payment, the pre-order someone pays
      // before the booking can't change until it is booked (the rules
      // refuse it too); extras are added at the table (#28).
      if (o.status == OutingStatus.deposits && o.prepay.containsKey(me)) {
        return o;
      }
      var updated = o.copyWith(
        orders: {...o.orders, me: _withoutZeros(own)},
        sharedOrders: {...o.sharedOrders, me: _withoutZeros(shared)},
        sharedWith: {...o.sharedWith, me: groups},
        ordersConfirmed: {...o.ordersConfirmed, me},
      );
      if (live) return updated;
      final everyoneOrdered = updated.awaitedIds.every(
        updated.hasConfirmedOrder,
      );
      if (updated.stage == OutingStage.order && everyoneOrdered) {
        updated = _enterStage(updated, updated.nextStage(OutingStage.order));
      }
      return updated;
    });
    if (!changed || !live) return;
    _write(id, "Couldn't save your order. $_offline", (api, uid) async {
      await api.update(
        OutingWrites.confirmOrder(
          id,
          uid,
          own: own,
          shared: shared,
          sharedWith: groups,
        ),
      );
      await _advanceOrReport(
        api,
        uid,
        id,
        OutingStatus.order,
        (o) => o.awaitedIds.every(o.hasConfirmedOrder),
        failure:
            "Your order is saved, but the outing didn't move on. "
            '$_offline',
      );
      // Ask the people picked to accept the shared dishes.
      final saved = tryById(id);
      if (saved != null &&
          shared.keys.any((d) => saved.waitingToShare(uid, d).isNotEmpty)) {
        _notify('shareRequested', id);
      }
    });
  }

  /// The current user accepts (or declines) sharing [adder]'s dish
  /// [dishId] (#shared-with). Only after accepting do they pay part of it.
  void answerShare(
    String id,
    String adder,
    String dishId, {
    required bool accept,
  }) {
    final changed = _update(id, (o) {
      final me = o.currentUserId;
      return o.copyWith(
        shareReplies: {
          ...o.shareReplies,
          me: {...?o.shareReplies[me], Outing.shareKey(adder, dishId): accept},
        },
      );
    });
    if (!changed || _api == null) return;
    _write(id, "Couldn't save your answer. $_offline", (api, uid) async {
      await api.update(
        OutingWrites.answerShare(id, uid, adder, dishId, accept: accept),
      );
      _notify('shareAnswered', id, to: [adder]);
    });
  }

  /// Organizer only: closes the order step once everyone going has
  /// ordered, without waiting for friends who haven't answered the invite.
  /// Live it is also the way to retry when moving on failed.
  void closeOrders(String id) {
    bool ready(Outing o) =>
        o.isOrganizer &&
        o.status == OutingStatus.order &&
        o.goingIds.every(o.hasConfirmedOrder);
    if (_api == null) {
      _update(
        id,
        (o) => ready(o) ? _enterStage(o, o.nextStage(OutingStage.order)) : o,
      );
      return;
    }
    final o = tryById(id);
    if (o == null || !ready(o)) return;
    _write(
      id,
      "Couldn't close the orders. $_offline",
      (api, uid) => _advanceIfComplete(
        api,
        uid,
        id,
        OutingStatus.order,
        (o) => o.goingIds.every(o.hasConfirmedOrder),
      ),
    );
  }

  /// Demo only: the current user pays their deposit in memory; the
  /// organizer then confirms the booking.
  ///
  /// Live, deposits are paid online through the backend
  /// (`PaymentsProvider.payDeposit`), which also moves the outing on after
  /// the last one. The database rules don't let the app write
  /// `depositsPaid` itself, so this does nothing live.
  void payMyDeposit(String id) {
    if (_api != null) return;
    _update(id, (o) {
      final me = o.currentUserId;
      // Only once the venue has accepted (#20): never while it is waiting.
      if (o.status != OutingStatus.deposits || o.hasPaidDeposit(me)) return o;
      return o.copyWith(depositsPaid: {...o.depositsPaid, me});
    });
  }

  /// The current user sent their deposit (or full share) by InstaPay
  /// (change #29). It shows "InstaPay pending" until the venue confirms it
  /// ([confirmDeposit]). Only while deposits are open.
  void sendDepositByInstapay(String id) {
    final changed = _update(id, (o) {
      final me = o.currentUserId;
      if (o.status != OutingStatus.deposits ||
          o.hasPaidDeposit(me) ||
          o.depositsPending.contains(me)) {
        return o;
      }
      return o.copyWith(depositsPending: {...o.depositsPending, me});
    });
    if (!changed) return;
    _write(id, "Couldn't save that you paid by InstaPay. $_offline", (
      api,
      uid,
    ) async {
      await api.update(OutingWrites.depositByInstapay(id, uid));
      // The venue manager confirms it, so they hear about it.
      _notify('cashPending', id);
    });
  }

  /// Venue only: the InstaPay deposit from [memberId] never arrived (or was
  /// sent by mistake). It is no longer pending, so they can pay again.
  void rejectDeposit(String id, String memberId) {
    final changed = _update(
      id,
      (o) => o.hasPendingDeposit(memberId)
          ? o.copyWith(
              depositsPending: {...o.depositsPending}..remove(memberId),
            )
          : o,
    );
    if (!changed) return;
    _write(
      id,
      "Couldn't save that the InstaPay deposit didn't arrive. $_offline",
      (api, _) => api.update(OutingWrites.rejectDeposit(id, memberId)),
    );
  }

  /// Venue only: the InstaPay deposit from [memberId] has arrived, so it
  /// counts as paid. After the last one the outing is booked (live: write,
  /// re-read, then move on, like the last card deposit on the backend).
  Future<void> confirmDeposit(String id, String memberId) async {
    bool done(Outing o) => o.awaitedIds.every(o.hasPaidDeposit);
    final changed = _update(id, (o) {
      if (o.status != OutingStatus.deposits || !o.hasPendingDeposit(memberId)) {
        return o;
      }
      final paid = o.copyWith(
        depositsPaid: {...o.depositsPaid, memberId},
        depositsPending: {...o.depositsPending}..remove(memberId),
      );
      // Demo: booked at once after the last deposit.
      return _api == null && done(paid)
          ? paid.copyWith(status: OutingStatus.confirmed)
          : paid;
    });
    if (!changed) return;
    await _write(id, "Couldn't confirm the InstaPay deposit. $_offline", (
      api,
      uid,
    ) async {
      await api.update(OutingWrites.confirmDeposit(id, memberId));
      await _advanceOrReport(api, uid, id, OutingStatus.deposits, done);
    });
  }

  // ---- The booking handshake ----

  /// The venue accepts a booking that is waiting for it, optionally with a
  /// table (e.g. "table 7"). The outing moves on to the deposits (a fixed
  /// deposit, or everyone's whole pre-order share at a venue that takes
  /// full payment), or straight to booked when the venue takes nothing
  /// before: nobody pays before this.
  ///
  /// Completes with true when it is saved. Live, the change shows only
  /// once the database has it, so the venue knows it really went through;
  /// if it fails, [lastError] says so. In the demo it is at once.
  Future<bool> acceptBooking(String id, {String? tableLabel}) async {
    final table = tableLabel?.trim() ?? '';
    // At a venue that takes full payment, everyone's pre-order share is
    // frozen now: that is what each person pays before the booking (#28).
    Map<String, Money> prepayOf(Outing o) =>
        o.paysInFull ? o.fullPrepayments : const {};
    Outing accept(Outing o) => o.status != OutingStatus.pendingVenue
        ? o
        : o.copyWith(
            status: OutingWrites.acceptedStatus(o.likelyVenue, prepayOf(o)),
            prepay: prepayOf(o),
            tableLabel: table.isEmpty ? null : table,
          );
    if (_api == null) return _update(id, accept);
    final waiting = tryById(id);
    if (waiting?.status != OutingStatus.pendingVenue) return false;
    final saved = await _write(id, "Couldn't accept the booking. $_offline", (
      api,
      uid,
    ) async {
      // The shares to pay before are frozen from the database's orders, not
      // from this phone's copy, which may miss a last-second change. The
      // backend checks that they add up to the orders.
      final fresh = await api.fetch(id, currentUserId: uid) ?? waiting!;
      await api.update(
        OutingWrites.accept(
          id,
          fresh.likelyVenue,
          tableLabel: table,
          prepay: prepayOf(fresh),
        ),
      );
    });
    if (saved && !_disposed) {
      _update(id, accept);
      _notify('bookingAccepted', id);
    }
    return saved;
  }

  /// The venue turns down a booking that is waiting for it. [reason] is
  /// required (the members see it); nothing happens when it is blank.
  ///
  /// Completes with true when it is saved; like [acceptBooking], live it
  /// shows only once the database has it.
  Future<bool> rejectBooking(String id, String reason) async {
    final why = reason.trim();
    if (why.isEmpty) return false;
    Outing reject(Outing o) => o.status != OutingStatus.pendingVenue
        ? o
        : o.copyWith(status: OutingStatus.rejected, rejectReason: why);
    if (_api == null) return _update(id, reject);
    if (tryById(id)?.status != OutingStatus.pendingVenue) return false;
    final saved = await _write(
      id,
      "Couldn't turn the booking down. $_offline",
      (api, _) => api.update(OutingWrites.reject(id, why)),
    );
    if (saved && !_disposed) {
      _update(id, reject);
      _notify('bookingRejected', id);
    }
    return saved;
  }

  /// Organizer only: asks the venue again after it said no (usually after
  /// changing the date). The old reason goes.
  void askAgain(String id) {
    final changed = _update(id, (o) {
      if (!o.isOrganizer || o.status != OutingStatus.rejected) return o;
      return o.copyWith(
        status: OutingStatus.pendingVenue,
        clearRejectReason: true,
      );
    });
    if (changed) {
      _write(id, "Couldn't ask the venue again. $_offline", (api, _) async {
        await api.update(OutingWrites.askAgain(id));
        _notify('bookingRequested', id);
      });
    }
  }

  /// Organizer only: cancels the outing (any time before the bill is
  /// closed). It moves to Past on the Outings tab; there is no undo.
  void cancel(String id) {
    final before = tryById(id)?.status;
    final changed = _update(id, (o) {
      if (!o.isOrganizer || !o.status.canCancel) return o;
      return o.copyWith(status: OutingStatus.cancelled);
    });
    if (changed) {
      _write(id, "Couldn't cancel the outing. $_offline", (api, _) async {
        await api.update(OutingWrites.cancel(id));
        // Once the venue had the request, the friends going and the venue
        // manager hear it (#24).
        if (_atVenue.contains(before)) _notify('cancelled', id);
      });
    }
  }

  /// Organizer only, once everyone going has paid their deposit (the venue
  /// has already accepted): the outing is booked.
  ///
  /// Live: moves the outing on like the last deposit does, without
  /// waiting for friends who haven't answered the invite. It is also the
  /// way to retry when moving on failed after the last deposit. Without
  /// card payments the deposits can still be sent by InstaPay (#29).
  void confirmBooking(String id) {
    bool depositsDone(Outing o) => o.goingIds.every(o.hasPaidDeposit);
    bool ready(Outing o) =>
        o.isOrganizer && o.status == OutingStatus.deposits && depositsDone(o);
    if (_api == null) {
      _update(
        id,
        (o) => ready(o) ? o.copyWith(status: OutingStatus.confirmed) : o,
      );
      return;
    }
    final o = tryById(id);
    if (o == null || !ready(o)) return;
    _write(
      id,
      "Couldn't send the booking. $_offline",
      (api, uid) =>
          _advanceIfComplete(api, uid, id, OutingStatus.deposits, depositsDone),
    );
  }

  /// Organizer only, once the outing is booked (`confirmed`) and something
  /// has been ordered: closes the bill. The split as it is now is saved as
  /// the outing's `closedBill`, together with the status `billClosed`, in
  /// one write; from then on everyone pays the share in that snapshot.
  /// Live, if the write fails the outing is read again and [lastError] says
  /// so.
  Future<void> closeBill(String id) async {
    final o = tryById(id);
    if (o == null ||
        !o.isOrganizer ||
        o.status != OutingStatus.confirmed ||
        o.items.isEmpty) {
      return;
    }
    final bill = ClosedBill.fromSplit(
      splitBill(o.bill),
      closedAt: DateTime.now().toUtc(),
    );
    _update(
      id,
      (o) => o.copyWith(status: OutingStatus.billClosed, closedBill: bill),
    );
    final saved = await _write(
      id,
      "Couldn't close the bill. $_offline",
      (api, _) => api.update(OutingWrites.closeBill(id, bill)),
    );
    if (saved) _notify('billClosed', id);
  }

  /// True when shares can be paid (and cash confirmed) for [o]. Demo:
  /// always. Live: only once the bill is closed (`billClosed`), because the
  /// payments are saved from phase 4 on (until then nothing would be
  /// written and the next update would undo them).
  bool paymentsOpen(Outing o) =>
      _api == null || o.status == OutingStatus.billClosed;

  /// The current user paid their share (online, demo only), or chose to pay
  /// cash. Nothing happens while payments aren't open ([paymentsOpen]).
  /// Live, choosing cash is saved; online payments go through the backend.
  void setMyPayment(String id, PaymentStatus status) {
    final changed = _update(id, (o) {
      if (!paymentsOpen(o)) return o;
      if (o.statusOf(o.currentUserId) != PaymentStatus.notPaid) return o;
      return o.copyWith(
        paymentStatuses: {...o.paymentStatuses, o.currentUserId: status},
      );
    });
    if (!changed) return;
    if (_api == null) {
      settle(id);
    } else if (status.isPending) {
      final instapay = status == PaymentStatus.instapayPending;
      final what = instapay ? 'you paid by InstaPay' : "you're paying cash";
      _write(id, "Couldn't save that $what. $_offline", (api, uid) async {
        await api.update(OutingWrites.chooseCash(id, uid, instapay: instapay));
        _notify('cashPending', id);
      });
    }
  }

  // ---- Card payments (live): the backend writes them after Paymob's
  // webhook, and the live stream shows them (PaymentsProvider waits). ----

  /// Reads the outing [id] again (after the backend refused a payment, so
  /// the new share or status shows).
  Future<void> refresh(String id) async {
    final api = _api;
    final uid = _session?.uid;
    if (api == null || uid == null) return;
    await _reread(api, uid, id);
    if (!_disposed) notifyListeners();
  }

  /// Venue only: the cash (or the InstaPay transfer)
  /// from [memberId] has been received. Nothing happens while payments
  /// aren't open ([paymentsOpen]).
  ///
  /// When that was the last share, the outing is settled. Live: write,
  /// re-read (others may have paid online meanwhile), then settle.
  Future<void> confirmCash(String id, String memberId) async {
    final before = tryById(id)?.statusOf(memberId);
    final instapay = before == PaymentStatus.instapayPending;
    final changed = _update(id, (o) {
      if (!paymentsOpen(o)) return o;
      final status = o.statusOf(memberId);
      if (!status.isPending) return o;
      return o.copyWith(
        paymentStatuses: {...o.paymentStatuses, memberId: status.confirmed},
      );
    });
    if (!changed) return;
    if (_api == null) return settle(id);
    Outing? fresh;
    final saved = await _write(id, "Couldn't confirm the cash. $_offline", (
      api,
      uid,
    ) async {
      await api.update(
        OutingWrites.confirmCash(id, memberId, instapay: instapay),
      );
      _notify('cashConfirmed', id, to: [memberId]);
      try {
        fresh = await api.fetch(id, currentUserId: uid);
      } on Exception {
        fresh = null; // The cash is saved; "Mark as settled" can follow.
      }
    });
    final read = fresh;
    if (!saved || read == null || _disposed) return;
    // Payments only move forward, so the database's are the newest.
    _update(id, (o) => o.copyWith(paymentStatuses: read.paymentStatuses));
    await settle(id);
  }

  /// Venue only: moves a
  /// closed bill that everyone has paid to `settled`. Shown at once; live,
  /// if the write fails the outing is read again and [lastError] says so.
  /// [confirmCash] calls it after the last cash payment; the "Mark as
  /// settled" button calls it when that failed.
  Future<void> settle(String id) async {
    final changed = _update(id, (o) {
      if (o.status != OutingStatus.billClosed || !o.everyonePaid) return o;
      return o.copyWith(status: OutingStatus.settled, isLive: false);
    });
    if (!changed || _api == null) return;
    final saved = await _write(
      id,
      "Couldn't mark the bill as settled. $_offline",
      (api, _) => api.update(OutingWrites.settle(id)),
    );
    if (saved) _notify('settled', id);
  }

  /// Venue only: marks one order line ([Outing.lineKey]) as served, or
  /// takes it back. Nothing changes once the bill is closed. Shown at once;
  /// live, if the write fails the outing is read again and [lastError] says
  /// so.
  void markServed(String id, String lineKey, bool served) {
    final changed = _update(id, (o) {
      // After the bill is closed the kitchen list is read-only (#40).
      if (o.closedBill != null) return o;
      if (o.served.contains(lineKey) == served) return o;
      return o.copyWith(
        served: served
            ? {...o.served, lineKey}
            : {...o.served}.difference({lineKey}),
      );
    });
    if (changed) {
      _write(
        id,
        "Couldn't save what was served. $_offline",
        (api, _) => api.update(OutingWrites.markServed(id, lineKey, served)),
      );
    }
  }

  /// Demo only: moves [o] into [stage] and fills in the friends' fake
  /// replies for it. There is no venue to answer, so the booking request is
  /// accepted at once.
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
          status: OutingStatus.order,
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
      case OutingStage.request:
        // No real venue to answer in the demo: it accepts at once.
        final prepay = o.paysInFull ? o.fullPrepayments : <String, Money>{};
        return OutingWrites.acceptedStatus(o.likelyVenue, prepay) ==
                OutingStatus.deposits
            ? _enterStage(o.copyWith(prepay: prepay), OutingStage.deposits)
            : o.copyWith(status: OutingStatus.confirmed, prepay: prepay);
      case OutingStage.deposits:
        return o.copyWith(
          status: OutingStatus.deposits,
          depositsPaid: {...o.depositsPaid, for (final f in friends) f.id},
        );
      case OutingStage.vote:
        return o.copyWith(status: OutingStatus.vote);
      case OutingStage.booked:
        return o.copyWith(status: OutingStatus.confirmed);
      case OutingStage.bill:
        return o.copyWith(status: OutingStatus.billClosed);
    }
  }

  /// The order lines as they are saved: no zeros, at most
  /// `Outing.maxQuantity` of a dish (see `OutingWrites.confirmOrder`).
  static Map<String, int> _withoutZeros(Map<String, int> lines) => {
    for (final e in lines.entries)
      if (e.value > 0)
        e.key: e.value > Outing.maxQuantity ? Outing.maxQuantity : e.value,
  };

  @override
  void dispose() {
    _disposed = true;
    _stopLive();
    super.dispose();
  }
}

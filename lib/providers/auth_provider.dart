import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import '../models/session.dart';
import '../models/venue.dart';
import '../services/auth_api.dart';
import '../services/db_api.dart';
import '../services/services.dart';
import '../services/users_api.dart';
import 'user_provider.dart' show Clock;

/// Writes a new account's profile (`users/{uid}` and its friend code).
/// The session already carries the uid, email and role.
typedef CreateProfile = Future<void> Function(Session session, String name);

/// Who is signed in, kept across restarts, with a fresh ID token.
///
/// - The session is saved as JSON in SharedPreferences (key [prefsKey]).
/// - The ID token lasts one hour. It is refreshed 5 minutes before it
///   expires (a [Timer]), when the app comes back to the front, and once
///   when the database answers 401. Every new token goes to
///   [Services.setToken]. A refresh does not notify listeners: the uid is
///   the same, so nothing needs to rebuild.
/// - A refresh that Firebase rejects (e.g. `INVALID_REFRESH_TOKEN`) signs
///   out. **No connection never signs out**: the session stays and the next
///   call tries again.
///
/// In demo mode (no Firebase set up) the user is always signed in as
/// Youssef and nothing is saved.
class AuthProvider extends ChangeNotifier {
  AuthProvider(
    this.services, {
    this.clock = const Clock(),
    CreateProfile? createProfile,
  }) : createProfile = createProfile ?? services.users?.createProfile,
       _session = services.isDemo ? _demoSession(clock) : null {
    if (!isDemo) services.db?.onUnauthorized = _onUnauthorized;
  }

  /// Signed in as Youssef, with no Firebase behind it.
  AuthProvider.demo({Clock clock = const Clock()})
    : this(const Services.demo(), clock: clock);

  final Services services;
  final Clock clock;

  /// Writes the profile on sign-up: by default
  /// [UsersApi.createProfile] (`users/{uid}` + `friendCodes/{code}` in one
  /// PATCH). Null without a users service; then nothing is written.
  final CreateProfile? createProfile;

  /// Where the session JSON is saved.
  static const prefsKey = 'session';

  /// Refresh this long before the ID token expires.
  static const refreshMargin = Duration(minutes: 5);

  Session? _session;
  bool _needsProfile = false;
  Future<bool>? _refreshing;
  Timer? _timer;

  bool get isDemo => services.isDemo;
  Session? get session => _session;
  bool get isSignedIn => _session != null;

  /// True when the account exists but `users/{uid}` does not (the profile
  /// write failed, e.g. offline). Set by [signUp], [signIn] and
  /// [syncProfile] (after a restart). While it is true the route guards
  /// show the form's name and role step, which calls [completeProfile].
  bool get needsProfile => _needsProfile;

  /// A tapped push message that arrived before anyone was signed in. It
  /// opens after sign-in (`openPendingLink` in services/deep_links.dart).
  Map<String, dynamic>? pendingLink;

  /// This phone's push token, once `PushService` saved it at
  /// `users/{uid}/fcmTokens` (live mode with Firebase set up only).
  /// [signOut] deletes it there, so a signed-out phone gets no pushes.
  String? pushToken;

  /// True while a refresh timer is waiting (for tests).
  @visibleForTesting
  bool get hasRefreshTimer => _timer?.isActive ?? false;

  static Session _demoSession(Clock clock) => Session(
    uid: 'youssef',
    email: 'youssef@5rooga.test',
    idToken: '',
    refreshToken: '',
    expiresAt: clock.now().add(const Duration(days: 365)),
  );

  AuthApi get _auth {
    final auth = services.auth;
    if (isDemo || auth == null) {
      throw StateError('Firebase Auth is not set up (demo mode).');
    }
    return auth;
  }

  /// Reads the saved session at startup. If its token expires within
  /// 5 minutes, refreshes it first. Never throws.
  ///
  /// The saved role and venue may be out of date (a profile write that
  /// failed, a claim whose answer was lost, another phone), so main() calls
  /// [syncProfile] right after.
  Future<void> restore() async {
    if (isDemo) return;
    final saved = await _readSaved();
    if (saved == null) return;
    _session = saved;
    services.setToken(saved.idToken);
    if (saved.expiresSoon(clock.now(), margin: refreshMargin)) {
      await refreshIfNeeded();
    } else {
      _scheduleRefresh();
    }
    notifyListeners();
  }

  /// Creates an account, writes its profile and signs in.
  ///
  /// Throws [AuthException] when Firebase refuses (e.g. `EMAIL_EXISTS`).
  /// If only the profile write fails, the user is still signed in and
  /// [needsProfile] is true.
  Future<void> signUp({
    required String name,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    final session = (await _auth.signUp(email, password)).copyWith(role: role);
    _start(session);
    _needsProfile = false;
    final create = createProfile;
    if (create != null) {
      try {
        await create(session, name);
      } on Exception {
        _needsProfile = true;
      }
    }
    await _save();
    notifyListeners();
  }

  /// Signs in, then reads the role and venue from `users/{uid}`.
  ///
  /// Throws [AuthException] (e.g. `INVALID_LOGIN_CREDENTIALS`, or
  /// `NETWORK_ERROR` when the profile could not be read).
  Future<void> signIn({required String email, required String password}) async {
    var session = await _auth.signIn(email, password);
    services.setToken(session.idToken);
    final Object? profile;
    try {
      profile = await services.db?.get('users/${session.uid}');
    } on Exception catch (e) {
      services.setToken(null);
      throw AuthException(
        e is http.ClientException ? AuthException.network : 'UNKNOWN',
      );
    }
    if (profile is Map) session = _withProfile(session, profile);
    _start(session);
    _needsProfile = profile is! Map;
    await _save();
    notifyListeners();
  }

  /// Writes the missing profile after [needsProfile]. Throws when the
  /// read or the write fails.
  ///
  /// It reads `users/{uid}` first: when an earlier write did land (only its
  /// answer was lost), that profile is kept as it is, with its role, venue
  /// and friend code. Writing it again would leave the old friend code
  /// behind, and the rules refuse a different role.
  Future<void> completeProfile({
    required String name,
    required UserRole role,
  }) async {
    final current = _session;
    if (current == null || isDemo) return;
    final existing = await services.db?.get('users/${current.uid}');
    // Signed out (or someone else signed in) while reading: drop it.
    if (_session?.uid != current.uid) return;
    final Session session;
    if (existing is Map) {
      session = _withProfile(current, existing);
    } else {
      session = current.copyWith(role: role);
      await createProfile?.call(session, name);
      if (_session?.uid != current.uid) return;
    }
    _session = session;
    _needsProfile = false;
    await _save();
    notifyListeners();
  }

  /// Reads `users/{uid}` again and brings the session in line with it: the
  /// role and venue come from the profile, and a missing profile sets
  /// [needsProfile]. Notifies only when something changed.
  ///
  /// Called after [restore] and when a venue claim is refused. Never
  /// throws: offline keeps the session as it is.
  Future<void> syncProfile() async {
    final session = _session;
    final db = services.db;
    if (isDemo || session == null || db == null) return;
    final Object? profile;
    try {
      profile = await db.get('users/${session.uid}');
    } on Exception {
      return;
    }
    final current = _session;
    // Signed out (or someone else signed in) while reading: drop it.
    if (current == null || current.uid != session.uid) return;
    if (profile is! Map) {
      if (_needsProfile) return;
      _needsProfile = true;
      notifyListeners();
      return;
    }
    final next = _withProfile(current, profile);
    final changed =
        _needsProfile ||
        next.role != current.role ||
        next.venueId != current.venueId;
    _needsProfile = false;
    if (!changed) return;
    _session = next;
    await _save();
    notifyListeners();
  }

  /// [session] with the role and venue of [profile] (`users/{uid}`). The
  /// profile is the truth, so a venue it doesn't have is dropped too.
  static Session _withProfile(Session session, Map<dynamic, dynamic> profile) {
    final user = AppUser.fromJson(
      session.uid,
      Map<String, dynamic>.from(profile),
    );
    return Session(
      uid: session.uid,
      email: session.email,
      idToken: session.idToken,
      refreshToken: session.refreshToken,
      expiresAt: session.expiresAt,
      role: user.role,
      venueId: user.venueId,
    );
  }

  /// Makes the signed-in manager the manager of the listed venue
  /// [venueId] (one PATCH: `venueManagers/{venueId}` and
  /// `users/{uid}/venueId`), then keeps the venue in the session.
  ///
  /// Returns true when this claim was saved, and false when the rules
  /// refused it because the account already runs a venue (an earlier claim
  /// landed but its answer was lost, or another phone claimed one): the
  /// session then has that venue instead. Throws when the write fails
  /// otherwise, e.g. a [DbException] (401) when someone else claimed the
  /// venue first. Does nothing in demo mode.
  Future<bool> claimVenue(String venueId) async {
    final session = _session;
    if (session == null || isDemo) return false;
    final saved = await _writeVenue(
      () => services.venues?.claim(session.uid, venueId),
    );
    if (saved) await _linkVenue(session.uid, venueId);
    return saved;
  }

  /// Adds [venue] (a place that isn't listed) with the signed-in manager as
  /// its manager, in one PATCH, then keeps it in the session. Returns and
  /// throws as [claimVenue] does. Does nothing in demo mode.
  Future<bool> createVenue(Venue venue) async {
    final session = _session;
    if (session == null || isDemo) return false;
    final saved = await _writeVenue(
      () => services.venues?.createVenue(session.uid, venue),
    );
    if (saved) await _linkVenue(session.uid, venue.id);
    return saved;
  }

  /// Runs [write] and returns true. When the rules refuse it, reads the
  /// profile again ([syncProfile]): if the account already runs a venue,
  /// the session now has it and this returns false; otherwise the refusal
  /// is thrown.
  Future<bool> _writeVenue(Future<void>? Function() write) async {
    try {
      await write();
      return true;
    } on DbException catch (e) {
      if (e.statusCode != 401 && e.statusCode != 403) rethrow;
      await syncProfile();
      if (_session?.venueId != null) return false;
      rethrow;
    }
  }

  /// The session now carries the manager's [venueId], so the route guards
  /// open the venue's pages (and keep doing so after a restart).
  Future<void> _linkVenue(String uid, String venueId) async {
    final session = _session;
    // Signed out (or someone else signed in) while writing: drop it.
    if (session == null || session.uid != uid) return;
    _session = session.copyWith(venueId: venueId);
    await _save();
    notifyListeners();
  }

  /// Gets a new ID token when the current one expires within 5 minutes
  /// (always, with [force]). Concurrent calls share one request.
  ///
  /// Returns true when the session has a usable token afterwards. Never
  /// throws: a rejected refresh signs out, no connection keeps the session.
  Future<bool> refreshIfNeeded({bool force = false}) {
    final session = _session;
    if (isDemo || session == null) return Future.value(session != null);
    final running = _refreshing;
    if (running != null) return running;
    if (!force && !session.expiresSoon(clock.now(), margin: refreshMargin)) {
      return Future.value(true);
    }
    final future = _refresh(session);
    _refreshing = future;
    return future.whenComplete(() => _refreshing = null);
  }

  Future<bool> _refresh(Session session) async {
    try {
      final tokens = await _auth.refresh(session.refreshToken);
      // Signed out (or someone else signed in) while waiting: drop it.
      if (_session?.uid != session.uid) return false;
      _session = _session!.copyWith(
        idToken: tokens.idToken,
        refreshToken: tokens.refreshToken,
        expiresAt: tokens.expiresAt,
      );
      services.setToken(tokens.idToken);
      _scheduleRefresh();
      await _save();
      return true;
    } on AuthException catch (e) {
      if (e.endsSession) await signOut();
      // Anything else (no connection, too many tries): keep the session.
      return false;
    } on Object {
      // Errors the http client doesn't wrap (e.g. a TLS handshake on a
      // captive-portal Wi-Fi) or an answer we can't read: the same as no
      // connection. This keeps restore() and the timer from throwing.
      return false;
    }
  }

  /// Called by [DbApi] on a 401, before it retries the request once.
  Future<void> _onUnauthorized() async {
    if (!await refreshIfNeeded(force: true)) {
      throw const DbException(401, 'Could not refresh the sign-in');
    }
  }

  /// Signs out: forgets the saved session and the token. In demo mode
  /// nothing changes (the demo always shows Youssef).
  Future<void> signOut() async {
    if (isDemo) return;
    // Delete this phone's push token while the ID token still works: the
    // request (and its URL with the token) is made right here, before the
    // token is cleared below. Known limitation: if this fails (offline),
    // the token stays under the old user, so their pushes still reach this
    // phone until it gets a new token. Opening one is safe: the route
    // guards and the database rules still apply to whoever is signed in.
    final uid = _session?.uid;
    final token = pushToken;
    pushToken = null;
    if (uid != null && token != null) {
      final removal = services.users?.removeFcmToken(uid, token);
      unawaited(
        removal?.catchError(
          (Object e) => debugPrint('Removing the push token failed: $e'),
        ),
      );
    }
    // Everything in memory is cleared before the first await, so a refresh
    // that finishes meanwhile sees no session and neither keeps it nor
    // saves it again.
    _timer?.cancel();
    _timer = null;
    services.setToken(null);
    _session = null;
    _needsProfile = false;
    pendingLink = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(prefsKey);
  }

  void _start(Session session) {
    _session = session;
    services.setToken(session.idToken);
    _scheduleRefresh();
  }

  /// Refreshes 5 minutes before the token expires.
  void _scheduleRefresh() {
    _timer?.cancel();
    _timer = null;
    final session = _session;
    if (session == null) return;
    final due = session.expiresAt
        .subtract(refreshMargin)
        .difference(clock.now());
    if (due <= Duration.zero) return;
    _timer = Timer(due, () => refreshIfNeeded(force: true));
  }

  /// Saves the current session. Does nothing when it changed (e.g. signed
  /// out) while waiting for SharedPreferences.
  Future<void> _save() async {
    final session = _session;
    if (session == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!identical(_session, session)) return;
    await prefs.setString(prefsKey, jsonEncode(session.toJson()));
  }

  /// The saved session, or null (a broken entry is removed).
  Future<Session?> _readSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(prefsKey);
    if (text == null) return null;
    try {
      return Session.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } on Object {
      await prefs.remove(prefsKey);
      return null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (services.db?.onUnauthorized == _onUnauthorized) {
      services.db?.onUnauthorized = null;
    }
    super.dispose();
  }
}

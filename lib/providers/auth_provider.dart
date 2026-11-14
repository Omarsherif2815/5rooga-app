import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import '../models/session.dart';
import '../services/auth_api.dart';
import '../services/db_api.dart';
import '../services/services.dart';
import '../services/users_api.dart';
import 'user_provider.dart' show Clock;

/// Writes a new account's profile (`users/{uid}` and its username).
/// The session already carries the uid, email and role.
typedef CreateProfile = Future<void> Function(
  Session session,
  String name,
  String username,
);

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
  /// [UsersApi.createProfile] (`users/{uid}` + `usernames/{username}` in
  /// one PATCH). Null without a users service; then nothing is written.
  final CreateProfile? createProfile;

  /// Where the session JSON is saved.
  static const prefsKey = 'session';

  /// Refresh this long before the ID token expires.
  static const refreshMargin = Duration(minutes: 5);

  Session? _session;
  bool _needsProfile = false;
  bool _needsName = false;
  bool _needsMobile = false;
  Future<bool>? _refreshing;
  Timer? _timer;

  bool get isDemo => services.isDemo;
  Session? get session => _session;
  bool get isSignedIn => _session != null;

  /// True when the account exists but `users/{uid}` does not (the profile
  /// write failed, e.g. offline), or when a member's profile has no
  /// username yet (accounts made before usernames). Set by [signUp],
  /// [signIn] and [syncProfile] (after a restart). While it is true the
  /// route guards show the sign-in page's profile step, which calls
  /// [completeProfile].
  bool get needsProfile => _needsProfile;

  /// True when the profile step must also ask for the name: `users/{uid}`
  /// is missing, not just its username.
  bool get needsName => _needsName;

  /// True for a member whose profile has no valid Egyptian mobile number
  /// yet: a new account, or one made before change #31. While it is true
  /// (and [needsProfile] is not) the route guards show "Complete your
  /// profile" ([Routes.completeProfile]), which calls [saveMobile].
  bool get needsMobile => _needsMobile;

  /// True when [profile] (`users/{uid}`, or null) is a member's without a
  /// valid mobile. A missing profile is the profile step's job first.
  static bool _missingMobile(Object? profile) {
    if (profile is! Map) return true;
    final user = AppUser.fromJson('', Map<String, dynamic>.from(profile));
    return !user.isManager && !user.hasMobile;
  }

  /// True when [profile] (`users/{uid}`, or null) still needs the profile
  /// step: it is missing, or it is a member's without a username.
  static bool _incomplete(Object? profile) {
    if (profile is! Map) return true;
    final user = AppUser.fromJson('', Map<String, dynamic>.from(profile));
    return !user.isManager && user.username == null;
  }

  /// Throws [AuthException.usernameTaken] when someone else has
  /// [username]. (Without a users service there is nothing to check.)
  Future<void> _checkUsername(String username) async {
    final owner = await services.users?.uidOf(username);
    if (owner != null && owner != _session?.uid) {
      throw const AuthException(AuthException.usernameTaken);
    }
  }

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
  /// failed, or the admin changed the account), so main() calls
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

  /// Creates a member account, writes its profile and signs in. (Venue
  /// manager accounts are made by the admin, never in the app.)
  ///
  /// Throws [AuthException] when Firebase refuses (e.g. `EMAIL_EXISTS`).
  /// If only the profile write fails, the user is still signed in and
  /// [needsProfile] is true.
  ///
  /// [username] is checked first, so a taken one throws
  /// [AuthException.usernameTaken] before any account is made.
  Future<void> signUp({
    required String name,
    required String username,
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    try {
      await _checkUsername(username);
    } on http.ClientException {
      throw const AuthException(AuthException.network);
    }
    final session = await auth.signUp(email, password);
    _start(session);
    _needsProfile = false;
    _needsName = false;
    // A new member always completes their profile next (change #31).
    _needsMobile = true;
    final create = createProfile;
    if (create != null) {
      try {
        await create(session, name, username);
      } on Exception {
        // E.g. offline, or someone took the username a moment ago.
        _needsProfile = true;
        _needsName = true;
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
    _needsProfile = _incomplete(profile);
    _needsName = profile is! Map;
    _needsMobile = _missingMobile(profile);
    await _save();
    notifyListeners();
  }

  /// Emails a password reset link (Forgot password?). Throws
  /// [AuthException], e.g. [AuthException.network].
  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordReset(email);

  /// Change password (Profile): checks [current] by signing in with it
  /// again, then sets [newPassword] (`accounts:update`). Firebase signs the
  /// old tokens out, so the new ones are kept in the session (the uid is
  /// the same, so nothing needs to rebuild).
  ///
  /// Throws [AuthException]: [AuthException.wrongPassword] when [current]
  /// is wrong, `WEAK_PASSWORD`, [AuthException.network], ...
  Future<void> changePassword({
    required String current,
    required String newPassword,
  }) async {
    final session = _session;
    if (session == null) throw const AuthException('UNKNOWN');
    final auth = _auth;
    final Session checked;
    try {
      checked = await auth.signIn(session.email, current);
    } on AuthException catch (e) {
      const wrong = {
        'INVALID_LOGIN_CREDENTIALS',
        'INVALID_PASSWORD',
        'EMAIL_NOT_FOUND',
      };
      if (wrong.contains(e.code)) {
        throw const AuthException(AuthException.wrongPassword);
      }
      rethrow;
    }
    final tokens = await auth.changePassword(checked.idToken, newPassword);
    // Signed out (or someone else signed in) while waiting: drop it.
    if (_session?.uid != tokens.uid) return;
    _session = _session!.copyWith(
      idToken: tokens.idToken,
      refreshToken: tokens.refreshToken,
      expiresAt: tokens.expiresAt,
    );
    services.setToken(tokens.idToken);
    _scheduleRefresh();
    await _save();
  }

  /// Writes what [needsProfile] says is missing. Throws when a read or
  /// the write fails, and [AuthException.usernameTaken] when someone else
  /// has [username].
  ///
  /// It reads `users/{uid}` first: when an earlier write did land (only its
  /// answer was lost), that profile is kept as it is, with its role and
  /// venue (the rules refuse a different role); only a missing username is
  /// added. A new profile is always a member's.
  Future<void> completeProfile({
    required String name,
    required String username,
  }) async {
    final current = _session;
    if (current == null || isDemo) return;
    final existing = await services.db?.get('users/${current.uid}');
    // Signed out (or someone else signed in) while reading: drop it.
    if (_session?.uid != current.uid) return;
    final Session session;
    if (existing is Map) {
      session = _withProfile(current, existing);
      if (_incomplete(existing)) {
        await _checkUsername(username);
        await services.users?.claimUsername(current.uid, username);
      }
    } else {
      session = current.copyWith(role: UserRole.member);
      await _checkUsername(username);
      await createProfile?.call(session, name, username);
    }
    if (_session?.uid != current.uid) return;
    _session = session;
    _needsProfile = false;
    _needsName = false;
    _needsMobile = existing is Map
        ? _missingMobile(existing)
        : session.role == UserRole.member;
    await _save();
    notifyListeners();
  }

  /// Saves "Complete your profile" (change #31): the [phone] (an Egyptian
  /// mobile, already checked by the screen) and, when filled in, the
  /// [diet] notes and [favourites]. Then [needsMobile] is false and the
  /// route guards let the member in. Throws when the write fails.
  Future<void> saveMobile({
    required String phone,
    String? diet,
    Set<String> favourites = const {},
  }) async {
    final session = _session;
    if (session == null || isDemo) return;
    await services.users?.saveContact(
      session.uid,
      phone: phone,
      diet: diet,
      favourites: favourites,
    );
    // Signed out (or someone else signed in) while saving: drop it.
    if (_session?.uid != session.uid) return;
    _needsMobile = false;
    notifyListeners();
  }

  /// Reads `users/{uid}` again and brings the session in line with it: the
  /// role and venue come from the profile, and a missing profile sets
  /// [needsProfile]. Notifies only when something changed.
  ///
  /// Called after [restore]. Never throws: offline keeps the session as it
  /// is.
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
    final missingMobile = _missingMobile(profile);
    if (_incomplete(profile)) {
      if (_needsProfile) return;
      _needsProfile = true;
      _needsName = profile is! Map;
      _needsMobile = missingMobile;
      notifyListeners();
      return;
    }
    final next = _withProfile(current, profile! as Map);
    final changed =
        _needsProfile ||
        _needsMobile != missingMobile ||
        next.role != current.role ||
        next.venueId != current.venueId;
    _needsProfile = false;
    _needsName = false;
    _needsMobile = missingMobile;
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
    _needsName = false;
    _needsMobile = false;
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

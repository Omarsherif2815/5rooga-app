import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../services/cloudinary_api.dart';
import '../services/fake_data.dart';
import '../services/users_api.dart';

/// The signed-in user: their profile, points balance and friends.
///
/// Without a [UsersApi] (demo mode and widget tests) it is always Youssef
/// with 240 points and the fake friends. In live mode it follows the
/// session (see [useSession]): it reads `users/{uid}` and `loyalty/{uid}`
/// after sign-in and empties itself after sign-out. With a [CloudinaryApi]
/// as well, the user can set a profile photo ([setPhoto]).
class UserProvider extends ChangeNotifier {
  UserProvider([this._api, this._cloudinary])
    : _user = _api == null ? demoUser : _blank(null),
      _points = _api == null ? demoPoints : 0,
      _friends = _api == null ? FakeData.friends : const [],
      _history = _api == null ? FakeData.pointsHistory : const [];

  /// The demo user (also the fake data's "You").
  static const demoUser = AppUser(
    id: 'youssef',
    name: 'Youssef',
    email: 'youssef@5rooga.test',
    role: UserRole.member,
    friendCode: 'K7P2QX',
  );

  /// The demo points balance, from the reference example.
  static const demoPoints = 240;

  final UsersApi? _api;
  final CloudinaryApi? _cloudinary;
  AppUser _user;
  int _points;
  List<Member> _friends;
  List<PointsEntry> _history;
  var _historyLoading = false;
  String? _historyError;
  Session? _session;
  var _loaded = false;
  var _loading = false;
  String? _loadError;
  var _uploadingPhoto = false;
  var _disposed = false;

  AppUser get user => _user;

  /// The points balance (`loyalty/{uid}`; 0 until the first online payment).
  int get points => _points;

  /// People the user can invite to an outing.
  List<Member> get friends => _friends;

  /// Points earned and used, newest first (`pointsHistory/{uid}`). Live,
  /// it is read when Rewards opens ([loadHistory]).
  List<PointsEntry> get history => _history;

  /// True while [loadHistory] is reading.
  bool get historyLoading => _historyLoading;

  /// Why the last [loadHistory] failed, or null.
  String? get historyError => _historyError;

  bool get loading => _loading;

  /// Why the last [load] failed, or null.
  String? get loadError => _loadError;

  /// True in live mode when Cloudinary is set up (`CLOUDINARY_*` in `.env`).
  bool get photosEnabled => _api != null && _cloudinary != null;

  /// True while [setPhoto] is uploading.
  bool get uploadingPhoto => _uploadingPhoto;

  /// What is shown before the profile has loaded: the session's email and
  /// role, no name yet.
  static AppUser _blank(Session? session) => AppUser(
    id: session?.uid ?? '',
    name: '',
    email: session?.email ?? '',
    role: session?.role ?? UserRole.member,
    venueId: session?.venueId,
  );

  /// Called by the provider tree whenever the `AuthProvider` changes.
  ///
  /// A new user loads, and sign-out empties everything. The same user again
  /// changes nothing, unless their profile hasn't loaded yet (e.g. it was
  /// missing and has just been written). This runs while widgets build, so
  /// the load or clear runs in a microtask, after the build.
  ///
  /// A new user is shown at once as the session describes them (email,
  /// role and venue, no name yet), so the first frame never shows the
  /// previous user, or nobody's venue.
  void useSession(Session? session) {
    if (_api == null) return;
    final uid = session?.uid;
    final sameUser = uid == _session?.uid;
    _session = session;
    if (uid != null && _user.id != uid) {
      // No notify: this runs before the widgets that read it build.
      _user = _blank(session);
    } else {
      _followVenue();
    }
    if (sameUser && (uid == null || _loaded || _loading)) return;
    _loaded = false;
    Future.microtask(uid == null ? _clear : load);
  }

  /// A manager who has just claimed or added a venue: the session has the
  /// new venue before `users/{uid}` is read again, so take it from there.
  /// (This runs during a build, so the notify waits for a microtask.)
  void _followVenue() {
    final next = _withSessionVenue(_user);
    if (identical(next, _user)) return;
    _user = next;
    Future.microtask(() {
      if (!_disposed) notifyListeners();
    });
  }

  /// [user] with the session's venue when [user] has none yet.
  AppUser _withSessionVenue(AppUser user) {
    final venueId = _session?.venueId;
    if (venueId == null || user.venueId != null || user.id != _session?.uid) {
      return user;
    }
    return user.copyWith(venueId: venueId);
  }

  /// Reads the profile, friends and points of the signed-in user. On an
  /// error what is shown stays and [loadError] says why (Home and Profile
  /// show it with Retry, which calls this again).
  Future<void> load() async {
    final api = _api;
    final session = _session;
    if (api == null || session == null || _disposed) return;
    final uid = session.uid;
    if (_user.id != uid) _user = _blank(session);
    _loading = true;
    _loadError = null;
    notifyListeners();
    try {
      final profile = await api.fetch(uid);
      final points = await api.fetchPoints(uid);
      // Signed out (or someone else signed in) while loading: drop it.
      if (_disposed || uid != _session?.uid) return;
      if (profile != null) {
        _user = _withSessionVenue(profile.user);
        _friends = profile.friends;
      }
      _points = points;
      _loaded = profile != null;
    } on Exception catch (e) {
      if (_disposed || uid != _session?.uid) return;
      _loadError = '$e';
    } finally {
      if (!_disposed && uid == _session?.uid) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Reads the points history again (Rewards calls it when it opens and
  /// on Retry). Does nothing in demo mode, which keeps the fake history.
  Future<void> loadHistory() async {
    final api = _api;
    final uid = _session?.uid;
    if (api == null || uid == null || _disposed) return;
    _historyLoading = true;
    _historyError = null;
    notifyListeners();
    try {
      final history = await api.fetchHistory(uid);
      if (_disposed || uid != _session?.uid) return;
      _history = history;
    } on Exception catch (e) {
      if (_disposed || uid != _session?.uid) return;
      _historyError = '$e';
    } finally {
      if (!_disposed && uid == _session?.uid) {
        _historyLoading = false;
        notifyListeners();
      }
    }
  }

  /// Uploads the picture at [path] to Cloudinary, saves its address at
  /// `users/{uid}/photoUrl` and shows it.
  ///
  /// Throws when the upload or the save fails (the screen says why); the
  /// old photo then stays. Does nothing without [photosEnabled].
  Future<void> setPhoto(String path) async {
    final api = _api;
    final cloudinary = _cloudinary;
    final uid = _session?.uid;
    if (api == null || cloudinary == null || uid == null || _disposed) return;
    _uploadingPhoto = true;
    notifyListeners();
    try {
      final url = await cloudinary.upload(
        path,
        folder: CloudinaryApi.profilesFolder,
      );
      await api.setPhotoUrl(uid, url);
      // Signed out (or someone else signed in) meanwhile: drop it.
      if (_disposed || uid != _session?.uid || _user.id != uid) return;
      _user = _user.copyWith(photoUrl: url);
    } finally {
      if (!_disposed) {
        _uploadingPhoto = false;
        notifyListeners();
      }
    }
  }

  /// Changes the display name to [name] (trimmed). Live, it is saved at
  /// `users/{uid}/name` first and throws when that fails (the old name then
  /// stays); in demo mode it only changes in memory.
  Future<void> setName(String name) async {
    final trimmed = name.trim();
    final api = _api;
    if (api == null) {
      _user = _user.copyWith(name: trimmed);
      notifyListeners();
      return;
    }
    final uid = _session?.uid;
    if (uid == null || _disposed) return;
    await api.setName(uid, trimmed);
    // Signed out (or someone else signed in) meanwhile: drop it.
    if (_disposed || uid != _session?.uid || _user.id != uid) return;
    _user = _user.copyWith(name: trimmed);
    notifyListeners();
  }

  void _clear() {
    if (_disposed || _session != null) return;
    _user = _blank(null);
    _points = 0;
    _friends = const [];
    _history = const [];
    _historyError = null;
    _loaded = false;
    _loading = false;
    _loadError = null;
    notifyListeners();
  }

  /// Adds the person whose friend code is [text] to the friend list
  /// (`users/{me}/friends/{uid}`), so they can be invited to outings.
  /// Friends are one-way: they don't get the user back until they add the
  /// user's code too.
  ///
  /// Returns the friend. Someone who is already a friend is returned as is,
  /// with nothing written. Throws a [FriendCodeException] (with the text to
  /// show) for a code that can't be added; a failed request throws as it
  /// came (e.g. `ClientException` offline). In demo mode no code belongs to
  /// anyone, so only the error texts can be seen.
  Future<Member> addFriend(String text) async {
    final code = UsersApi.normalizeCode(text);
    if (code == null) throw const FriendCodeException.badFormat();
    if (code == _user.friendCode) throw const FriendCodeException.own();
    final api = _api;
    final uid = _session?.uid;
    if (api == null || uid == null) throw const FriendCodeException.notFound();

    final owner = await api.lookupCode(code);
    if (owner == null) throw const FriendCodeException.notFound();
    if (owner.uid == uid) throw const FriendCodeException.own();
    for (final f in _friends) {
      if (f.id == owner.uid) return f;
    }
    final name = AppUser(
      id: owner.uid,
      name: owner.name,
      role: UserRole.member,
    ).firstName;
    final shown = name.isEmpty ? 'Friend' : name;
    await api.addFriend(uid, owner.uid, shown);
    // Signed out (or someone else signed in) meanwhile: drop it.
    if (_disposed || uid != _session?.uid) {
      return Member(id: owner.uid, name: shown, colorIndex: 1);
    }
    _friends = UsersApi.sortFriends([
      for (final f in _friends) (id: f.id, name: f.name),
      (id: owner.uid, name: shown),
    ]);
    notifyListeners();
    return _friends.firstWhere((f) => f.id == owner.uid);
  }

  /// After an online payment: take off the points used, add the ones earned.
  /// (Live, the backend changes `loyalty/{uid}` and answers with the new
  /// balance; see [setPoints].)
  void applyPoints({required int used, required int earned}) {
    _points = _points - used + earned;
    notifyListeners();
  }

  /// The points balance the backend answered with after a payment.
  void setPoints(int balance) {
    if (_points == balance) return;
    _points = balance;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Why [UserProvider.addFriend] couldn't add a friend code; [message] is
/// the text shown under the code field.
class FriendCodeException implements Exception {
  const FriendCodeException(this.message);

  const FriendCodeException.notFound() : message = 'No one has that code';
  const FriendCodeException.own() : message = "That's your own code";
  const FriendCodeException.badFormat()
    : message = 'A friend code has 6 letters and numbers, like H4TR9B';

  final String message;

  @override
  String toString() => message;
}

/// The current time. Tests replace it so the greeting is predictable.
class Clock {
  const Clock();

  DateTime now() => DateTime.now();
}

/// A clock stuck at one time, for tests.
class FixedClock extends Clock {
  const FixedClock(this.time);

  final DateTime time;

  @override
  DateTime now() => time;
}

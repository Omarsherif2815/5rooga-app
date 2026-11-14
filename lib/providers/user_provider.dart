import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../services/backend_api.dart';
import '../services/cloudinary_api.dart';
import '../services/fake_data.dart';
import '../services/users_api.dart';

/// The signed-in user: their profile, points balance, friends and the
/// friend requests sent to them.
///
/// Without a [UsersApi] (demo mode and widget tests) it is always Youssef
/// with 240 points and the fake friends (whose usernames are their names in
/// lowercase, e.g. "sara"). In live mode it follows the
/// session (see [useSession]): it reads `users/{uid}` and `loyalty/{uid}`
/// after sign-in and empties itself after sign-out. With a [CloudinaryApi]
/// as well, the user can set a profile photo ([setPhoto]).
class UserProvider extends ChangeNotifier {
  UserProvider([this._api, this._cloudinary, this._backend])
    : _user = _api == null ? demoUser : _blank(null),
      _points = _api == null ? demoPoints : 0,
      _friends = _api == null ? FakeData.friends : const [],
      _history = _api == null ? FakeData.pointsHistory : const [];

  /// The demo user (also the fake data's "You").
  static final demoUser = AppUser(
    id: 'youssef',
    name: 'Youssef',
    email: 'youssef@5rooga.test',
    role: UserRole.member,
    username: 'youssef',
    phone: '01012345678',
    createdAt: DateTime(2026, 9),
  );

  /// The demo points balance, from the reference example.
  static const demoPoints = 240;

  final UsersApi? _api;
  final CloudinaryApi? _cloudinary;

  /// Sends and accepts friend requests (they write someone else's data).
  final BackendApi? _backend;
  AppUser _user;
  int _points;
  List<Member> _friends;
  List<FriendRequest> _requests = const [];
  List<BlockedUser> _blocked = const [];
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

  /// Friend requests waiting for the user's answer, oldest first
  /// (`friendRequests/{uid}`; none in demo mode).
  List<FriendRequest> get requests => _requests;

  /// People the user blocked (`users/{uid}/blocked`), read by
  /// [refreshFriends]; they can't find or invite the user.
  List<BlockedUser> get blocked => _blocked;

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
  /// missing and has just been written) or has no username yet (the
  /// profile step may have just added it). This runs while widgets build, so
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
    if (sameUser && (uid == null || _loading)) return;
    if (sameUser && _loaded && !_missingUsername) return;
    _loaded = false;
    Future.microtask(uid == null ? _clear : load);
  }

  /// True for a member whose profile has no username yet (an account made
  /// before usernames). The sign-in page's profile step adds one, so the
  /// next session change reads the profile again to show it (change #23).
  bool get _missingUsername => !_user.isManager && _user.username == null;

  /// A manager whose session already has their venue (read at sign-in)
  /// before `users/{uid}` is read here, so take it from there.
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
      final requests = await api.fetchRequests(uid);
      // Signed out (or someone else signed in) while loading: drop it.
      if (_disposed || uid != _session?.uid) return;
      if (profile != null) {
        _user = _withSessionVenue(profile.user);
        _friends = profile.friends;
        _publish(api, _user);
      }
      _points = points;
      _requests = requests;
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
      _publish(api, _user);
    } finally {
      if (!_disposed) {
        _uploadingPhoto = false;
        notifyListeners();
      }
    }
  }

  /// Saves the Edit profile fields (text is trimmed; an empty field is
  /// cleared). Live, they are saved at `users/{uid}` first and this throws
  /// when that fails (the old profile then stays); in demo mode they only
  /// change in memory.
  Future<void> saveDetails({
    required String name,
    String phone = '',
    String bio = '',
    String diet = '',
    Set<String> favourites = const {},
  }) async {
    String? orNull(String text) => text.trim().isEmpty ? null : text.trim();
    final next = _user.withDetails(
      name: name.trim(),
      phone: orNull(phone),
      bio: orNull(bio),
      diet: orNull(diet),
      favourites: favourites,
    );
    final api = _api;
    if (api != null) {
      final uid = _session?.uid;
      if (uid == null || _disposed || _user.id != uid) return;
      await api.saveDetails(next);
      // Signed out (or someone else signed in) meanwhile: drop it.
      if (_disposed || uid != _session?.uid || _user.id != uid) return;
      _publish(api, next);
    }
    _user = next;
    notifyListeners();
  }

  void _clear() {
    if (_disposed || _session != null) return;
    _user = _blank(null);
    _points = 0;
    _friends = const [];
    _requests = const [];
    _blocked = const [];
    _history = const [];
    _historyError = null;
    _loaded = false;
    _loading = false;
    _loadError = null;
    notifyListeners();
  }

  /// Keeps a member's entry in the people list up to date, so friend
  /// search finds them (also gives accounts made before the list one).
  /// Managers aren't listed. A failure is ignored: it's tried again on the
  /// next sign-in.
  void _publish(UsersApi api, AppUser user) {
    if (user.isManager || (user.username ?? '').isEmpty) return;
    api.publish(user).catchError((Object e) {
      debugPrint('Updating the people list failed: $e');
    });
  }

  /// People whose username or name contains [text] ("@sa" and "sa" both
  /// work), each with how they stand with the user. Someone who blocked
  /// the user doesn't show up (change #11).
  ///
  /// Throws a [FriendException] for fewer than 2 letters; a failed request
  /// throws as it came (e.g. `ClientException` offline). In demo mode the
  /// fake friends and the user are searched.
  Future<List<({FoundUser user, FriendStatus status})>> searchPeople(
    String text,
  ) async {
    final query = UsersApi.cleanUsername(text);
    if (query.length < 2) {
      throw const FriendException('Type at least 2 letters.');
    }
    final api = _api;
    final me = _session?.uid;
    if (api == null || me == null) return _searchDemo(query);

    final found = await api.searchPeople(query);
    final results = await Future.wait([
      for (final person in found) _withStatus(api, me, person),
    ]);
    return [for (final r in results) ?r];
  }

  /// [person] with how they stand with [me]; null when they blocked [me].
  Future<({FoundUser user, FriendStatus status})?> _withStatus(
    UsersApi api,
    String me,
    FoundUser person,
  ) async {
    final uid = person.uid;
    if (uid == me) return (user: person, status: FriendStatus.you);
    if (await api.hasBlocked(uid, me)) return null;
    final FriendStatus status;
    if (_friends.any((f) => f.id == uid)) {
      status = FriendStatus.friend;
    } else if (_requests.any((r) => r.uid == uid)) {
      // They already asked: accept on Friends, not a second request.
      status = FriendStatus.askedYou;
    } else if (await api.hasRequest(uid, me)) {
      status = FriendStatus.requested;
    } else {
      status = FriendStatus.none;
    }
    return (user: person, status: status);
  }

  List<({FoundUser user, FriendStatus status})> _searchDemo(String query) {
    bool matches(String name, String username) =>
        username.contains(query) || name.toLowerCase().contains(query);
    final me = _user.username ?? '';
    return [
      if (matches(_user.name, me))
        (
          user: (uid: _user.id, name: _user.name, username: me, photoUrl: null),
          status: FriendStatus.you,
        ),
      for (final f in _friends)
        if (matches(f.name, f.name.toLowerCase()))
          (
            user: (
              uid: f.id,
              name: f.name,
              username: f.name.toLowerCase(),
              photoUrl: null,
            ),
            status: FriendStatus.friend,
          ),
    ];
  }

  /// Reads the friends, friend requests and blocked people again (Profile
  /// and Friends do it when they open, so changes since sign-in show).
  /// Errors are ignored: the old lists stay.
  Future<void> refreshFriends() async {
    final api = _api;
    final uid = _session?.uid;
    if (api == null || uid == null || _disposed) return;
    try {
      final profile = await api.fetch(uid);
      final requests = await api.fetchRequests(uid);
      final blocked = await api.fetchBlocked(uid);
      if (_disposed || uid != _session?.uid) return;
      if (profile != null) _friends = profile.friends;
      _requests = requests;
      _blocked = blocked;
      notifyListeners();
    } on Exception {
      return;
    }
  }

  /// Sends a friend request to [uid] through the backend, which tells
  /// them. Throws when it fails. In demo mode there is no one to send to.
  Future<void> sendRequest(String uid) async {
    final backend = _backend;
    if (_api == null || backend == null) {
      throw const FriendException("Friend requests need the server.");
    }
    await backend.sendFriendRequest(uid);
  }

  /// Cancels the request the user sent to [uid].
  Future<void> cancelRequest(String uid) async {
    final me = _session?.uid;
    if (me == null) return;
    await _api?.deleteRequest(uid, me);
  }

  /// Accepts [request]: the backend makes the friendship two-way, then the
  /// person shows in [friends]. Throws when it fails (the request stays).
  Future<void> accept(FriendRequest request) async {
    final backend = _backend;
    final uid = _session?.uid;
    if (backend == null || uid == null) {
      throw const FriendException("Friend requests need the server.");
    }
    await backend.acceptFriendRequest(request.uid);
    // Signed out (or someone else signed in) meanwhile: drop it.
    if (_disposed || uid != _session?.uid) return;
    _requests = [..._requests]..removeWhere((r) => r.uid == request.uid);
    _friends = UsersApi.sortFriends([
      for (final f in _friends)
        if (f.id != request.uid) (id: f.id, name: f.name),
      (id: request.uid, name: _shortName(request.name)),
    ]);
    notifyListeners();
  }

  /// Declines [request]: it is removed, and nobody is told.
  Future<void> decline(FriendRequest request) async {
    final uid = _session?.uid;
    if (uid == null) return;
    await _api?.deleteRequest(uid, request.uid);
    if (_disposed || uid != _session?.uid) return;
    _requests = [..._requests]..removeWhere((r) => r.uid == request.uid);
    notifyListeners();
  }

  /// Ends the friendship with [friend] on both sides (through the backend).
  /// With [block] they are also blocked. In demo mode only the lists here
  /// change. Throws when it fails (nothing changes then).
  Future<void> removeFriend(Member friend, {bool block = false}) async {
    final uid = _session?.uid;
    if (_api != null) {
      final backend = _backend;
      if (backend == null || uid == null) {
        throw const FriendException('Removing friends needs the server.');
      }
      await backend.removeFriend(friend.id, block: block);
      if (_disposed || uid != _session?.uid) return;
    }
    _friends = UsersApi.sortFriends([
      for (final f in _friends)
        if (f.id != friend.id) (id: f.id, name: f.name),
    ]);
    if (block) {
      final username = _api == null ? friend.name.toLowerCase() : '';
      _blocked = [
        ..._blocked,
        (uid: friend.id, name: friend.name, username: username),
      ];
    }
    notifyListeners();
  }

  /// Unblocks [person]: they can find and invite the user again (they are
  /// not a friend again until a new request is accepted).
  Future<void> unblock(BlockedUser person) async {
    final uid = _session?.uid;
    final api = _api;
    if (api != null) {
      if (uid == null) return;
      await api.unblock(uid, person.uid);
      if (_disposed || uid != _session?.uid) return;
    }
    _blocked = [..._blocked]..removeWhere((b) => b.uid == person.uid);
    notifyListeners();
  }

  /// The first name, as friends are shown in outings ("Friend" if none).
  static String _shortName(String name) {
    final first = AppUser(id: '', name: name, role: UserRole.member).firstName;
    return first.isEmpty ? 'Friend' : first;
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

/// How someone found by username stands with the user.
enum FriendStatus { you, friend, requested, askedYou, none }

/// Why a friend action can't be done; [message] is the text to show.
class FriendException implements Exception {
  const FriendException(this.message);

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

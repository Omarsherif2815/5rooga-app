import '../models/json.dart';
import '../models/models.dart';
import 'db_api.dart';

/// A user's profile and friend list, read from `users/{uid}` in one request.
typedef UserProfile = ({AppUser user, List<Member> friends});

/// Someone in the people list (`people/{uid}`): the name, username and
/// photo that friend search shows.
typedef FoundUser = ({
  String uid,
  String name,
  String username,
  String? photoUrl,
});

/// A friend request someone sent the user: `friendRequests/{me}/{uid}`.
typedef FriendRequest = ({String uid, String name, String username});

/// Someone the user blocked: `users/{me}/blocked/{uid}` (change #11).
typedef BlockedUser = ({String uid, String name, String username});

/// Profiles, usernames, friend requests and points: `users/{uid}`,
/// `usernames/{username}`, `people/{uid}` (the public list friend search
/// reads), `friendRequests/{toUid}/{fromUid}` and `loyalty/{uid}`.
///
/// Sending and accepting a friend request go through the backend
/// (`BackendApi`), because they write someone else's data.
class UsersApi {
  UsersApi(this._db, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DbApi _db;
  final DateTime Function() _now;

  /// 3-20 lowercase letters, numbers and `_` (the same as the rules).
  static final usernamePattern = RegExp(r'^[a-z0-9_]{3,20}$');

  /// Why [username] can't be one, or null when it can.
  static String? usernameError(String username) {
    if (username.length < 3) return 'Use at least 3 characters.';
    if (username.length > 20) return 'Use at most 20 characters.';
    if (!usernamePattern.hasMatch(username)) {
      return 'Use only lowercase letters, numbers and _.';
    }
    return null;
  }

  /// [text] as a username: trimmed, without a leading "@", lowercase.
  static String cleanUsername(String text) {
    final t = text.trim().toLowerCase();
    return t.startsWith('@') ? t.substring(1) : t;
  }

  /// Who has [username] (`usernames/{username}`), or null when nobody has.
  /// The rules let anyone read one name (also before sign-up), never the
  /// list.
  Future<String?> uidOf(String username) async {
    final uid = await _db.get('usernames/$username');
    return uid is String && uid.isNotEmpty ? uid : null;
  }

  /// Writes a new account's profile and claims its username in one root
  /// PATCH (see [profilePaths]). The rules refuse a username someone else
  /// already has; that error is thrown as it came.
  Future<AppUser> createProfile(
    Session session,
    String name,
    String username,
  ) async {
    final user = AppUser(
      id: session.uid,
      name: name,
      email: session.email,
      role: session.role,
      username: username,
    );
    await _db.update(profilePaths(user));
    return user;
  }

  /// The root PATCH that creates [user]'s profile and username:
  /// `users/{uid}`, `usernames/{username}: uid` and a member's `people`
  /// entry.
  Map<String, Object?> profilePaths(AppUser user) => {
    'users/${user.id}': {
      ...user.toJson(),
      'createdAt': _now().toUtc().toIso8601String(),
    },
    'usernames/${user.username}': user.id,
    // Managers aren't in friend search (the rules refuse them).
    if (!user.isManager) 'people/${user.id}': personJson(user),
  };

  /// What friend search shows about [user] (`people/{uid}`).
  static Map<String, Object?> personJson(AppUser user) => {
    'name': user.name,
    'username': user.username,
    'photoUrl': user.photoUrl,
  };

  /// Puts [user]'s current name, username and photo in the people list, so
  /// friend search finds them (a null photo is removed).
  Future<void> publish(AppUser user) =>
      _db.patch('people/${user.id}', personJson(user));

  /// Up to [limit] people whose username or name contains [query]
  /// (lowercase, no "@"). Best matches first: the exact username, then
  /// usernames and names that start with it, then the rest by name.
  ///
  /// Reads the whole people list and filters it here: simple, and fine for
  /// the number of users a course project has.
  Future<List<FoundUser>> searchPeople(String query, {int limit = 20}) async {
    final json = jsonMap(await _db.get('people'));
    int rank(FoundUser p) {
      final name = p.name.toLowerCase();
      if (p.username == query) return 0;
      if (p.username.startsWith(query) || name.startsWith(query)) return 1;
      return 2;
    }

    final found =
        [
          for (final e in json.entries)
            if (e.value is Map)
              (
                uid: e.key,
                name: jsonMap(e.value)['name'] as String? ?? '',
                username: jsonMap(e.value)['username'] as String? ?? '',
                photoUrl: jsonMap(e.value)['photoUrl'] as String?,
              ),
        ].where(
          (p) =>
              p.username.contains(query) ||
              p.name.toLowerCase().contains(query),
        );
    final sorted = found.toList()
      ..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        return byRank != 0 ? byRank : a.name.compareTo(b.name);
      });
    return sorted.take(limit).toList();
  }

  /// Gives an older account (made before usernames) its [username].
  Future<void> claimUsername(String uid, String username) =>
      _db.update({'users/$uid/username': username, 'usernames/$username': uid});

  /// The friend requests sent to [uid], oldest first.
  Future<List<FriendRequest>> fetchRequests(String uid) async {
    final json = jsonMap(await _db.get('friendRequests/$uid'));
    final entries = [
      for (final e in json.entries)
        if (e.value is Map) (e.key, jsonMap(e.value)),
    ]..sort((a, b) => '${a.$2['at']}'.compareTo('${b.$2['at']}'));
    return [
      for (final (id, map) in entries)
        (
          uid: id,
          name: map['name'] as String? ?? '',
          username: map['username'] as String? ?? '',
        ),
    ];
  }

  /// True when [fromUid] has a request waiting at [toUid].
  Future<bool> hasRequest(String toUid, String fromUid) async =>
      await _db.get('friendRequests/$toUid/$fromUid') != null;

  /// Removes the request from [fromUid] to [toUid]: the sender cancels it,
  /// or the receiver declines it.
  Future<void> deleteRequest(String toUid, String fromUid) =>
      _db.delete('friendRequests/$toUid/$fromUid');

  /// The people [uid] blocked (`users/{uid}/blocked`), sorted by name.
  Future<List<BlockedUser>> fetchBlocked(String uid) async {
    final json = jsonMap(await _db.get('users/$uid/blocked'));
    return [
      for (final e in json.entries)
        if (e.value is Map)
          (
            uid: e.key,
            name: jsonMap(e.value)['name'] as String? ?? '',
            username: jsonMap(e.value)['username'] as String? ?? '',
          ),
    ]..sort((a, b) => a.name.compareTo(b.name));
  }

  /// True when [uid] blocked [me] (the rules let [me] read only that).
  Future<bool> hasBlocked(String uid, String me) async =>
      await _db.get('users/$uid/blocked/$me') != null;

  /// [uid] unblocks [otherUid] (only their own data, so no backend).
  Future<void> unblock(String uid, String otherUid) =>
      _db.delete('users/$uid/blocked/$otherUid');

  /// The profile at `users/{uid}` with its friends (sorted by name), or
  /// null when the account has no profile yet.
  Future<UserProfile?> fetch(String uid) async {
    final json = await _db.get('users/$uid');
    if (json is! Map) return null;
    final map = jsonMap(json);
    return (
      user: AppUser.fromJson(uid, map),
      friends: sortFriends([
        for (final entry in jsonMap(map['friends']).entries)
          (id: entry.key, name: jsonMap(entry.value)['name'] as String? ?? ''),
      ]),
    );
  }

  /// [friends] sorted by name, as members of a group: colour 0 is the user,
  /// so friends take the next ones, in order.
  static List<Member> sortFriends(
    Iterable<({String id, String name})> friends,
  ) {
    final sorted = [...friends]..sort((a, b) => a.name.compareTo(b.name));
    return [
      for (final (i, f) in sorted.indexed)
        Member(id: f.id, name: f.name, colorIndex: i + 1),
    ];
  }

  /// The points balance at `loyalty/{uid}`; 0 when there is none yet.
  Future<int> fetchPoints(String uid) async {
    final json = jsonMap(await _db.get('loyalty/$uid'));
    return (json['points'] as num?)?.toInt() ?? 0;
  }

  /// The points history at `pointsHistory/{uid}` (written by the backend
  /// after each online payment), newest first; empty when there is none.
  Future<List<PointsEntry>> fetchHistory(String uid) async {
    final json = jsonMap(await _db.get('pointsHistory/$uid'));
    return [
      for (final entry in json.entries)
        if (entry.value is Map)
          PointsEntry.fromJson(entry.key, jsonMap(entry.value)),
    ]..sort((a, b) => b.at.compareTo(a.at));
  }

  /// Saves the profile photo's (Cloudinary `https://`) address.
  Future<void> setPhotoUrl(String uid, String url) =>
      _db.patch('users/$uid', {'photoUrl': url});

  /// Saves the Edit profile fields of [user] at `users/{uid}` in one
  /// PATCH. An empty field is sent as null, which deletes it.
  Future<void> saveDetails(AppUser user) => _db.patch('users/${user.id}', {
    'name': user.name,
    'phone': user.phone,
    'bio': user.bio,
    'diet': user.diet,
    'favourites': user.favourites.isEmpty ? null : idSetToJson(user.favourites),
  });

  /// Saves "Complete your profile" (change #31) at `users/{uid}` in one
  /// PATCH: the mobile, and the dietary notes and favourite places when
  /// they were filled in (empty ones are left as they are).
  Future<void> saveContact(
    String uid, {
    required String phone,
    String? diet,
    Set<String> favourites = const {},
  }) => _db.patch('users/$uid', {
    'phone': phone,
    'diet': ?diet,
    if (favourites.isNotEmpty) 'favourites': idSetToJson(favourites),
  });

  /// The mobile of [uid], a member of the booking [outingId] at [venueId],
  /// for that venue's manager (change #31); null when they have none.
  ///
  /// The manager first writes `venueGuests/{venueId}/{uid}: outingId`. The
  /// rules accept it only when [uid] really is in that outing at the
  /// manager's venue, and only then let the manager read
  /// `users/{uid}/phone`.
  Future<String?> guestPhone({
    required String venueId,
    required String outingId,
    required String uid,
  }) async {
    await _db.put('venueGuests/$venueId/$uid', outingId);
    final phone = await _db.get('users/$uid/phone');
    return phone is String ? phone : null;
  }

  /// Saves this phone's push token at `users/{uid}/fcmTokens/{token}: true`,
  /// so the backend can send it notifications.
  Future<void> saveFcmToken(String uid, String token) =>
      _db.patch('users/$uid/fcmTokens', {token: true});

  /// Forgets this phone's push token (on sign-out).
  Future<void> removeFcmToken(String uid, String token) =>
      _db.delete('users/$uid/fcmTokens/$token');
}

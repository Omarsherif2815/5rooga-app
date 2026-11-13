import 'dart:math';

import '../models/json.dart';
import '../models/models.dart';
import 'db_api.dart';

/// A user's profile and friend list, read from `users/{uid}` in one request.
typedef UserProfile = ({AppUser user, List<Member> friends});

/// Who a friend code belongs to: `friendCodes/{code}`.
typedef FriendCodeOwner = ({String uid, String name});

/// Profiles, friend codes and points: `users/{uid}`, `friendCodes/{code}`
/// and `loyalty/{uid}`.
class UsersApi {
  UsersApi(this._db, {Random? random, DateTime Function()? now})
    : _random = random ?? Random.secure(),
      _now = now ?? DateTime.now;

  final DbApi _db;
  final Random _random;
  final DateTime Function() _now;

  /// The letters a friend code is made of: A-H, J-N, P-Z and 2-9 (no I, O,
  /// 0 or 1, which are easy to mix up).
  static const codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const codeLength = 6;

  /// How many friend codes [createProfile] tries before giving up.
  static const maxCodeTries = 3;

  /// A new random friend code, e.g. "K7P2QX".
  String newFriendCode() => String.fromCharCodes([
    for (var i = 0; i < codeLength; i++)
      codeAlphabet.codeUnitAt(_random.nextInt(codeAlphabet.length)),
  ]);

  /// Writes a new account's profile and its friend code in one root PATCH:
  /// `users/{uid}` and `friendCodes/{code}: {uid, name}`.
  ///
  /// The rules refuse a code someone already has, so on a refusal it tries
  /// again with a new code (at most [maxCodeTries] times). Any other error
  /// (e.g. no connection) is thrown at once.
  Future<AppUser> createProfile(Session session, String name) async {
    for (var attempt = 1; ; attempt++) {
      final user = AppUser(
        id: session.uid,
        name: name,
        email: session.email,
        role: session.role,
        friendCode: newFriendCode(),
      );
      try {
        await _db.update(profilePaths(user));
        return user;
      } on DbException catch (e) {
        final refused = e.statusCode == 401 || e.statusCode == 403;
        if (!refused || attempt >= maxCodeTries) rethrow;
      }
    }
  }

  /// The root PATCH that creates [user]'s profile and friend code.
  Map<String, Object?> profilePaths(AppUser user) => {
    'users/${user.id}': {
      ...user.toJson(),
      'createdAt': _now().toUtc().toIso8601String(),
    },
    'friendCodes/${user.friendCode}': {'uid': user.id, 'name': user.name},
  };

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

  /// [text] as a friend code ("k7p2 qx" → "K7P2QX"), or null when it can't
  /// be one (wrong length or letters that codes never use, like O or 1).
  static String? normalizeCode(String text) {
    final code = text.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    final valid =
        code.length == codeLength &&
        code.split('').every((c) => codeAlphabet.contains(c));
    return valid ? code : null;
  }

  /// Who has the friend [code] (already normalized), or null when no one
  /// has it. Reads `friendCodes/{code}`; the rules allow reading one code
  /// at a time, never the list.
  Future<FriendCodeOwner?> lookupCode(String code) async {
    final json = await _db.get('friendCodes/$code');
    if (json is! Map) return null;
    final map = jsonMap(json);
    final uid = map['uid'];
    if (uid is! String || uid.isEmpty) return null;
    return (uid: uid, name: map['name'] as String? ?? '');
  }

  /// Adds [friendUid] to [uid]'s one-way friend list:
  /// `users/{uid}/friends/{friendUid}: {name}`.
  Future<void> addFriend(String uid, String friendUid, String name) =>
      _db.patch('users/$uid/friends/$friendUid', {'name': name});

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

  /// Saves a new display name at `users/{uid}/name`.
  Future<void> setName(String uid, String name) =>
      _db.patch('users/$uid', {'name': name});

  /// Saves this phone's push token at `users/{uid}/fcmTokens/{token}: true`,
  /// so the backend can send it notifications.
  Future<void> saveFcmToken(String uid, String token) =>
      _db.patch('users/$uid/fcmTokens', {token: true});

  /// Forgets this phone's push token (on sign-out).
  Future<void> removeFcmToken(String uid, String token) =>
      _db.delete('users/$uid/fcmTokens/$token');
}

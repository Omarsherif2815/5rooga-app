import 'app_user.dart';
import 'json.dart';

/// The signed-in person's Firebase Auth tokens, plus what the app needs to
/// pick their home screen (their [role] and, for a manager, their venue).
///
/// Saved as JSON in SharedPreferences so the app stays signed in after a
/// restart. The [idToken] lasts one hour; [refreshToken] gets a new one.
class Session {
  const Session({
    required this.uid,
    required this.email,
    required this.idToken,
    required this.refreshToken,
    required this.expiresAt,
    this.role = UserRole.member,
    this.venueId,
  });

  final String uid;
  final String email;

  /// Sent with every database request as `?auth=<idToken>`.
  final String idToken;
  final String refreshToken;

  /// When [idToken] stops working.
  final DateTime expiresAt;

  final UserRole role;

  /// The venue a manager runs; null for members and for a manager who has
  /// not claimed a venue yet.
  final String? venueId;

  bool get isManager => role == UserRole.venueManager;

  /// True when [idToken] has expired, or will within [margin] of [now].
  bool expiresSoon(DateTime now, {Duration margin = Duration.zero}) =>
      !now.add(margin).isBefore(expiresAt);

  Session copyWith({
    String? idToken,
    String? refreshToken,
    DateTime? expiresAt,
    UserRole? role,
    String? venueId,
  }) => Session(
    uid: uid,
    email: email,
    idToken: idToken ?? this.idToken,
    refreshToken: refreshToken ?? this.refreshToken,
    expiresAt: expiresAt ?? this.expiresAt,
    role: role ?? this.role,
    venueId: venueId ?? this.venueId,
  );

  factory Session.fromJson(Map<String, dynamic> json) => Session(
    uid: json['uid'] as String,
    email: json['email'] as String? ?? '',
    idToken: json['idToken'] as String,
    refreshToken: json['refreshToken'] as String,
    expiresAt: DateTime.fromMillisecondsSinceEpoch(
      (json['expiresAt'] as num).toInt(),
    ),
    role: enumByName(UserRole.values, json['role'], UserRole.member),
    venueId: json['venueId'] as String?,
  );

  /// `expiresAt` is stored as milliseconds since 1970 (UTC).
  Map<String, dynamic> toJson() => {
    'uid': uid,
    'email': email,
    'idToken': idToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.millisecondsSinceEpoch,
    'role': role.name,
    'venueId': ?venueId,
  };
}

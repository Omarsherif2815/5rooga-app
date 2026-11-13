import 'json.dart';
import 'member.dart';

/// What kind of account someone has.
enum UserRole { member, venueManager }

/// A signed-in person, stored at `users/{uid}`.
///
/// The points balance is not here: the backend keeps it at `loyalty/{uid}`
/// (the user can read it but not change it). The friend list
/// (`users/{uid}/friends`) is read by the `UsersApi`.
class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.role,
    this.email = '',
    this.friendCode,
    this.photoUrl,
    this.venueId,
  });

  final String id;

  /// The full name, e.g. "Youssef Adel".
  final String name;
  final String email;
  final UserRole role;

  /// The 6-character code friends type to add this user, e.g. "K7P2QX".
  final String? friendCode;
  final String? photoUrl;

  /// The venue a manager runs; null for members.
  final String? venueId;

  bool get isManager => role == UserRole.venueManager;

  /// The first word of [name], used in greetings ("Good evening, Youssef").
  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  /// This user as a member of an outing they create (first name, the first
  /// person colour). The name is empty until the profile has loaded.
  Member get asMember => Member(id: id, name: firstName, colorIndex: 0);

  /// The same user with a new name, photo or venue (null keeps the old one).
  AppUser copyWith({String? name, String? photoUrl, String? venueId}) =>
      AppUser(
        id: id,
        name: name ?? this.name,
        email: email,
        role: role,
        friendCode: friendCode,
        photoUrl: photoUrl ?? this.photoUrl,
        venueId: venueId ?? this.venueId,
      );

  factory AppUser.fromJson(String id, Map<String, dynamic> json) => AppUser(
    id: id,
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    role: enumByName(UserRole.values, json['role'], UserRole.member),
    friendCode: json['friendCode'] as String?,
    photoUrl: json['photoUrl'] as String?,
    venueId: json['venueId'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'role': role.name,
    'friendCode': ?friendCode,
    'photoUrl': ?photoUrl,
    'venueId': ?venueId,
  };
}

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
    this.username,
    this.photoUrl,
    this.venueId,
    this.phone,
    this.bio,
    this.diet,
    this.favourites = const {},
    this.createdAt,
  });

  final String id;

  /// The full name, e.g. "Youssef Adel".
  final String name;
  final String email;
  final UserRole role;

  /// The unique name friends search for, e.g. "youssef_a" (3-20 lowercase
  /// letters, numbers and `_`). Null for an account made before usernames
  /// (it is asked for one) and for venue managers.
  final String? username;
  final String? photoUrl;

  /// The venue a manager runs; null for members.
  final String? venueId;

  /// The member's mobile number ("01012345678"), asked for after sign-up
  /// and shown to the venues they book, which can call it.
  final String? phone;

  /// One line about them, e.g. "Padel every Friday".
  final String? bio;

  /// Dietary notes, e.g. "Vegetarian, no pork".
  final String? diet;

  /// The kinds of places they like ([VenueKind] names, e.g. "padel"),
  /// stored as `users/{uid}/favourites: {padel: true}`. The backend's AI
  /// venue suggestions read them.
  final Set<String> favourites;

  /// When the account was made (`users/{uid}/createdAt`), shown as
  /// "Member since" on Profile. Null for older or demo accounts. It is
  /// written once by `UsersApi.profilePaths`, so [toJson] leaves it out.
  final DateTime? createdAt;

  bool get isManager => role == UserRole.venueManager;

  /// An Egyptian mobile number: 11 digits starting 010, 011, 012 or 015,
  /// e.g. "01012345678" (the database rules check the same).
  static final mobilePattern = RegExp(r'^01[0125][0-9]{8}$');

  /// [text] without spaces or dashes, so "010 1234 5678" is saved as
  /// "01012345678".
  static String cleanMobile(String text) =>
      text.replaceAll(RegExp(r'[\s-]'), '');

  /// True when [phone] is a valid Egyptian mobile number. A member without
  /// one is asked for it on "Complete your profile" (change #31), so the
  /// venue can call them on the day.
  bool get hasMobile => mobilePattern.hasMatch(phone ?? '');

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
        username: username,
        photoUrl: photoUrl ?? this.photoUrl,
        venueId: venueId ?? this.venueId,
        phone: phone,
        bio: bio,
        diet: diet,
        favourites: favourites,
        createdAt: createdAt,
      );

  /// The same user with the Edit profile fields replaced (null clears one).
  AppUser withDetails({
    required String name,
    String? phone,
    String? bio,
    String? diet,
    Set<String> favourites = const {},
  }) => AppUser(
    id: id,
    name: name,
    email: email,
    role: role,
    username: username,
    photoUrl: photoUrl,
    venueId: venueId,
    phone: phone,
    bio: bio,
    diet: diet,
    favourites: favourites,
    createdAt: createdAt,
  );

  factory AppUser.fromJson(String id, Map<String, dynamic> json) => AppUser(
    id: id,
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    role: enumByName(UserRole.values, json['role'], UserRole.member),
    username: json['username'] as String?,
    photoUrl: json['photoUrl'] as String?,
    venueId: json['venueId'] as String?,
    phone: json['phone'] as String?,
    bio: json['bio'] as String?,
    diet: json['diet'] as String?,
    favourites: idSetFromJson(json['favourites']),
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'role': role.name,
    'username': ?username,
    'photoUrl': ?photoUrl,
    'venueId': ?venueId,
    'phone': ?phone,
    'bio': ?bio,
    'diet': ?diet,
    if (favourites.isNotEmpty) 'favourites': idSetToJson(favourites),
  };
}

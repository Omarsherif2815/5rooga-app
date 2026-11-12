import 'package:flutter/foundation.dart';

/// The signed-in user. Fake data until Firebase Auth is set up.
class CurrentUser {
  const CurrentUser({
    required this.id,
    required this.firstName,
    required this.points,
  });

  final String id;
  final String firstName;
  final int points;

  CurrentUser copyWith({int? points}) =>
      CurrentUser(id: id, firstName: firstName, points: points ?? this.points);
}

/// The signed-in user and their points. Fake until the AuthProvider
/// (phase 1) signs people in for real.
class UserProvider extends ChangeNotifier {
  CurrentUser _user = const CurrentUser(
    id: 'youssef',
    firstName: 'Youssef',
    points: 240,
  );

  CurrentUser get user => _user;

  /// After an online payment: take off the points used, add the ones earned.
  void applyPoints({required int used, required int earned}) {
    _user = _user.copyWith(points: _user.points - used + earned);
    notifyListeners();
  }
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

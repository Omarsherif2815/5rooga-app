import 'package:flutter_riverpod/flutter_riverpod.dart';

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

final currentUserProvider =
    NotifierProvider<CurrentUserController, CurrentUser>(
      CurrentUserController.new,
    );

class CurrentUserController extends Notifier<CurrentUser> {
  @override
  CurrentUser build() =>
      const CurrentUser(id: 'youssef', firstName: 'Youssef', points: 240);

  /// After an online payment: take off the points used, add the ones earned.
  void applyPoints({required int used, required int earned}) {
    state = state.copyWith(points: state.points - used + earned);
  }
}

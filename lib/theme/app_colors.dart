import 'package:flutter/material.dart';

/// Extra colours of the "Ledger" design that ColorScheme has no slot for.
///
/// Read them with `context.appColors` (see app_theme.dart).
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.scaffoldBackground,
    required this.success,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.brassContainer,
    required this.onBrassContainer,
    required this.brassAccent,
    required this.pointsCard,
    required this.onPointsCard,
    required this.pointsCardMuted,
    required this.person1,
    required this.onPerson1,
    required this.person2,
    required this.onPerson2,
    required this.person3,
    required this.onPerson3,
  });

  /// Behind the cards. Also used for the ticket notches.
  final Color scaffoldBackground;

  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;

  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;

  /// Points (the "brass coin").
  final Color brassContainer;
  final Color onBrassContainer;
  final Color brassAccent;

  final Color pointsCard;
  final Color onPointsCard;
  final Color pointsCardMuted;

  final Color person1;
  final Color onPerson1;
  final Color person2;
  final Color onPerson2;
  final Color person3;
  final Color onPerson3;

  static const light = AppColors(
    scaffoldBackground: Color(0xFFF5F7F9),
    success: Color(0xFF1B6E3E),
    successContainer: Color(0xFFD5F0DE),
    onSuccessContainer: Color(0xFF11522C),
    warning: Color(0xFF8A5300),
    warningContainer: Color(0xFFFDEBD3),
    onWarningContainer: Color(0xFF6B4000),
    brassContainer: Color(0xFFFBE7B0),
    onBrassContainer: Color(0xFF3D2C00),
    brassAccent: Color(0xFFFBE7B0),
    pointsCard: Color(0xFF0A5868),
    onPointsCard: Color(0xFFFFFFFF),
    pointsCardMuted: Color(0xFFCDEBF2),
    person1: Color(0xFF0A5868),
    onPerson1: Color(0xFFFFFFFF),
    person2: Color(0xFFE0A43A),
    onPerson2: Color(0xFF121D24),
    person3: Color(0xFF7CC4D2),
    onPerson3: Color(0xFF001F26),
  );

  static const dark = AppColors(
    scaffoldBackground: Color(0xFF0D1418),
    success: Color(0xFF7FD6A0),
    successContainer: Color(0xFF1D4A31),
    onSuccessContainer: Color(0xFFC4F0D3),
    warning: Color(0xFFFFB95C),
    warningContainer: Color(0xFF4A3410),
    onWarningContainer: Color(0xFFFFDDB0),
    brassContainer: Color(0xFF4A3A10),
    onBrassContainer: Color(0xFFFBE7B0),
    brassAccent: Color(0xFFF2C46D),
    pointsCard: Color(0xFF004E5C),
    onPointsCard: Color(0xFFE6F7FA),
    pointsCardMuted: Color(0xFFA8DCE7),
    person1: Color(0xFF84D2E4),
    onPerson1: Color(0xFF00363F),
    person2: Color(0xFFF2C46D),
    onPerson2: Color(0xFF3D2C00),
    person3: Color(0xFF4FA3B4),
    onPerson3: Color(0xFF00242B),
  );

  /// Person colours are given out in order and repeat after 3.
  Color person(int index) => [person1, person2, person3][index % 3];

  /// Text/icon colour to use on top of [person].
  Color onPerson(int index) => [onPerson1, onPerson2, onPerson3][index % 3];

  @override
  AppColors copyWith({
    Color? scaffoldBackground,
    Color? success,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? brassContainer,
    Color? onBrassContainer,
    Color? brassAccent,
    Color? pointsCard,
    Color? onPointsCard,
    Color? pointsCardMuted,
    Color? person1,
    Color? onPerson1,
    Color? person2,
    Color? onPerson2,
    Color? person3,
    Color? onPerson3,
  }) {
    return AppColors(
      scaffoldBackground: scaffoldBackground ?? this.scaffoldBackground,
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      brassContainer: brassContainer ?? this.brassContainer,
      onBrassContainer: onBrassContainer ?? this.onBrassContainer,
      brassAccent: brassAccent ?? this.brassAccent,
      pointsCard: pointsCard ?? this.pointsCard,
      onPointsCard: onPointsCard ?? this.onPointsCard,
      pointsCardMuted: pointsCardMuted ?? this.pointsCardMuted,
      person1: person1 ?? this.person1,
      onPerson1: onPerson1 ?? this.onPerson1,
      person2: person2 ?? this.person2,
      onPerson2: onPerson2 ?? this.onPerson2,
      person3: person3 ?? this.person3,
      onPerson3: onPerson3 ?? this.onPerson3,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      scaffoldBackground: mix(scaffoldBackground, other.scaffoldBackground),
      success: mix(success, other.success),
      successContainer: mix(successContainer, other.successContainer),
      onSuccessContainer: mix(onSuccessContainer, other.onSuccessContainer),
      warning: mix(warning, other.warning),
      warningContainer: mix(warningContainer, other.warningContainer),
      onWarningContainer: mix(onWarningContainer, other.onWarningContainer),
      brassContainer: mix(brassContainer, other.brassContainer),
      onBrassContainer: mix(onBrassContainer, other.onBrassContainer),
      brassAccent: mix(brassAccent, other.brassAccent),
      pointsCard: mix(pointsCard, other.pointsCard),
      onPointsCard: mix(onPointsCard, other.onPointsCard),
      pointsCardMuted: mix(pointsCardMuted, other.pointsCardMuted),
      person1: mix(person1, other.person1),
      onPerson1: mix(onPerson1, other.onPerson1),
      person2: mix(person2, other.person2),
      onPerson2: mix(onPerson2, other.onPerson2),
      person3: mix(person3, other.person3),
      onPerson3: mix(onPerson3, other.onPerson3),
    );
  }
}

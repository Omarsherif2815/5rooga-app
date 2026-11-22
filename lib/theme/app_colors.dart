import 'package:flutter/material.dart';

import 'app_theme.dart';

/// The older colour names used by screens that haven't been redesigned yet.
///
/// The values now come from the "Match Day" design (see app_theme.dart and
/// design/5rooga-design/HANDOFF.md), in a light and a dark version. New code
/// reads `context.matchDay` instead; this extension goes away once every
/// screen has been redesigned.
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
  });

  /// Behind the cards. Also used for the ticket notches.
  final Color scaffoldBackground;

  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;

  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;

  /// Points (amber in the Match Day design).
  final Color brassContainer;
  final Color onBrassContainer;
  final Color brassAccent;

  /// The points card is a scoreboard panel now.
  final Color pointsCard;
  final Color onPointsCard;
  final Color pointsCardMuted;

  static const light = AppColors(
    scaffoldBackground: Color(0xFFF3F1EC),
    success: Color(0xFF2B7A4B),
    successContainer: Color(0xFFE0EFE5),
    onSuccessContainer: Color(0xFF2B7A4B),
    warning: Color(0xFF93590E),
    warningContainer: Color(0xFFF6E7D0),
    onWarningContainer: Color(0xFF93590E),
    brassContainer: Color(0xFFF7EACB),
    onBrassContainer: Color(0xFF8A5B0B),
    brassAccent: Color(0xFFF0B94A),
    pointsCard: Color(0xFF18232F),
    onPointsCard: Color(0xFFF3F1EC),
    pointsCardMuted: Color(0xFFA9B4C0),
  );

  static const dark = AppColors(
    scaffoldBackground: Color(0xFF0E141A),
    success: Color(0xFF79C695),
    successContainer: Color(0xFF173023),
    onSuccessContainer: Color(0xFF79C695),
    warning: Color(0xFFE6A955),
    warningContainer: Color(0xFF36291A),
    onWarningContainer: Color(0xFFE6A955),
    brassContainer: Color(0xFF33291A),
    onBrassContainer: Color(0xFFF0B94A),
    brassAccent: Color(0xFFF0B94A),
    pointsCard: Color(0xFF0A0F14),
    onPointsCard: Color(0xFFEDF0F3),
    pointsCardMuted: Color(0xFF9AA6B2),
  );

  /// Person colours: You, Sara, Omar, Ali, Mariam, then extras for big
  /// groups. They are the same in both themes and repeat after 12.
  Color person(int index) =>
      MatchDayColors.light.people[index % MatchDayColors.light.people.length];

  /// Text on a person colour: always the dark ink, in both themes.
  Color onPerson(int index) => MatchDayColors.ink;

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) =>
      t < .5 || other is! AppColors ? this : other;
}

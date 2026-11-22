// 5rooga — Match Day theme. Drop into lib/theme/app_theme.dart.
// Fonts: add google_fonts (or bundle Barlow + Barlow Condensed) to pubspec.
//
// Copied from design/5rooga-design/flutter/app_theme.dart. Additions for the
// app (marked "App:" below): the person-colour ink, onSurfaceVariant for
// secondary text, a flat app bar, the older AppColors extension for the
// screens not redesigned yet, and the context shortcuts at the end.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

@immutable
class MatchDayColors extends ThemeExtension<MatchDayColors> {
  final Color scoreboard,
      onScoreboard,
      scoreboardMuted,
      flipTile,
      amber,
      amberText,
      amberTint;
  final Color fill, line, muted, paper;
  final Color ok, okTint, warn, warnTint, err, errTint;
  final List<Color>
  people; // You, Sara, Omar, Ali, Mariam, then extras for big groups

  const MatchDayColors({
    required this.scoreboard,
    required this.onScoreboard,
    required this.scoreboardMuted,
    required this.flipTile,
    required this.amber,
    required this.amberText,
    required this.amberTint,
    required this.fill,
    required this.line,
    required this.muted,
    required this.paper,
    required this.ok,
    required this.okTint,
    required this.warn,
    required this.warnTint,
    required this.err,
    required this.errTint,
    required this.people,
  });

  /// App: the dark ink used on person colours, amber and paper, in both
  /// themes.
  static const ink = Color(0xFF15202B);

  static const _people = [
    Color(0xFF79A9E0),
    Color(0xFFE896A8),
    Color(0xFFAE9BE0),
    Color(0xFF93C98B),
    Color(0xFFE7BE84),
    Color(0xFF8FCFCB),
    Color(0xFFD9B4E8),
    Color(0xFFF0A884),
    Color(0xFFB8C77A),
    Color(0xFF9DB4C8),
    Color(0xFFE8C6A0),
    Color(0xFFC7A2A2),
  ];

  static const light = MatchDayColors(
    scoreboard: Color(0xFF18232F),
    onScoreboard: Color(0xFFF3F1EC),
    scoreboardMuted: Color(0xFFA9B4C0),
    flipTile: Color(0xFF0F1820),
    amber: Color(0xFFF0B94A),
    amberText: Color(0xFF8A5B0B),
    amberTint: Color(0xFFF7EACB),
    fill: Color(0xFFEAE7E0),
    line: Color(0xFFDEDAD1),
    muted: Color(0xFF58636E),
    paper: Color(0xFFFFFFFF),
    ok: Color(0xFF2B7A4B),
    okTint: Color(0xFFE0EFE5),
    warn: Color(0xFF93590E),
    warnTint: Color(0xFFF6E7D0),
    err: Color(0xFFA9382D),
    errTint: Color(0xFFF5DFDB),
    people: _people,
  );

  static const dark = MatchDayColors(
    scoreboard: Color(0xFF0A0F14),
    onScoreboard: Color(0xFFEDF0F3),
    scoreboardMuted: Color(0xFF9AA6B2),
    flipTile: Color(0xFF151E27),
    amber: Color(0xFFF0B94A),
    amberText: Color(0xFFF0B94A),
    amberTint: Color(0xFF33291A),
    fill: Color(0xFF1F2A35),
    line: Color(0xFF2A3540),
    muted: Color(0xFFA2AEBA),
    paper: Color(0xFFF2EFE9),
    ok: Color(0xFF79C695),
    okTint: Color(0xFF173023),
    warn: Color(0xFFE6A955),
    warnTint: Color(0xFF36291A),
    err: Color(0xFFEF8D80),
    errTint: Color(0xFF3A2220),
    people: _people,
  );

  @override
  MatchDayColors copyWith() => this;
  @override
  MatchDayColors lerp(ThemeExtension<MatchDayColors>? other, double t) =>
      t < .5 ? this : (other as MatchDayColors);
}

ThemeData buildTheme(Brightness b) {
  final isDark = b == Brightness.dark;
  final scheme = ColorScheme(
    brightness: b,
    primary: isDark ? const Color(0xFF6FC29A) : const Color(0xFF2E6A4F),
    onPrimary: isDark ? const Color(0xFF0B1A12) : Colors.white,
    primaryContainer: isDark
        ? const Color(0xFF193326)
        : const Color(0xFFDCEBE2),
    onPrimaryContainer: isDark
        ? const Color(0xFF93D6B3)
        : const Color(0xFF22533D),
    secondary: isDark ? const Color(0xFF0A0F14) : const Color(0xFF18232F),
    onSecondary: isDark ? const Color(0xFFEDF0F3) : const Color(0xFFF3F1EC),
    tertiary: const Color(0xFFF0B94A),
    onTertiary: const Color(0xFF15202B),
    error: isDark ? const Color(0xFFEF8D80) : const Color(0xFFA9382D),
    onError: isDark ? const Color(0xFF1A0E0C) : Colors.white,
    surface: isDark ? const Color(0xFF0E141A) : const Color(0xFFF3F1EC),
    onSurface: isDark ? const Color(0xFFEDF0F3) : const Color(0xFF15202B),
    // App: secondary text (the design's "mu").
    onSurfaceVariant: isDark
        ? const Color(0xFFA2AEBA)
        : const Color(0xFF58636E),
    surfaceContainerLowest: isDark ? const Color(0xFF161F28) : Colors.white,
    surfaceContainerHigh: isDark
        ? const Color(0xFF1F2A35)
        : const Color(0xFFEAE7E0),
    outline: isDark ? const Color(0xFF7A8794) : const Color(0xFF8C8579),
    outlineVariant: isDark ? const Color(0xFF2A3540) : const Color(0xFFDEDAD1),
    // App: elevation 0 everywhere, so nothing gets a tint.
    surfaceTint: Colors.transparent,
  );

  // App: google_fonts 9 returns its own TextTheme type from barlowTextTheme(),
  // so the Barlow body styles are built on Flutter's TextTheme here (same
  // result as GoogleFonts.barlowTextTheme()).
  final base = Typography.material2021().black;
  TextStyle barlow(TextStyle? s) => GoogleFonts.barlow(textStyle: s);
  final body = TextTheme(
    displayLarge: barlow(base.displayLarge),
    displayMedium: barlow(base.displayMedium),
    displaySmall: barlow(base.displaySmall),
    headlineLarge: barlow(base.headlineLarge),
    headlineMedium: barlow(base.headlineMedium),
    headlineSmall: barlow(base.headlineSmall),
    titleLarge: barlow(base.titleLarge),
    titleMedium: barlow(base.titleMedium),
    titleSmall: barlow(base.titleSmall),
    bodyLarge: barlow(base.bodyLarge),
    bodyMedium: barlow(base.bodyMedium),
    bodySmall: barlow(base.bodySmall),
    labelLarge: barlow(base.labelLarge),
    labelMedium: barlow(base.labelMedium),
    labelSmall: barlow(base.labelSmall),
  );
  TextStyle cond(
    double size, {
    FontWeight w = FontWeight.w700,
    double ls = .2,
  }) => GoogleFonts.barlowCondensed(
    fontSize: size,
    fontWeight: w,
    letterSpacing: ls,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  final text = body
      .copyWith(
        displayLarge: cond(50),
        headlineMedium: cond(30),
        headlineSmall: cond(24),
        titleLarge: GoogleFonts.barlow(
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: GoogleFonts.barlow(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: GoogleFonts.barlow(fontSize: 15, height: 1.45),
        bodyMedium: GoogleFonts.barlow(fontSize: 13, height: 1.4),
        labelLarge: cond(17, ls: 1.0),
        labelSmall: cond(12, w: FontWeight.w600, ls: 1.4),
      )
      .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

  final shape12 = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    extensions: [
      isDark ? MatchDayColors.dark : MatchDayColors.light,
      // App: the older colour names, until every screen is redesigned.
      isDark ? AppColors.dark : AppColors.light,
    ],
    // App: flat app bar on the screen background.
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: shape12,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: shape12,
        side: BorderSide(color: scheme.outline, width: 1.5),
        textStyle: text.labelLarge,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.outline, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.outline, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.error, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.secondary,
      elevation: 0,
      height: 72,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? scheme.tertiary
              : const Color(0xFFA9B4C0),
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => cond(13, w: FontWeight.w600, ls: 1).copyWith(
          color: s.contains(WidgetState.selected)
              ? scheme.tertiary
              : const Color(0xFFA9B4C0),
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
  );
}

/// App: the two themes by name, for code and tests that used the old
/// `AppTheme.dark`.
abstract final class AppTheme {
  static ThemeData get light => buildTheme(Brightness.light);
  static ThemeData get dark => buildTheme(Brightness.dark);
}

/// App: shortcuts for the theme pieces used in almost every widget.
extension AppThemeContext on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  MatchDayColors get matchDay => Theme.of(this).extension<MatchDayColors>()!;
  AppColors get appColors => Theme.of(this).extension<AppColors>()!;

  /// Barlow Condensed with tabular figures: every money amount and date.
  TextStyle amountStyle(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w700,
  }) {
    return GoogleFonts.barlowCondensed(
      fontSize: size,
      fontWeight: weight,
      letterSpacing: size * .02,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: color ?? Theme.of(this).colorScheme.onSurface,
    );
  }

  /// Barlow Condensed caps label ("LEFT TO PAY"); write the text in caps.
  TextStyle overline({Color? color}) => GoogleFonts.barlowCondensed(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 12 * .12,
    color: color ?? Theme.of(this).colorScheme.onSurfaceVariant,
  );
}

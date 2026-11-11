import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';
import 'app_spacing.dart';

/// Light and dark themes of the "Ledger" design.
abstract final class AppTheme {
  static ThemeData get light => _build(_lightScheme, AppColors.light);
  static ThemeData get dark => _build(_darkScheme, AppColors.dark);

  static const _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF0A5868),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFCDEBF2),
    onPrimaryContainer: Color(0xFF001F26),
    // Ledger has a single accent colour; secondary mirrors primary so
    // components like NavigationBar pick the right indicator colour.
    secondary: Color(0xFF0A5868),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFCDEBF2),
    onSecondaryContainer: Color(0xFF001F26),
    surface: Color(0xFFFFFFFF),
    onSurface: Color(0xFF121D24),
    onSurfaceVariant: Color(0xFF44535C),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFEAF0F3),
    surfaceContainer: Color(0xFFEAF0F3),
    surfaceContainerHigh: Color(0xFFEAF0F3),
    surfaceContainerHighest: Color(0xFFEAF0F3),
    outline: Color(0xFF73838C),
    outlineVariant: Color(0xFFD5DEE3),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
    inverseSurface: Color(0xFF121D24),
    onInverseSurface: Color(0xFFDDE4E8),
    inversePrimary: Color(0xFF84D2E4),
    surfaceTint: Colors.transparent,
  );

  static const _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF84D2E4),
    onPrimary: Color(0xFF00363F),
    primaryContainer: Color(0xFF004E5C),
    onPrimaryContainer: Color(0xFFCDEBF2),
    secondary: Color(0xFF84D2E4),
    onSecondary: Color(0xFF00363F),
    secondaryContainer: Color(0xFF004E5C),
    onSecondaryContainer: Color(0xFFCDEBF2),
    surface: Color(0xFF151F24),
    onSurface: Color(0xFFDDE4E8),
    onSurfaceVariant: Color(0xFFA9B8BF),
    surfaceContainerLowest: Color(0xFF151F24),
    surfaceContainerLow: Color(0xFF1E2A30),
    surfaceContainer: Color(0xFF1E2A30),
    surfaceContainerHigh: Color(0xFF1E2A30),
    surfaceContainerHighest: Color(0xFF1E2A30),
    outline: Color(0xFF8A9BA4),
    outlineVariant: Color(0xFF2A3840),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    inverseSurface: Color(0xFFDDE4E8),
    onInverseSurface: Color(0xFF121D24),
    inversePrimary: Color(0xFF0A5868),
    surfaceTint: Colors.transparent,
  );

  static TextTheme _textTheme(ColorScheme scheme) {
    TextStyle sans(
      double size,
      FontWeight weight, {
      Color? color,
      double? letterSpacing,
    }) {
      return GoogleFonts.ibmPlexSans(
        fontSize: size,
        fontWeight: weight,
        color: color ?? scheme.onSurface,
        letterSpacing: letterSpacing ?? 0,
      );
    }

    return TextTheme(
      displayLarge: sans(44, FontWeight.w600),
      displayMedium: sans(36, FontWeight.w600),
      displaySmall: sans(34, FontWeight.w600),
      headlineLarge: sans(28, FontWeight.w600),
      headlineMedium: sans(26, FontWeight.w600),
      // Page heading.
      headlineSmall: sans(24, FontWeight.w600),
      // App bar title.
      titleLarge: sans(18, FontWeight.w600),
      // Section title.
      titleMedium: sans(16, FontWeight.w600),
      titleSmall: sans(15, FontWeight.w600),
      // Body, emphasised (names in list rows).
      bodyLarge: sans(15, FontWeight.w500),
      // Body (default for Text).
      bodyMedium: sans(15, FontWeight.w400),
      // Secondary text.
      bodySmall: sans(13, FontWeight.w400, color: scheme.onSurfaceVariant),
      // Buttons.
      labelLarge: sans(16, FontWeight.w600),
      // Navigation bar labels.
      labelMedium: sans(12, FontWeight.w500),
      // Overline, e.g. "LEFT TO PAY". Write the text in upper case.
      labelSmall: sans(
        12,
        FontWeight.w600,
        color: scheme.onSurfaceVariant,
        letterSpacing: 1.4,
      ),
    );
  }

  static ThemeData _build(ColorScheme scheme, AppColors colors) {
    final textTheme = _textTheme(scheme);
    final isLight = scheme.brightness == Brightness.light;

    RoundedRectangleBorder rounded(double radius) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: colors.scaffoldBackground,
      extensions: [colors],
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.scaffoldBackground,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        // Light mode: a very soft shadow. Dark mode: no shadow.
        elevation: isLight ? 1.5 : 0,
        shadowColor: isLight
            ? scheme.onSurface.withValues(alpha: 0.2)
            : Colors.transparent,
        shape: rounded(AppRadius.card),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, AppSizes.buttonHeight),
          shape: rounded(AppRadius.button),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, AppSizes.minTouchTarget),
          shape: rounded(AppRadius.control),
          side: BorderSide(color: scheme.outline),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, AppSizes.minTouchTarget),
          shape: rounded(AppRadius.control),
          textStyle: textTheme.labelLarge,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(48, AppSizes.minTouchTarget),
          shape: rounded(AppRadius.control),
          side: BorderSide(color: scheme.outline),
          backgroundColor: scheme.surface,
          foregroundColor: scheme.onSurface,
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
          textStyle: textTheme.labelLarge,
        ),
      ),
      listTileTheme: ListTileThemeData(
        minTileHeight: AppSizes.listRowHeight,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        titleTextStyle: textTheme.bodyLarge,
        subtitleTextStyle: textTheme.bodySmall,
        iconColor: scheme.onSurfaceVariant,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
      ),
      chipTheme: ChipThemeData(shape: rounded(AppRadius.small)),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Shortcuts for the theme pieces used in almost every widget.
extension AppThemeContext on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  AppColors get appColors => Theme.of(this).extension<AppColors>()!;

  /// IBM Plex Mono 600, only for money amounts and dates/day numbers.
  TextStyle amountStyle(double size, {Color? color}) {
    return GoogleFonts.ibmPlexMono(
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: color ?? Theme.of(this).colorScheme.onSurface,
    );
  }
}

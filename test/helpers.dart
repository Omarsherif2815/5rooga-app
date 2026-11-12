import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/app.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/theme/app_theme.dart';

/// A phone-sized screen (390 × 844 dp).
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Opens the app at the named route [name] (with its [arguments], e.g. an
/// outing id), using the app's real `onGenerateRoute`.
///
/// Pass [outings], [venues] or [user] to start from changed data, and
/// [clock] to fix the time of day.
Future<void> pumpRoute(
  WidgetTester tester,
  String name, {
  Object? arguments,
  ThemeMode mode = ThemeMode.light,
  OutingsProvider? outings,
  VenuesProvider? venues,
  UserProvider? user,
  Clock clock = const Clock(),
}) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(
    AppProviders(
      outings: outings,
      venues: venues,
      user: user,
      clock: clock,
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        debugShowCheckedModeBanner: false,
        onGenerateInitialRoutes: (_) => [
          onGenerateRoute(RouteSettings(name: name, arguments: arguments)),
        ],
        onGenerateRoute: onGenerateRoute,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps [child] inside the app's providers and light or dark theme, on a
/// phone-sized screen.
Future<void> pumpThemed(
  WidgetTester tester,
  Widget child, {
  ThemeMode mode = ThemeMode.light,
}) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(
    AppProviders(
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        home: child,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

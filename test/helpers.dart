import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';
import 'package:rooga/theme/app_theme.dart';

/// A phone-sized screen (390 × 844 dp).
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Opens the app's router at [location], for screens that navigate.
Future<void> pumpRoute(
  WidgetTester tester,
  String location, {
  ThemeMode mode = ThemeMode.light,
  List<Override> overrides = const [],
}) async {
  usePhoneScreen(tester);
  final router = createRouter(initialLocation: location);
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp.router(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        debugShowCheckedModeBanner: false,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps [child] inside the app's light and dark themes, on a phone-sized
/// screen.
Future<void> pumpThemed(
  WidgetTester tester,
  Widget child, {
  ThemeMode mode = ThemeMode.light,
}) async {
  usePhoneScreen(tester);

  await tester.pumpWidget(
    ProviderScope(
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

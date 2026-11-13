import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/app.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/location_service.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/theme/app_theme.dart';

/// Café Nile's own coordinates (Zamalek).
const zamalek = (lat: 30.0609, lng: 31.2234);

/// The fake venues, nearest to Café Nile first.
const nearestFirst = [
  'Café Nile', // 0.0 km
  'Zamalek Smash Padel', // 0.9 km
  'Sakia Rooftop', // 2.8 km
  'The Locked Room', // 10.1 km
  'Strike Alley Maadi', // 11.7 km
  'Puzzle Box', // 26.5 km
];

/// A phone whose location answers [position] (null: off or denied).
class FakeLocation extends LocationService {
  FakeLocation(this.position);

  LatLng? position;
  var asked = 0;
  Completer<void>? hold;

  @override
  Future<LatLng?> here() async {
    asked++;
    await hold?.future;
    return position;
  }
}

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
/// [clock] to fix the time of day. Pass [services] and [auth] to run in
/// live mode (with a MockClient behind them); the route guards then apply.
Future<void> pumpRoute(
  WidgetTester tester,
  String name, {
  Object? arguments,
  ThemeMode mode = ThemeMode.light,
  OutingsProvider? outings,
  VenuesProvider? venues,
  UserProvider? user,
  Clock clock = const Clock(),
  Services services = const Services.demo(),
  AuthProvider? auth,
}) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(
    AppProviders(
      services: services,
      auth: auth,
      outings: outings,
      venues: venues,
      user: user,
      clock: clock,
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        debugShowCheckedModeBanner: false,
        // With an [auth], the route guards run, as in the app.
        onGenerateInitialRoutes: (_) => [
          onGenerateRoute(
            RouteSettings(name: name, arguments: arguments),
            auth: auth,
          ),
        ],
        onGenerateRoute: (settings) => onGenerateRoute(settings, auth: auth),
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

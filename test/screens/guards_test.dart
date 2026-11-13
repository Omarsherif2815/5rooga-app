import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/shell/app_shell.dart';
import 'package:rooga/screens/venue/venue_setup_screen.dart';
import 'package:rooga/screens/venue/venue_shell.dart';
import 'package:rooga/screens/welcome/auth_form_screen.dart';
import 'package:rooga/screens/welcome/welcome_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

final now = DateTime(2026, 11, 15, 20);

/// Live services. Nothing here needs the network: every request fails the
/// test.
Services liveServices() {
  final client = MockClient((request) async {
    fail('Unexpected request: ${request.url}');
  });
  return Services(
    db: DbApi(baseUrl: 'https://rooga-test.firebaseio.com', client: client),
    auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
  );
}

Session session(UserRole role, {String? venueId}) => Session(
  uid: 'uid-${role.name}',
  email: '${role.name}@example.com',
  idToken: 'id',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
  role: role,
  venueId: venueId,
);

final member = session(UserRole.member);
final manager = session(UserRole.venueManager, venueId: 'cafe-nile');
final newManager = session(UserRole.venueManager);

/// A live AuthProvider, signed in as [saved] (restored from the saved
/// session, as at startup), or signed out when [saved] is null.
Future<AuthProvider> liveAuth(Session? saved) async {
  SharedPreferences.setMockInitialValues({
    if (saved != null) AuthProvider.prefsKey: jsonEncode(saved.toJson()),
  });
  final auth = AuthProvider(liveServices(), clock: FixedClock(now));
  await auth.restore();
  return auth;
}

/// Opens [name] in live mode as [saved] (null: signed out).
Future<AuthProvider> open(
  WidgetTester tester,
  String name,
  Session? saved,
) async {
  final auth = await liveAuth(saved);
  await pumpRoute(tester, name, services: auth.services, auth: auth);
  return auth;
}

/// Unmounts the app and stops the auth refresh timer.
Future<void> finish(WidgetTester tester, AuthProvider auth) async {
  await tester.pumpWidget(const SizedBox());
  auth.dispose();
}

bool canGoBack(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first).canPop();

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('guardRoute', () {
    test('signed out: only the /auth pages open', () async {
      final auth = await liveAuth(null);
      expect(guardRoute(Routes.auth, auth), Routes.auth);
      expect(guardRoute(Routes.authForm, auth), Routes.authForm);
      for (final name in [
        Routes.home,
        Routes.profile,
        Routes.outing,
        Routes.manage,
        Routes.manageSetup,
        Routes.themePreview,
      ]) {
        expect(guardRoute(name, auth), Routes.auth, reason: name);
      }
      auth.dispose();
    });

    test('a member stays out of /manage', () async {
      final auth = await liveAuth(member);
      for (final name in memberOnlyRoutes) {
        expect(guardRoute(name, auth), name);
      }
      expect(guardRoute(Routes.manage, auth), Routes.home);
      expect(guardRoute(Routes.manageBooking, auth), Routes.home);
      expect(guardRoute(Routes.manageSetup, auth), Routes.home);
      expect(guardRoute(Routes.auth, auth), Routes.home);
      expect(guardRoute(Routes.authForm, auth), Routes.home);
      auth.dispose();
    });

    test('a manager stays out of the member pages', () async {
      final auth = await liveAuth(manager);
      for (final name in memberOnlyRoutes) {
        expect(guardRoute(name, auth), Routes.manage, reason: name);
      }
      expect(guardRoute(Routes.manageMenu, auth), Routes.manageMenu);
      expect(guardRoute(Routes.manageBooking, auth), Routes.manageBooking);
      // A manager who has a venue is done with the setup.
      expect(guardRoute(Routes.manageSetup, auth), Routes.manage);
      expect(guardRoute(Routes.auth, auth), Routes.manage);
      auth.dispose();
    });

    test('a manager without a venue always gets the setup', () async {
      final auth = await liveAuth(newManager);
      for (final name in [
        Routes.manage,
        Routes.manageMenu,
        Routes.manageSettings,
        Routes.manageBooking,
        Routes.manageSetup,
        Routes.home,
        Routes.auth,
      ]) {
        expect(guardRoute(name, auth), Routes.manageSetup, reason: name);
      }
      auth.dispose();
    });

    test('no AuthProvider, or demo mode: no guards', () {
      final demo = AuthProvider.demo();
      for (final name in [Routes.home, Routes.manage, Routes.auth, '/x']) {
        expect(guardRoute(name, null), name);
        expect(guardRoute(name, demo), name);
      }
    });

    test('homeRouteFor picks the setup for a manager without a venue', () {
      expect(homeRouteFor(member), Routes.home);
      expect(homeRouteFor(manager), Routes.manage);
      expect(homeRouteFor(newManager), Routes.manageSetup);
    });
  });

  group('route guards in the app', () {
    testWidgets('signed out, / shows Welcome', (tester) async {
      final auth = await open(tester, Routes.home, null);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(MemberShell), findsNothing);
      await finish(tester, auth);
    });

    testWidgets('signed out, the sign-in form still opens', (tester) async {
      final auth = await open(tester, Routes.authForm, null);
      expect(find.byType(AuthFormScreen), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('a member opening /manage gets MemberShell', (tester) async {
      final auth = await open(tester, Routes.manage, member);
      expect(find.byType(MemberShell), findsOneWidget);
      expect(find.byType(VenueShell), findsNothing);
      expect(tester.takeException(), isNull);
      await finish(tester, auth);
    });

    testWidgets('a manager without a venue gets the setup', (tester) async {
      final auth = await open(tester, Routes.manage, newManager);
      expect(find.byType(VenueSetupScreen), findsOneWidget);
      expect(find.text('No venue linked yet'), findsOneWidget);
      expect(find.byType(VenueShell), findsNothing);
      await finish(tester, auth);
    });

    testWidgets('a manager opening / gets their venue', (tester) async {
      final auth = await open(tester, Routes.home, manager);
      expect(find.byType(VenueShell), findsOneWidget);
      expect(find.byType(MemberShell), findsNothing);
      await finish(tester, auth);
    });

    testWidgets('signed in, Welcome shows the home page', (tester) async {
      final auth = await open(tester, Routes.auth, member);
      expect(find.byType(MemberShell), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
      await finish(tester, auth);
    });

    testWidgets('demo mode has no guards: /manage opens', (tester) async {
      await pumpRoute(tester, Routes.manage);
      expect(find.byType(VenueShell), findsOneWidget);
    });

    testWidgets('demo mode has no guards: / opens', (tester) async {
      await pumpRoute(tester, Routes.home);
      expect(find.byType(MemberShell), findsOneWidget);
    });
  });

  group('logout', () {
    testWidgets('from Profile: signed out, back on Welcome, nothing below', (
      tester,
    ) async {
      final auth = await open(tester, Routes.profile, member);
      expect(find.text('Signed in as youssef@5rooga.test'), findsOneWidget);
      await tapText(tester, 'Sign out');

      expect(auth.isSignedIn, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AuthProvider.prefsKey), isNull);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(MemberShell, skipOffstage: false), findsNothing);
      expect(canGoBack(tester), isFalse);
      expect(tester.takeException(), isNull);
      await finish(tester, auth);
    });

    testWidgets('from Venue settings', (tester) async {
      final auth = await open(tester, Routes.manageSettings, manager);
      await tapText(tester, 'Sign out');

      expect(auth.isSignedIn, isFalse);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(VenueShell, skipOffstage: false), findsNothing);
      expect(canGoBack(tester), isFalse);
      await finish(tester, auth);
    });

    testWidgets('from the venue setup', (tester) async {
      final auth = await open(tester, Routes.manageSetup, newManager);
      await tapText(tester, 'Sign out');

      expect(auth.isSignedIn, isFalse);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(canGoBack(tester), isFalse);
      await finish(tester, auth);
    });

    testWidgets('a page pushed on top is removed too', (tester) async {
      final auth = await open(tester, Routes.profile, member);
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      navigator.pushNamed(Routes.profile);
      await tester.pumpAndSettle();
      expect(canGoBack(tester), isTrue);

      await tapText(tester, 'Sign out');
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(canGoBack(tester), isFalse);
      await finish(tester, auth);
    });

    testWidgets('demo: Sign out goes to Welcome and the demo stays on', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.profile);
      await tapText(tester, 'Sign out');
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(canGoBack(tester), isFalse);
      expect(find.textContaining('Demo version'), findsOneWidget);
    });
  });

  group('RoogaApp', () {
    testWidgets('starts a manager on one venue page, nothing below', (
      tester,
    ) async {
      usePhoneScreen(tester);
      final auth = await liveAuth(manager);
      await tester.pumpWidget(
        RoogaApp(
          services: auth.services,
          auth: auth,
          initialRoute: initialRouteFor(auth),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(VenueShell, skipOffstage: false), findsOneWidget);
      expect(find.byType(MemberShell, skipOffstage: false), findsNothing);
      expect(canGoBack(tester), isFalse);

      // Pushing a member page as a manager shows the venue instead.
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .pushNamed(Routes.newOuting);
      await tester.pumpAndSettle();
      expect(find.byType(VenueShell), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('demo starts on Welcome only', (tester) async {
      usePhoneScreen(tester);
      await tester.pumpWidget(const RoogaApp());
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(MemberShell, skipOffstage: false), findsNothing);
      expect(canGoBack(tester), isFalse);
    });
  });
}

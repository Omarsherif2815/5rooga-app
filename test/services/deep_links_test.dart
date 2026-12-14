import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/bill/bill_screen.dart';
import 'package:rooga/screens/outing/outing_screen.dart';
import 'package:rooga/screens/shell/app_shell.dart';
import 'package:rooga/screens/venue/booking_detail_screen.dart';
import 'package:rooga/screens/welcome/auth_form_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/deep_links.dart';
import 'package:rooga/services/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

final now = DateTime(2026, 11, 15, 20);

final member = Session(
  uid: 'uid-member',
  email: 'member@example.com',
  idToken: 'id',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
  role: UserRole.member,
);

/// A live AuthProvider (no request may reach the network), restored from
/// [saved], or signed out when it is null.
Future<AuthProvider> liveAuth(Session? saved) async {
  SharedPreferences.setMockInitialValues({
    if (saved != null) AuthProvider.prefsKey: jsonEncode(saved.toJson()),
  });
  final client = MockClient((request) async {
    fail('Unexpected request: ${request.url}');
  });
  final services = Services(
    db: DbApi(baseUrl: 'https://rooga-test.firebaseio.com', client: client),
    auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
  );
  final auth = AuthProvider(services, clock: FixedClock(now));
  await auth.restore();
  return auth;
}

Future<void> startApp(WidgetTester tester, AuthProvider auth) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(
    FiveRoogaApp(
      services: auth.services,
      auth: auth,
      initialRoute: initialRouteFor(auth),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> finish(WidgetTester tester, AuthProvider auth) async {
  await tester.pumpWidget(const SizedBox());
  auth.dispose();
}

Object? argumentsOf(WidgetTester tester, Finder page) =>
    ModalRoute.of(tester.element(page))!.settings.arguments;

void main() {
  group('routeFor', () {
    test('an allowed route keeps its outing id', () {
      for (final route in [
        Routes.outing,
        Routes.bill,
        Routes.menu,
        Routes.manageBooking,
      ]) {
        final settings = routeFor({'route': route, 'outingId': 'o1'});
        expect(settings.name, route);
        expect(settings.arguments, 'o1');
      }
    });

    test('an unknown route opens the Notifications screen', () {
      for (final route in [Routes.manage, '/x', 42, null]) {
        final settings = routeFor({'route': route, 'outingId': 'o1'});
        expect(settings.name, Routes.notifications, reason: '$route');
        expect(settings.arguments, isNull);
      }
    });

    test('a missing or empty outing id opens the Notifications screen', () {
      expect(routeFor({'route': Routes.bill}).name, Routes.notifications);
      expect(
        routeFor({'route': Routes.outing, 'outingId': ''}).name,
        Routes.notifications,
      );
      expect(
        routeFor({'route': Routes.notifications}).name,
        Routes.notifications,
      );
    });

    test('a friend request opens Friends, with no outing id', () {
      final settings = routeFor({'route': Routes.friends});
      expect(settings.name, Routes.friends);
      expect(settings.arguments, isNull);
    });
  });

  group('openFromPayload', () {
    testWidgets('a member opens the outing with its id', (tester) async {
      final auth = await liveAuth(member);
      await startApp(tester, auth);

      openFromPayload({
        'route': Routes.outing,
        'outingId': 'friday-dinner',
        'event': 'voteOpened',
      }, auth: auth);
      await tester.pumpAndSettle();

      expect(find.byType(OutingScreen), findsOneWidget);
      expect(argumentsOf(tester, find.byType(OutingScreen)), 'friday-dinner');
      await finish(tester, auth);
    });

    testWidgets('the guard stops a member reaching /manage', (tester) async {
      final auth = await liveAuth(member);
      await startApp(tester, auth);

      openFromPayload({
        'route': Routes.manageBooking,
        'outingId': 'friday-dinner',
      }, auth: auth);
      await tester.pumpAndSettle();

      expect(find.byType(BookingDetailScreen), findsNothing);
      expect(find.byType(MemberShell), findsOneWidget);
      expect(navigatorKey.currentState!.canPop(), isFalse);
      await finish(tester, auth);
    });

    testWidgets('signed out, the link waits and opens after sign-in', (
      tester,
    ) async {
      final auth = await liveAuth(null);
      await startApp(tester, auth);

      final link = {'route': Routes.bill, 'outingId': 'friday-dinner'};
      openFromPayload(link, auth: auth);
      await tester.pumpAndSettle();
      expect(auth.pendingLink, link);
      expect(find.byType(AuthFormScreen), findsOneWidget);

      // The saved session arrives (as a late restore at startup does).
      SharedPreferences.setMockInitialValues({
        AuthProvider.prefsKey: jsonEncode(member.toJson()),
      });
      await auth.restore();
      await tester.pumpAndSettle();

      expect(auth.pendingLink, isNull);
      expect(find.byType(BillScreen), findsOneWidget);
      expect(argumentsOf(tester, find.byType(BillScreen)), 'friday-dinner');
      // Home is below it, so Back works.
      expect(navigatorKey.currentState!.canPop(), isTrue);
      await finish(tester, auth);
    });
  });
}

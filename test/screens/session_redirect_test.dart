import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/shell/app_shell.dart';
import 'package:rooga/screens/welcome/auth_form_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

final now = DateTime(2026, 11, 15, 20);

http.Response json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Session session(UserRole role, {String? venueId}) => Session(
  uid: 'uid-${role.name}',
  email: '${role.name}@example.com',
  idToken: 'id',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
  role: role,
  venueId: venueId,
);

/// A fake Firebase. [profiles] are the `users/{uid}` entries; with
/// [refuseRefresh] every token refresh is rejected (as for a deleted or
/// disabled account).
class FakeFirebase {
  final profiles = <String, Object?>{};
  var refuseRefresh = false;

  Future<http.Response> handle(http.Request r) async {
    if (r.url.host == 'securetoken.googleapis.com') {
      if (refuseRefresh) {
        return json({
          'error': {'code': 400, 'message': 'USER_DISABLED'},
        }, 400);
      }
      return json({
        'id_token': 'id2',
        'refresh_token': 'refresh2',
        'expires_in': '3600',
        'user_id': 'uid-member',
      });
    }
    if (r.url.host == 'identitytoolkit.googleapis.com') {
      return json({
        'localId': 'uid-member',
        'email': 'member@example.com',
        'idToken': 'id',
        'refreshToken': 'refresh',
        'expiresIn': '3600',
      });
    }
    final path = r.url.path.replaceAll(RegExp(r'^/|\.json$'), '');
    return json(profiles[path]);
  }
}

/// An AuthProvider with [saved] in the prefs (not restored yet).
AuthProvider authFor(FakeFirebase firebase, Session? saved) {
  SharedPreferences.setMockInitialValues({
    if (saved != null) AuthProvider.prefsKey: jsonEncode(saved.toJson()),
  });
  final client = MockClient(firebase.handle);
  return AuthProvider(
    Services(
      db: DbApi(baseUrl: 'https://rooga-test.firebaseio.com', client: client),
      auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
    ),
    clock: FixedClock(now),
  );
}

/// Starts the app as main() does, at [initialRoute] (by default the one
/// [initialRouteFor] picks).
Future<void> startApp(
  WidgetTester tester,
  AuthProvider auth, {
  String? initialRoute,
}) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(
    RoogaApp(
      services: auth.services,
      auth: auth,
      initialRoute: initialRoute ?? initialRouteFor(auth),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> finish(WidgetTester tester, AuthProvider auth) async {
  await tester.pumpWidget(const SizedBox());
  auth.dispose();
}

bool canGoBack(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first).canPop();

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('guards without a profile', () {
    test('every page shows the name step', () async {
      final firebase = FakeFirebase(); // users/uid-member is missing
      final auth = authFor(firebase, session(UserRole.member));
      await auth.restore();
      await auth.syncProfile();
      expect(auth.needsProfile, isTrue);

      for (final name in [
        Routes.auth,
        Routes.home,
        Routes.profile,
        Routes.manage,
      ]) {
        expect(guardRoute(name, auth), Routes.auth, reason: name);
      }
      expect(initialRouteFor(auth), Routes.auth);
      auth.dispose();
    });
  });

  group('SessionRedirect', () {
    testWidgets('a refused refresh leaves the signed-in pages for sign in', (
      tester,
    ) async {
      final firebase = FakeFirebase()
        ..profiles['users/uid-member'] = {
          'name': 'Sara',
          'role': 'member',
          'username': 'sara',
        };
      final auth = authFor(firebase, session(UserRole.member));
      await tester.runAsync(auth.restore);
      await startApp(tester, auth);
      expect(find.byType(MemberShell), findsOneWidget);

      // The account was disabled in the console; the next refresh (timer,
      // resume or a 401) is refused.
      firebase.refuseRefresh = true;
      await tester.runAsync(() => auth.refreshIfNeeded(force: true));
      await tester.pumpAndSettle();

      expect(auth.isSignedIn, isFalse);
      expect(find.byType(AuthFormScreen), findsOneWidget);
      expect(find.byType(MemberShell, skipOffstage: false), findsNothing);
      expect(canGoBack(tester), isFalse);
      expect(tester.takeException(), isNull);
      await finish(tester, auth);
    });

    testWidgets('a restore that ends after sign in showed opens Home', (
      tester,
    ) async {
      final firebase = FakeFirebase();
      final auth = authFor(firebase, session(UserRole.member));
      // main() gave up waiting: the app starts signed out.
      await startApp(tester, auth);
      expect(find.byType(AuthFormScreen), findsOneWidget);

      await tester.runAsync(auth.restore);
      await tester.pumpAndSettle();

      expect(find.byType(MemberShell), findsOneWidget);
      expect(canGoBack(tester), isFalse);
      await finish(tester, auth);
    });

    testWidgets('a missing profile after a restart asks for it, no Back', (
      tester,
    ) async {
      final firebase = FakeFirebase();
      final auth = authFor(
        firebase,
        session(UserRole.member), // users/uid-member is missing
      );
      await tester.runAsync(() async {
        await auth.restore();
        await auth.syncProfile();
      });
      await startApp(tester, auth);

      expect(find.byType(AuthFormScreen), findsOneWidget);
      expect(find.text('Finish your profile'), findsOneWidget);
      expect(find.byKey(const Key('email')), findsNothing);
      expect(find.byTooltip('Back'), findsNothing);

      // Back can't leave the step.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Finish your profile'), findsOneWidget);

      // Sign out is the way out.
      await tester.ensureVisible(find.text('Sign out'));
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(auth.isSignedIn, isFalse);
      expect(find.byType(AuthFormScreen), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('a profile found missing later moves to the profile step', (
      tester,
    ) async {
      final firebase = FakeFirebase();
      final auth = authFor(firebase, session(UserRole.member));
      // main()'s 3 seconds ran out before the profile was read.
      await tester.runAsync(auth.restore);
      await startApp(tester, auth);
      expect(find.byType(MemberShell), findsOneWidget);

      await tester.runAsync(auth.syncProfile);
      await tester.pumpAndSettle();

      expect(find.text('Finish your profile'), findsOneWidget);
      expect(canGoBack(tester), isFalse);
      await finish(tester, auth);
    });

    testWidgets('a manager opens on their own venue from the first frame', (
      tester,
    ) async {
      final firebase = FakeFirebase();
      final auth = authFor(
        firebase,
        session(UserRole.venueManager, venueId: 'strike-alley'),
      );
      await tester.runAsync(auth.restore);
      usePhoneScreen(tester);
      await tester.pumpWidget(
        RoogaApp(
          services: auth.services,
          auth: auth,
          initialRoute: initialRouteFor(auth),
        ),
      );
      // The very first frame, before any profile has loaded: never the
      // demo's Café Nile.
      expect(find.text('Strike Alley Maadi · venue manager'), findsOneWidget);
      expect(find.textContaining('Café Nile'), findsNothing);
      await tester.pumpAndSettle();
      await finish(tester, auth);
    });

    testWidgets('signing in from the form lands on Home once', (tester) async {
      final firebase = FakeFirebase()
        ..profiles['users/uid-member'] = {
          'name': 'Sara',
          'role': 'member',
          'username': 'sara',
          'phone': '01123456789',
        };
      final auth = authFor(firebase, null);
      await startApp(tester, auth);

      await tester.enterText(find.byKey(const Key('email')), 'a@example.com');
      await tester.enterText(find.byKey(const Key('password')), 'secret1');
      final button = find.widgetWithText(FilledButton, 'Sign in');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(auth.isSignedIn, isTrue);
      expect(find.byType(MemberShell, skipOffstage: false), findsOneWidget);
      expect(canGoBack(tester), isFalse);
      expect(tester.takeException(), isNull);
      await finish(tester, auth);
    });
  });
}

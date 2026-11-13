import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/shell/app_shell.dart';
import 'package:rooga/screens/venue/venue_setup_screen.dart';
import 'package:rooga/screens/venue/venue_shell.dart';
import 'package:rooga/screens/welcome/auth_form_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

final now = DateTime(2026, 11, 15, 20);
const dbUrl = 'https://rooga-test.firebaseio.com';

typedef Handler = Future<http.Response> Function(http.Request request);

http.Response json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response firebaseError(String message) => json({
  'error': {'code': 400, 'message': message},
}, 400);

/// Firebase's answer to a sign-up or sign-in for [uid].
http.Response signedIn(String uid, String email) => json({
  'localId': uid,
  'email': email,
  'idToken': 'id-$uid',
  'refreshToken': 'refresh-$uid',
  'expiresIn': '3600',
});

bool isAuth(http.Request r) => r.url.host == 'identitytoolkit.googleapis.com';

/// Live services whose every request (Auth and database) goes to [handler].
Services liveServices(Handler handler) {
  final client = MockClient(handler);
  return Services(
    db: DbApi(baseUrl: dbUrl, client: client),
    auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
  );
}

/// Opens the form in live mode, as Welcome does, with [role].
Future<AuthProvider> openForm(
  WidgetTester tester,
  Handler handler, {
  UserRole role = UserRole.member,
  CreateProfile? createProfile,
  ThemeMode mode = ThemeMode.light,
}) async {
  final services = liveServices(handler);
  final auth = AuthProvider(
    services,
    clock: FixedClock(now),
    createProfile: createProfile,
  );
  await pumpRoute(
    tester,
    Routes.authForm,
    arguments: role,
    services: services,
    auth: auth,
    mode: mode,
  );
  return auth;
}

/// Unmounts the app and stops the auth refresh timer.
Future<void> finish(WidgetTester tester, AuthProvider auth) async {
  await tester.pumpWidget(const SizedBox());
  auth.dispose();
}

Future<void> enter(WidgetTester tester, String field, String text) =>
    tester.enterText(find.byKey(Key(field)), text);

Future<void> tapButton(WidgetTester tester, String label) async {
  final button = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> chooseSignIn(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byWidgetPredicate((w) => w is SegmentedButton),
      matching: find.text('Sign in'),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AuthFormScreen', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('shows the create-account form (${mode.name})', (
        tester,
      ) async {
        final auth = await openForm(
          tester,
          (_) async => json(null),
          mode: mode,
        );
        expect(find.text('Create your account'), findsOneWidget);
        expect(find.byKey(const Key('name')), findsOneWidget);
        expect(find.byKey(const Key('email')), findsOneWidget);
        expect(find.byKey(const Key('password')), findsOneWidget);
        expect(find.byTooltip('Show password'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await finish(tester, auth);
      });
    }

    testWidgets('empty email and short password show field errors', (
      tester,
    ) async {
      final requests = <http.Request>[];
      final auth = await openForm(tester, (r) async {
        requests.add(r);
        return json(null);
      });
      await chooseSignIn(tester);
      expect(find.byKey(const Key('name')), findsNothing);

      await enter(tester, 'password', 'abc');
      await tapButton(tester, 'Sign in');

      expect(find.text('Enter your email.'), findsOneWidget);
      expect(find.text('Use at least 6 characters.'), findsOneWidget);
      expect(requests, isEmpty, reason: 'nothing is sent while invalid');
      await finish(tester, auth);
    });

    testWidgets('create account checks the name and the email shape', (
      tester,
    ) async {
      final auth = await openForm(tester, (_) async => json(null));
      await enter(tester, 'name', '   ');
      await enter(tester, 'email', 'sara@example');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Create account');

      expect(find.text('Enter your name.'), findsOneWidget);
      expect(find.text('Enter a valid email address.'), findsOneWidget);

      await enter(tester, 'name', 'S' * 41);
      await tapButton(tester, 'Create account');
      expect(find.text('Use at most 40 characters.'), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('EMAIL_EXISTS shows its SnackBar', (tester) async {
      final auth = await openForm(
        tester,
        (_) async => firebaseError('EMAIL_EXISTS'),
      );
      await enter(tester, 'name', 'Sara');
      await enter(tester, 'email', 'sara@example.com');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Create account');

      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(
            'That email already has an account. Sign in instead.',
          ),
        ),
        findsOneWidget,
      );
      expect(auth.isSignedIn, isFalse);
      expect(find.byType(AuthFormScreen), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('wrong password and no connection show their SnackBars', (
      tester,
    ) async {
      var offline = false;
      final auth = await openForm(tester, (_) async {
        if (offline) throw http.ClientException('no network');
        return firebaseError('INVALID_LOGIN_CREDENTIALS');
      });
      await chooseSignIn(tester);
      await enter(tester, 'email', 'sara@example.com');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Sign in');
      expect(find.text('Wrong email or password.'), findsOneWidget);

      offline = true;
      await tapButton(tester, 'Sign in');
      expect(find.text('No internet connection.'), findsOneWidget);
      expect(find.text('Wrong email or password.'), findsNothing);
      await finish(tester, auth);
    });

    testWidgets('INVALID_EMAIL from Firebase shows under the email field', (
      tester,
    ) async {
      final auth = await openForm(
        tester,
        (_) async => firebaseError('INVALID_EMAIL'),
      );
      await enter(tester, 'name', 'Sara');
      await enter(tester, 'email', 'sara@example.com');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Create account');

      expect(find.byType(SnackBar), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('email')),
          matching: find.text('Enter a valid email address.'),
        ),
        findsOneWidget,
      );
      await finish(tester, auth);
    });

    testWidgets('the button shows progress while waiting', (tester) async {
      final answer = Completer<http.Response>();
      final auth = await openForm(tester, (_) => answer.future);
      await enter(tester, 'name', 'Sara');
      await enter(tester, 'email', 'sara@example.com');
      await enter(tester, 'password', 'secret1');
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pump();

      expect(find.text('Creating account…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull, reason: 'no second tap while busy');

      answer.complete(firebaseError('TOO_MANY_ATTEMPTS_TRY_LATER'));
      await tester.pumpAndSettle();
      expect(find.text('Too many tries. Wait a minute.'), findsOneWidget);
      expect(find.text('Create account'), findsWidgets);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await finish(tester, auth);
    });

    testWidgets('a new member lands on Home', (tester) async {
      final created = <String>[];
      final auth = await openForm(
        tester,
        (r) async => signedIn('uid-sara', 'sara@example.com'),
        createProfile: (session, name) async =>
            created.add('${session.uid} $name ${session.role.name}'),
      );
      await enter(tester, 'name', ' Sara ');
      await enter(tester, 'email', ' sara@example.com ');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Create account');

      expect(created, ['uid-sara Sara member']);
      expect(auth.session?.email, 'sara@example.com');
      expect(find.byType(MemberShell), findsOneWidget);
      expect(find.byType(AuthFormScreen), findsNothing);
      await finish(tester, auth);
    });

    testWidgets('a new venue manager keeps the role and goes to setup', (
      tester,
    ) async {
      final auth = await openForm(
        tester,
        (r) async => signedIn('uid-omar', 'omar@example.com'),
        role: UserRole.venueManager,
        createProfile: (session, name) async {},
      );
      expect(
        find.text('You are signing up as a venue manager.'),
        findsOneWidget,
      );
      await enter(tester, 'name', 'Omar');
      await enter(tester, 'email', 'omar@example.com');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Create account');

      expect(auth.session?.role, UserRole.venueManager);
      // No venue yet: the venue setup, not the venue's tabs.
      expect(find.byType(VenueSetupScreen), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('sign-in uses the role from the database, not Welcome', (
      tester,
    ) async {
      final auth = await openForm(tester, (r) async {
        if (isAuth(r)) return signedIn('uid-omar', 'omar@example.com');
        return json({
          'name': 'Omar',
          'role': 'venueManager',
          'venueId': 'cafe-nile',
        });
      });
      await chooseSignIn(tester);
      await enter(tester, 'email', 'omar@example.com');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Sign in');

      expect(auth.session?.isManager, isTrue);
      expect(find.byType(VenueShell), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('a missing profile asks for the name and role again', (
      tester,
    ) async {
      final created = <String>[];
      final auth = await openForm(
        tester,
        (r) async {
          if (isAuth(r)) return signedIn('uid-ali', 'ali@example.com');
          return json(null); // users/uid-ali does not exist
        },
        createProfile: (session, name) async =>
            created.add('$name ${session.role.name}'),
      );
      await chooseSignIn(tester);
      await enter(tester, 'email', 'ali@example.com');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Sign in');

      expect(find.text('Finish your profile'), findsOneWidget);
      expect(find.byKey(const Key('email')), findsNothing);
      await tapButton(tester, 'Save and continue');
      expect(find.text('Enter your name.'), findsOneWidget);

      await enter(tester, 'name', 'Ali');
      await tester.tap(find.text('Manage a venue'));
      await tester.pumpAndSettle();
      await tapButton(tester, 'Save and continue');

      expect(created, ['Ali venueManager']);
      expect(auth.needsProfile, isFalse);
      expect(find.byType(VenueSetupScreen), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('a failed profile save shows a SnackBar and stays', (
      tester,
    ) async {
      var fail = true;
      final auth = await openForm(
        tester,
        // The profile step reads users/uid-sara first: it isn't there.
        (r) async =>
            isAuth(r) ? signedIn('uid-sara', 'sara@example.com') : json(null),
        createProfile: (session, name) async {
          if (fail) throw http.ClientException('no network');
        },
      );
      await enter(tester, 'name', 'Sara');
      await enter(tester, 'email', 'sara@example.com');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Create account');

      // Signed up, but the profile was not written: the name step shows.
      expect(auth.needsProfile, isTrue);
      expect(find.text('Finish your profile'), findsOneWidget);

      await tapButton(tester, 'Save and continue');
      expect(find.text('No internet connection.'), findsOneWidget);
      expect(find.text('Finish your profile'), findsOneWidget);

      fail = false;
      await tapButton(tester, 'Save and continue');
      expect(find.byType(MemberShell), findsOneWidget);
      await finish(tester, auth);
    });
  });

  group('WelcomeScreen in live mode', () {
    testWidgets('the cards open the form with the chosen role', (tester) async {
      final services = liveServices((_) async => json(null));
      final auth = AuthProvider(services, clock: FixedClock(now));
      await pumpRoute(tester, Routes.auth, services: services, auth: auth);
      expect(
        find.text('You sign in with your email and password next.'),
        findsOneWidget,
      );

      await tester.tap(find.text('I manage a venue'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthFormScreen), findsOneWidget);
      expect(
        find.text('You are signing up as a venue manager.'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("I'm going out with friends"));
      await tester.pumpAndSettle();
      expect(
        find.text('You are signing up to go out with friends.'),
        findsOneWidget,
      );
      await finish(tester, auth);
    });

    testWidgets('demo mode still goes straight in', (tester) async {
      await pumpRoute(tester, Routes.auth);
      expect(find.textContaining('Demo version'), findsOneWidget);
      await tester.tap(find.text("I'm going out with friends"));
      await tester.pumpAndSettle();
      expect(find.byType(MemberShell), findsOneWidget);
      expect(find.byType(AuthFormScreen), findsNothing);
    });
  });
}

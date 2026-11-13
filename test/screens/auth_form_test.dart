import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/shell/app_shell.dart';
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

final offlineMessage = const AuthException(AuthException.network).message;

bool isAuth(http.Request r) => r.url.host == 'identitytoolkit.googleapis.com';

/// Live services whose every request (Auth and database) goes to [handler].
Services liveServices(Handler handler) {
  final client = MockClient(handler);
  return Services(
    db: DbApi(baseUrl: dbUrl, client: client),
    auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
  );
}

/// Opens the sign-in page in live mode.
Future<AuthProvider> openForm(
  WidgetTester tester,
  Handler handler, {
  CreateProfile? createProfile,
}) async {
  final services = liveServices(handler);
  final auth = AuthProvider(
    services,
    clock: FixedClock(now),
    createProfile: createProfile,
  );
  await pumpRoute(tester, Routes.auth, services: services, auth: auth);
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

Future<void> chooseMode(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byWidgetPredicate((w) => w is SegmentedButton),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> chooseSignIn(WidgetTester tester) => chooseMode(tester, 'Sign in');

Future<void> chooseCreateAccount(WidgetTester tester) =>
    chooseMode(tester, 'Create account');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AuthFormScreen', () {
    testWidgets('opens on sign in, with a note for venue managers', (
      tester,
    ) async {
      final auth = await openForm(tester, (_) async => json(null));
      expect(find.text('Welcome back'), findsOneWidget);
      expect(
        find.text(
          'Venue managers: sign in with the account the 5rooga team gave you.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('name')), findsNothing);
      // No way to make a manager account, and no demo buttons.
      expect(find.text('Manage a venue'), findsNothing);
      expect(find.text('Try the demo as Youssef'), findsNothing);

      await chooseCreateAccount(tester);
      expect(find.text('Create your account'), findsOneWidget);
      expect(find.byKey(const Key('name')), findsOneWidget);
      expect(find.byKey(const Key('email')), findsOneWidget);
      expect(find.byKey(const Key('password')), findsOneWidget);
      expect(find.byTooltip('Show password'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester, auth);
    });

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
      await chooseCreateAccount(tester);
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

    testWidgets('EMAIL_EXISTS shows its error above the button', (
      tester,
    ) async {
      final auth = await openForm(
        tester,
        (_) async => firebaseError('EMAIL_EXISTS'),
      );
      await chooseCreateAccount(tester);
      await enter(tester, 'name', 'Sara');
      await enter(tester, 'username', 'sara');
      await enter(tester, 'email', 'sara@example.com');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Create account');

      expect(
        find.text('That email already has an account. Sign in instead.'),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);

      // Switching mode clears it.
      await chooseSignIn(tester);
      expect(
        find.text('That email already has an account. Sign in instead.'),
        findsNothing,
      );
      expect(auth.isSignedIn, isFalse);
      expect(find.byType(AuthFormScreen), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('wrong password and no connection show inline errors', (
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
      expect(find.text(offlineMessage), findsOneWidget);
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
      await chooseCreateAccount(tester);
      await enter(tester, 'name', 'Sara');
      await enter(tester, 'username', 'sara');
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
      await chooseCreateAccount(tester);
      await enter(tester, 'name', 'Sara');
      await enter(tester, 'username', 'sara');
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
        createProfile: (session, name, _) async =>
            created.add('${session.uid} $name ${session.role.name}'),
      );
      await chooseCreateAccount(tester);
      await enter(tester, 'name', ' Sara ');
      await enter(tester, 'username', 'sara');
      await enter(tester, 'email', ' sara@example.com ');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Create account');

      expect(created, ['uid-sara Sara member']);
      expect(auth.session?.email, 'sara@example.com');
      expect(find.byType(MemberShell), findsOneWidget);
      expect(find.byType(AuthFormScreen), findsNothing);
      await finish(tester, auth);
    });

    testWidgets('a manager signs in with the admin-made account', (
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

    testWidgets('a missing profile asks for the name again', (tester) async {
      final created = <String>[];
      final auth = await openForm(
        tester,
        (r) async {
          if (isAuth(r)) return signedIn('uid-ali', 'ali@example.com');
          return json(null); // users/uid-ali does not exist
        },
        createProfile: (session, name, _) async =>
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

      await enter(tester, 'username', 'sara');
      await tapButton(tester, 'Save and continue');

      // A new profile is always a member's.
      expect(created, ['Ali member']);
      expect(auth.needsProfile, isFalse);
      expect(find.byType(MemberShell), findsOneWidget);
      await finish(tester, auth);
    });

    testWidgets('a failed profile save shows an error and stays', (
      tester,
    ) async {
      var fail = true;
      final auth = await openForm(
        tester,
        // The profile step reads users/uid-sara first: it isn't there.
        (r) async =>
            isAuth(r) ? signedIn('uid-sara', 'sara@example.com') : json(null),
        createProfile: (session, name, _) async {
          if (fail) throw http.ClientException('no network');
        },
      );
      await chooseCreateAccount(tester);
      await enter(tester, 'name', 'Sara');
      await enter(tester, 'username', 'sara');
      await enter(tester, 'email', 'sara@example.com');
      await enter(tester, 'password', 'secret1');
      await tapButton(tester, 'Create account');

      // Signed up, but the profile was not written: the name step shows.
      expect(auth.needsProfile, isTrue);
      expect(find.text('Finish your profile'), findsOneWidget);

      await tapButton(tester, 'Save and continue');
      expect(find.text(offlineMessage), findsOneWidget);
      expect(find.text('Finish your profile'), findsOneWidget);

      fail = false;
      await tapButton(tester, 'Save and continue');
      expect(find.byType(MemberShell), findsOneWidget);
      await finish(tester, auth);
    });
  });

  group('Forgot password', () {
    testWidgets('sends the reset email for the typed address', (tester) async {
      final sent = <Object?>[];
      final auth = await openForm(tester, (r) async {
        sent.add(jsonDecode(r.body));
        return json({'email': 'sara@example.com'});
      });
      await enter(tester, 'email', 'sara@example.com');
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();

      expect(find.text('Reset your password'), findsOneWidget);
      await tester.tap(find.text('Send link'));
      await tester.pumpAndSettle();

      expect(sent, [
        {'requestType': 'PASSWORD_RESET', 'email': 'sara@example.com'},
      ]);
      expect(find.text('Reset your password'), findsNothing);
      expect(
        find.text(
          'If sara@example.com has an account, a reset link is on its way. '
          'Check your email.',
        ),
        findsOneWidget,
      );
      await finish(tester, auth);
    });

    testWidgets('checks the email and shows a lost connection', (tester) async {
      final auth = await openForm(
        tester,
        (_) async => throw http.ClientException('offline'),
      );
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send link'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your email.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('resetEmail')), 'a@b.co');
      await tester.tap(find.text('Send link'));
      await tester.pumpAndSettle();
      expect(find.text(offlineMessage), findsOneWidget);
      expect(find.text('Reset your password'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Reset your password'), findsNothing);
      await finish(tester, auth);
    });

    testWidgets('is only offered when signing in', (tester) async {
      final auth = await openForm(tester, (_) async => json(null));
      expect(find.text('Forgot password?'), findsOneWidget);
      await chooseCreateAccount(tester);
      expect(find.text('Forgot password?'), findsNothing);
      await finish(tester, auth);
    });
  });

  group('demo mode', () {
    testWidgets('shows two demo buttons instead of the form', (tester) async {
      await pumpRoute(tester, Routes.auth);
      expect(find.byKey(const Key('email')), findsNothing);
      expect(find.text('Try the demo as Café Nile'), findsOneWidget);
      await tester.tap(find.text('Try the demo as Youssef'));
      await tester.pumpAndSettle();
      expect(find.byType(MemberShell), findsOneWidget);
      expect(find.byType(AuthFormScreen), findsNothing);
    });

    testWidgets('Café Nile opens the venue', (tester) async {
      await pumpRoute(tester, Routes.auth);
      await tester.tap(find.text('Try the demo as Café Nile'));
      await tester.pumpAndSettle();
      expect(find.byType(VenueShell), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

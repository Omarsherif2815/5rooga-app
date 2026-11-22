import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:rooga/widgets/change_password_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

final now = DateTime(2026, 11, 15, 20);

http.Response json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response firebaseError(String message) => json({
  'error': {'code': 400, 'message': message},
}, 400);

/// Firebase's answer to a sign-in that checks the current password.
const signInBody = {
  'localId': 'uid-sara',
  'email': 'sara@example.com',
  'idToken': 'id-checked',
  'refreshToken': 'refresh-checked',
  'expiresIn': '3600',
};

/// Firebase's answer to `accounts:update` with returnSecureToken.
const updateBody = {
  'localId': 'uid-sara',
  'email': 'sara@example.com',
  'idToken': 'id-new',
  'refreshToken': 'refresh-new',
  'expiresIn': '3600',
};

/// A Firebase Auth fake: the current password is "old-pass". Every
/// request is added to [log].
Future<http.Response> fakeFirebase(
  http.Request request,
  List<http.Request> log,
) async {
  log.add(request);
  final body = jsonDecode(request.body) as Map<String, dynamic>;
  if (request.url.path.endsWith(':signInWithPassword')) {
    return body['password'] == 'old-pass'
        ? json(signInBody)
        : firebaseError('INVALID_LOGIN_CREDENTIALS');
  }
  if (request.url.path.endsWith(':update')) {
    return (body['password'] as String).length < 6
        ? firebaseError('WEAK_PASSWORD : Password should be at least 6')
        : json(updateBody);
  }
  return json(null, 404);
}

/// Sara signed in (a saved session, restored), with every request going
/// to [fakeFirebase].
Future<AuthProvider> saraSignedIn(List<http.Request> log) async {
  SharedPreferences.setMockInitialValues({
    AuthProvider.prefsKey: jsonEncode(
      Session(
        uid: 'uid-sara',
        email: 'sara@example.com',
        idToken: 'id-1',
        refreshToken: 'refresh-1',
        expiresAt: now.add(const Duration(hours: 1)),
      ).toJson(),
    ),
  });
  final client = MockClient((request) => fakeFirebase(request, log));
  final auth = AuthProvider(
    Services(
      db: DbApi(baseUrl: 'https://rooga-test.firebaseio.com', client: client),
      auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
    ),
    clock: FixedClock(now),
  );
  await auth.restore();
  return auth;
}

void main() {
  test('validateNewPassword', () {
    expect(validateNewPassword('', 'old'), 'Enter a new password.');
    expect(validateNewPassword('abc', 'old'), 'Use at least 6 characters.');
    expect(
      validateNewPassword('old-pass', 'old-pass'),
      'Pick a password different from the old one.',
    );
    expect(validateNewPassword('new-pass', 'old-pass'), isNull);
  });

  test('AuthApi.changePassword posts to accounts:update', () async {
    final log = <http.Request>[];
    final api = AuthApi(
      apiKey: 'test-key',
      client: MockClient((request) => fakeFirebase(request, log)),
      now: () => now,
    );
    final tokens = await api.changePassword('id-1', 'new-pass');
    expect(
      log.single.url.toString(),
      'https://identitytoolkit.googleapis.com/v1/accounts:update?key=test-key',
    );
    expect(jsonDecode(log.single.body), {
      'idToken': 'id-1',
      'password': 'new-pass',
      'returnSecureToken': true,
    });
    expect(tokens.idToken, 'id-new');
    expect(tokens.refreshToken, 'refresh-new');
    expect(tokens.expiresAt, now.add(const Duration(hours: 1)));
  });

  group('AuthProvider.changePassword', () {
    test('checks the current password, then keeps the new tokens', () async {
      final log = <http.Request>[];
      final auth = await saraSignedIn(log);

      await auth.changePassword(current: 'old-pass', newPassword: 'new-pass');

      expect(log.map((r) => r.url.path.split(':').last), [
        'signInWithPassword',
        'update',
      ]);
      expect(jsonDecode(log.first.body)['email'], 'sara@example.com');
      // The update uses the token from the fresh sign-in.
      expect(jsonDecode(log.last.body)['idToken'], 'id-checked');
      expect(auth.session!.idToken, 'id-new');
      expect(auth.session!.refreshToken, 'refresh-new');
      final saved = (await SharedPreferences.getInstance()).getString(
        AuthProvider.prefsKey,
      );
      expect(jsonDecode(saved!)['refreshToken'], 'refresh-new');
      auth.dispose();
    });

    test('a wrong current password changes nothing', () async {
      final log = <http.Request>[];
      final auth = await saraSignedIn(log);

      await expectLater(
        auth.changePassword(current: 'nope', newPassword: 'new-pass'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', AuthException.wrongPassword)
              .having(
                (e) => e.message,
                'message',
                'Your current password is wrong.',
              ),
        ),
      );
      expect(log, hasLength(1));
      expect(auth.session!.idToken, 'id-1');
      expect(auth.isSignedIn, isTrue);
      auth.dispose();
    });
  });

  group('Change password sheet', () {
    Future<List<http.Request>> pumpSheet(WidgetTester tester) async {
      final log = <http.Request>[];
      final auth = await tester.runAsync(() => saraSignedIn(log));
      usePhoneScreen(tester);
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth!,
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showChangePasswordSheet(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      return log;
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);

    Future<void> submit(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, 'Update password'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    testWidgets('checks the fields before asking Firebase', (tester) async {
      final log = await pumpSheet(tester);
      await submit(tester);
      expect(find.text('Enter your current password.'), findsOneWidget);
      expect(find.text('Enter a new password.'), findsOneWidget);

      await tester.enterText(field('Current password'), 'old-pass');
      await tester.enterText(field('New password'), 'new-pass');
      await tester.enterText(field('Confirm new password'), 'new-pazz');
      await submit(tester);
      expect(find.text('Doesn’t match the new password'), findsOneWidget);
      expect(log, isEmpty);
    });

    testWidgets('a wrong current password is shown in the sheet', (
      tester,
    ) async {
      await pumpSheet(tester);
      await tester.enterText(field('Current password'), 'wrong-pass');
      await tester.enterText(field('New password'), 'new-pass');
      await tester.enterText(field('Confirm new password'), 'new-pass');
      await submit(tester);
      expect(find.text('Your current password is wrong.'), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('success closes the sheet and says so', (tester) async {
      final log = await pumpSheet(tester);
      await tester.enterText(field('Current password'), 'old-pass');
      await tester.enterText(field('New password'), 'new-pass');
      await tester.enterText(field('Confirm new password'), 'new-pass');
      await submit(tester);
      expect(log, hasLength(2));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Password changed.'), findsOneWidget);
      // Stops the refresh timer for the new token.
      tester.element(find.byType(Scaffold)).read<AuthProvider>().dispose();
    });
  });

  group('Profile tab', () {
    testWidgets('demo: header, points and the sections', (tester) async {
      await pumpRoute(tester, Routes.profile, clock: FixedClock(now));

      expect(find.text('YOUSSEF'), findsWidgets);
      expect(find.text('@YOUSSEF'), findsOneWidget);
      expect(find.text('PLAYER SINCE SEP 2026'), findsOneWidget);
      // 240 points: two blocks of 100 are 20 EGP off.
      for (final title in [
        'Edit profile',
        'Change password',
        'Friends',
        'Rewards · 20 EGP off ready',
        'Theme',
        'About',
        'Sign out',
      ]) {
        await tester.scrollUntilVisible(find.text(title), 200);
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('v1.0.0'), findsOne);

      // The demo has no accounts, so Change password only says so.
      await tester.scrollUntilVisible(find.text('Change password'), -200);
      await tester.tap(find.text('Change password'));
      await tester.pumpAndSettle();
      expect(
        find.text('Passwords need an account (not in the demo).'),
        findsOneWidget,
      );
      expect(find.byType(BottomSheet), findsNothing);
    });

    test('AppUser reads createdAt', () {
      final user = AppUser.fromJson('u1', {
        'name': 'Sara',
        'role': 'member',
        'createdAt': '2026-09-03T10:00:00.000Z',
      });
      expect(user.createdAt, DateTime.utc(2026, 9, 3, 10));
      expect(user.toJson().containsKey('createdAt'), isFalse);
      expect(UserProvider.demoUser.createdAt, DateTime(2026, 9));
    });
  });
}

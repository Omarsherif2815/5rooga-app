import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/screens/profile/profile_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/users_api.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

final now = DateTime(2026, 11, 15, 20);
const dbUrl = 'https://rooga-test.firebaseio.com';

http.Response json(Object? body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

/// Two members, each with their own username, and Omar, whose account
/// was made before usernames.
late Map<String, Object?> database;

Map<String, Object?> freshDatabase() => {
  'users/uid-sara': {
    'name': 'Sara Hassan',
    'email': 'sara@5rooga.test',
    'role': 'member',
    'username': 'sara_h',
  },
  'users/uid-ali': {
    'name': 'Ali Mostafa',
    'email': 'ali@5rooga.test',
    'role': 'member',
    'username': 'ali_m',
  },
  'users/uid-omar': {
    'name': 'Omar Khaled',
    'email': 'omar@5rooga.test',
    'role': 'member',
  },
};

/// Writes [value] at [path]; `users/{uid}/field` goes inside that profile.
void write(String path, Object? value) {
  final parts = path.split('/');
  final parent = parts.length == 3 ? database['${parts[0]}/${parts[1]}'] : null;
  if (parent is Map) {
    parent[parts[2]] = value;
  } else {
    database[path] = value;
  }
}

String dbPath(http.Request r) =>
    r.url.path.replaceAll(RegExp(r'^/|\.json$'), '');

/// Live services (with the users service) backed by [database].
Services liveServices() {
  final client = MockClient((request) async {
    if (request.url.host == 'identitytoolkit.googleapis.com') {
      final email = (jsonDecode(request.body) as Map)['email'] as String;
      final uid = 'uid-${email.split('@').first}';
      return json({
        'localId': uid,
        'email': email,
        'idToken': 'id-$uid',
        'refreshToken': 'refresh-$uid',
        'expiresIn': '3600',
      });
    }
    final path = dbPath(request);
    if (request.method == 'PATCH' && path.isEmpty) {
      // A root PATCH (sign-up writes the profile and username this way).
      final body = Map<String, Object?>.from(jsonDecode(request.body));
      body.forEach(write);
      return json(null);
    }
    return json(database[path]);
  });
  final db = DbApi(baseUrl: dbUrl, client: client);
  return Services(
    db: db,
    auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
    users: UsersApi(db),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    database = freshDatabase();
  });

  Future<AuthProvider> showProfile(WidgetTester tester) async {
    usePhoneScreen(tester);
    final services = liveServices();
    final auth = AuthProvider(services, clock: FixedClock(now));
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      AppProviders(
        services: services,
        auth: auth,
        child: MaterialApp(theme: AppTheme.dark, home: const ProfileScreen()),
      ),
    );
    return auth;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.runAsync(pumpEventQueue);
    await tester.pumpAndSettle();
  }

  testWidgets('Profile shows the username of whoever is signed in now', (
    tester,
  ) async {
    final auth = await showProfile(tester);

    await tester.runAsync(
      () => auth.signIn(email: 'sara@5rooga.test', password: 'secret1'),
    );
    await settle(tester);
    expect(find.text('@sara_h'), findsOneWidget);

    await tester.runAsync(auth.signOut);
    await settle(tester);
    expect(find.text('@sara_h'), findsNothing);

    await tester.runAsync(
      () => auth.signIn(email: 'ali@5rooga.test', password: 'secret1'),
    );
    await settle(tester);
    expect(find.text('@ali_m'), findsOneWidget);
    expect(find.text('@sara_h'), findsNothing);
    expect(find.text('@youssef'), findsNothing);

    // A brand new account after that shows its own username too.
    await tester.runAsync(auth.signOut);
    await settle(tester);
    await tester.runAsync(
      () => auth.signUp(
        name: 'Mariam Adel',
        username: 'mariam_a',
        email: 'mariam@5rooga.test',
        password: 'secret1',
      ),
    );
    await settle(tester);
    expect(find.text('@mariam_a'), findsOneWidget);
    expect(find.text('@ali_m'), findsNothing);

    await tester.runAsync(auth.signOut);
    await settle(tester);
  });

  testWidgets('An older account shows its username once it picks one', (
    tester,
  ) async {
    final auth = await showProfile(tester);

    await tester.runAsync(
      () => auth.signIn(email: 'omar@5rooga.test', password: 'secret1'),
    );
    await settle(tester);
    expect(auth.needsProfile, isTrue);
    expect(find.text('Omar Khaled'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^@')), findsNothing);

    // The profile step adds the username; Profile shows it straight away.
    await tester.runAsync(
      () => auth.completeProfile(name: 'Omar Khaled', username: 'omar_k'),
    );
    await settle(tester);
    expect(auth.needsProfile, isFalse);
    expect(find.text('@omar_k'), findsOneWidget);

    await tester.runAsync(auth.signOut);
    await settle(tester);
  });
}

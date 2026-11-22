import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/screens/profile/profile_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/users_api.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const dbUrl = 'https://rooga-test.firebaseio.com';
final now = DateTime(2026, 11, 15, 20);

http.Response json(Object? body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

Session sessionFor(String uid) => Session(
  uid: uid,
  email: '$uid@5rooga.test',
  idToken: 'tok',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
);

/// The database: Sara has a profile, a friend and 316 points.
final database = <String, Object?>{
  'users/uid-sara': {
    'name': 'Sara Hassan',
    'email': 'sara@5rooga.test',
    'role': 'member',
    'username': 'sara',
    'friends': {
      'uid-omar': {'name': 'Omar'},
    },
  },
  'loyalty/uid-sara': {'points': 316},
};

String dbPath(http.Request r) =>
    r.url.path.replaceAll(RegExp(r'^/|\.json$'), '');

/// A users service backed by [database]; every request goes to [requests].
UsersApi usersApi(List<http.Request> requests) {
  final client = MockClient((request) async {
    requests.add(request);
    return json(database[dbPath(request)]);
  });
  return UsersApi(DbApi(baseUrl: dbUrl, client: client));
}

/// Lets the microtask and the (mock) requests finish.
Future<void> settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('demo is Youssef with 240 points and the fake friends', () {
    final user = UserProvider();
    expect(user.user.firstName, 'Youssef');
    expect(user.points, 240);
    expect(user.friends, FakeData.friends);

    // Sessions change nothing in demo.
    user.useSession(sessionFor('uid-sara'));
    user.useSession(null);
    expect(user.user.id, 'youssef');
  });

  test('applyPoints takes off the used points and adds the earned', () {
    final user = UserProvider()..applyPoints(used: 200, earned: 76);
    expect(user.points, 116);
  });

  test('live: loads the profile, friends and points after sign-in', () async {
    final requests = <http.Request>[];
    final user = UserProvider(usersApi(requests));
    expect(user.user.name, '');
    expect(user.points, 0);
    expect(user.friends, isEmpty);

    user.useSession(sessionFor('uid-sara'));
    // Nothing happens during the build that called useSession.
    expect(requests, isEmpty);
    await settle();

    expect(user.user.name, 'Sara Hassan');
    expect(user.user.firstName, 'Sara');
    expect(user.user.username, 'sara');
    expect(user.points, 316);
    expect([for (final f in user.friends) f.name], ['Omar']);
    expect(
      [for (final r in requests) dbPath(r)],
      // The people list is updated once the profile is known.
      [
        'users/uid-sara',
        'loyalty/uid-sara',
        'friendRequests/uid-sara',
        'people/uid-sara',
      ],
    );
  });

  test('live: no loyalty entry yet means 0 points', () async {
    database['users/uid-ali'] = {'name': 'Ali', 'role': 'member'};
    addTearDown(() => database.remove('users/uid-ali'));
    final user = UserProvider(usersApi([]));
    user.useSession(sessionFor('uid-ali'));
    await settle();
    expect(user.user.name, 'Ali');
    expect(user.points, 0);
  });

  test('live: the same user again does not reload', () async {
    final requests = <http.Request>[];
    final user = UserProvider(usersApi(requests));
    user.useSession(sessionFor('uid-sara'));
    await settle();
    user.useSession(sessionFor('uid-sara'));
    await settle();
    // Profile, points, requests and the people list: once, not twice.
    expect(requests, hasLength(4));
  });

  test('live: sign-out empties everything', () async {
    final user = UserProvider(usersApi([]));
    user.useSession(sessionFor('uid-sara'));
    await settle();
    user.useSession(null);
    await settle();
    expect(user.user.name, '');
    expect(user.points, 0);
    expect(user.friends, isEmpty);
  });

  test('live: a missing profile loads again once it is written', () async {
    final requests = <http.Request>[];
    final user = UserProvider(usersApi(requests));
    user.useSession(sessionFor('uid-new'));
    await settle();
    expect(user.user.name, '');
    expect(user.user.email, 'uid-new@5rooga.test');

    database['users/uid-new'] = {'name': 'Mariam', 'role': 'member'};
    addTearDown(() => database.remove('users/uid-new'));
    user.useSession(sessionFor('uid-new'));
    await settle();
    expect(user.user.name, 'Mariam');
    expect(requests, hasLength(6));
  });

  test('live: an error keeps what is shown and says why', () async {
    final user = UserProvider(
      UsersApi(
        DbApi(
          baseUrl: dbUrl,
          client: MockClient((_) async => throw http.ClientException('off')),
        ),
      ),
    );
    user.useSession(sessionFor('uid-sara'));
    await settle();
    expect(user.loadError, isNotNull);
    expect(user.loading, isFalse);
  });

  test('live: a new user shows their session at once, venue included', () {
    final user = UserProvider(usersApi([]));
    final manager = Session(
      uid: 'uid-mariam',
      email: 'mariam@5rooga.test',
      idToken: 'tok',
      refreshToken: 'refresh',
      expiresAt: now.add(const Duration(hours: 1)),
      role: UserRole.venueManager,
      venueId: 'koshary-lab',
    );
    var notified = 0;
    user.addListener(() => notified++);

    user.useSession(manager);

    // Before any microtask: never the demo venue, never the previous user.
    expect(user.user.id, 'uid-mariam');
    expect(user.user.venueId, 'koshary-lab');
    expect(user.user.role, UserRole.venueManager);
    expect(notified, 0, reason: 'never notifies during a build');
    user.dispose();
  });

  test('live: a profile that has not loaded still follows the venue', () async {
    // The first load fails (offline), then the admin links a venue.
    final user = UserProvider(
      UsersApi(
        DbApi(
          baseUrl: dbUrl,
          client: MockClient((_) async => throw http.ClientException('off')),
        ),
      ),
    );
    final session = sessionFor('uid-sara');
    user.useSession(session);
    await settle();
    expect(user.loadError, isNotNull);

    user.useSession(session.copyWith(venueId: 'koshary-lab'));
    expect(user.user.venueId, 'koshary-lab');
    await settle();
    // The reload failed again, and the venue stays.
    expect(user.user.venueId, 'koshary-lab');
    user.dispose();
  });

  testWidgets('live: a failed load shows Retry on Profile, which reloads', (
    tester,
  ) async {
    usePhoneScreen(tester);
    SharedPreferences.setMockInitialValues({
      AuthProvider.prefsKey: jsonEncode(sessionFor('uid-sara').toJson()),
    });
    var offline = true;
    final client = MockClient((r) async {
      if (offline) throw http.ClientException('offline');
      return json(database[dbPath(r)]);
    });
    final db = DbApi(baseUrl: dbUrl, client: client);
    final services = Services(
      db: db,
      auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
      users: UsersApi(db),
    );
    final auth = AuthProvider(services, clock: FixedClock(now));
    addTearDown(auth.dispose);
    await tester.runAsync(auth.restore);

    await tester.pumpWidget(
      AppProviders(
        services: services,
        auth: auth,
        clock: FixedClock(now),
        child: MaterialApp(theme: AppTheme.dark, home: const ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    const message =
        "Couldn't load your profile and points. Check your connection.";
    expect(find.text(message), findsOneWidget);

    offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text(message), findsNothing);
    expect(find.text('SARA HASSAN'), findsOneWidget);
    expect(find.textContaining('316'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live Profile shows the real name and the loyalty balance', (
    tester,
  ) async {
    usePhoneScreen(tester);
    SharedPreferences.setMockInitialValues({
      AuthProvider.prefsKey: jsonEncode(sessionFor('uid-sara').toJson()),
    });
    // Profile reads wait here until the test lets them through.
    Completer<void>? gate;
    final client = MockClient((r) async {
      await gate?.future;
      return json(database[dbPath(r)]);
    });
    final db = DbApi(baseUrl: dbUrl, client: client);
    final services = Services(
      db: db,
      auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
      users: UsersApi(db),
    );
    final auth = AuthProvider(services, clock: FixedClock(now));
    addTearDown(auth.dispose);
    await tester.runAsync(auth.restore);

    gate = Completer<void>();
    await tester.pumpWidget(
      AppProviders(
        services: services,
        auth: auth,
        clock: FixedClock(now),
        child: MaterialApp(theme: AppTheme.dark, home: const ProfileScreen()),
      ),
    );
    await tester.pump();
    // Still loading: a spinner, not a blank name and 0 points.
    expect(find.bySemanticsLabel('Loading your profile'), findsOneWidget);
    expect(find.textContaining('0'), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('SARA HASSAN'), findsOneWidget);
    expect(find.text('YOUSSEF'), findsNothing);
    expect(find.textContaining('316'), findsWidgets);
  });
}

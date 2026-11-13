import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/venues_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

final now = DateTime(2026, 11, 15, 20);
const dbUrl = 'https://rooga-test.firebaseio.com';

http.Response json(Object? body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

/// The database as it is after the seed is imported: only Café Nile.
final seed = <String, Object?>{
  'venues': {'cafe-nile': FakeData.cafeNile.toJson()},
  'menus': {'cafe-nile': FakeData.cafeNile.menuToJson()},
  'users/uid-sara': {'name': 'Sara', 'role': 'member'},
  'users/uid-omar': {
    'name': 'Omar',
    'role': 'venueManager',
    'venueId': 'cafe-nile',
  },
  'users/uid-mariam': {'name': 'Mariam', 'role': 'venueManager'},
};

/// The database path of a REST request, e.g. `venues` or `users/uid-sara`.
String dbPath(http.Request r) =>
    r.url.path.replaceAll(RegExp(r'^/|\.json$'), '');

/// Live services backed by [seed]. Sara, Omar and Mariam can sign in.
Services liveServices(List<http.Request> requests) {
  final client = MockClient((request) async {
    requests.add(request);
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
    return json(seed[dbPath(request)]);
  });
  final db = DbApi(baseUrl: dbUrl, client: client);
  return Services(
    db: db,
    auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
    venues: VenuesApi(db),
  );
}

/// Shows how many venues there are, so a test can see them load and clear.
class VenueCount extends StatelessWidget {
  const VenueCount({super.key});

  @override
  Widget build(BuildContext context) {
    final venues = context.watch<VenuesProvider>();
    return Text('${venues.venues.length} venues');
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AppProviders follows the session', () {
    testWidgets('venues load after sign-in and clear after sign-out', (
      tester,
    ) async {
      final requests = <http.Request>[];
      final services = liveServices(requests);
      final auth = AuthProvider(services, clock: FixedClock(now));
      addTearDown(auth.dispose);

      await tester.pumpWidget(
        AppProviders(
          services: services,
          auth: auth,
          child: const MaterialApp(home: Scaffold(body: VenueCount())),
        ),
      );
      await tester.pumpAndSettle();

      // Signed out: nothing is read (the rules would refuse it anyway), and
      // a live build never shows the fake venues.
      expect(auth.isSignedIn, isFalse);
      expect(requests, isEmpty);
      expect(find.text('0 venues'), findsOneWidget);

      await tester.runAsync(
        () => auth.signIn(email: 'sara@example.com', password: 'secret1'),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('1 venues'), findsOneWidget);
      final venueReads = requests.where((r) => dbPath(r) == 'venues');
      expect(venueReads, hasLength(1));
      // Read with the new token, after the session existed.
      expect(venueReads.single.url.queryParameters['auth'], 'id-uid-sara');

      await tester.runAsync(auth.signOut);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(auth.isSignedIn, isFalse);
      expect(find.text('0 venues'), findsOneWidget);

      // Someone else signs in: the venues load again for them.
      await tester.runAsync(
        () => auth.signIn(email: 'omar@example.com', password: 'secret1'),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('1 venues'), findsOneWidget);
      expect(requests.where((r) => dbPath(r) == 'venues'), hasLength(2));
      await tester.runAsync(auth.signOut);
      await tester.pumpAndSettle();
    });

    testWidgets('demo mode reads nothing and keeps the fake venues', (
      tester,
    ) async {
      await tester.pumpWidget(
        const AppProviders(
          child: MaterialApp(home: Scaffold(body: VenueCount())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('${FakeData.venues.length} venues'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a database without Auth is demo: fake venues, no reads', (
      tester,
    ) async {
      final db = DbApi(
        baseUrl: dbUrl,
        client: MockClient((_) async => fail('no request expected')),
      );
      final services = Services(db: db, venues: VenuesApi(db));
      expect(services.isDemo, isTrue);

      await tester.pumpWidget(
        AppProviders(
          services: services,
          child: const MaterialApp(home: Scaffold(body: VenueCount())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();

      expect(find.text('${FakeData.venues.length} venues'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('VenuesProvider.useSession', () {
    Session session(String uid) => Session(
      uid: uid,
      email: '$uid@example.com',
      idToken: 'id',
      refreshToken: 'refresh',
      expiresAt: now,
    );

    test('does not notify right away, then loads once per user', () async {
      final requests = <http.Request>[];
      final venues = VenuesProvider(null, liveServices(requests).venues);
      var notified = 0;
      venues.addListener(() => notified++);

      venues.useSession(session('uid-sara'));
      expect(notified, 0, reason: 'never notifies during a build');
      await pumpEventQueue();
      expect(venues.venues, hasLength(1));

      // The same user again (e.g. a new token) changes nothing.
      venues.useSession(session('uid-sara'));
      await pumpEventQueue();
      expect(requests.where((r) => dbPath(r) == 'venues'), hasLength(1));

      venues.useSession(null);
      await pumpEventQueue();
      expect(venues.venues, isEmpty);
    });

    test('a load that finishes after sign-out is dropped', () async {
      final answer = Completer<http.Response>();
      final db = DbApi(
        baseUrl: dbUrl,
        client: MockClient((request) {
          if (dbPath(request) == 'venues') return answer.future;
          return Future.value(json(seed[dbPath(request)]));
        }),
      );
      final venues = VenuesProvider(null, VenuesApi(db));

      venues.useSession(session('uid-sara'));
      await pumpEventQueue();
      expect(venues.loading, isTrue);

      venues.useSession(null);
      await pumpEventQueue();
      answer.complete(json(seed['venues']));
      await pumpEventQueue();

      expect(venues.venues, isEmpty);
      expect(venues.loading, isFalse);
    });

    test('a load that started before addVenue keeps the new venue', () async {
      final answer = Completer<http.Response>();
      final db = DbApi(
        baseUrl: dbUrl,
        client: MockClient((request) {
          if (dbPath(request) == 'venues') return answer.future;
          return Future.value(json(seed[dbPath(request)]));
        }),
      );
      final venues = VenuesProvider(null, VenuesApi(db));
      venues.useSession(session('uid-mariam'));
      await pumpEventQueue();
      expect(venues.loading, isTrue);

      // The manager creates her venue while the first load still runs.
      const created = Venue(
        id: 'venue-mariam',
        name: 'Corniche Corner',
        area: 'Maadi',
        kind: VenueKind.cafe,
      );
      venues.addVenue(created);
      // The load read the database before the venue was written.
      answer.complete(json(seed['venues']));
      await pumpEventQueue();

      expect(venues.loading, isFalse);
      expect(venues.loaded, isTrue);
      expect(venues.tryById('venue-mariam'), isNotNull);
      expect(venues.tryById('cafe-nile'), isNotNull);
      expect(venues.venues.map((v) => v.name), [
        'Café Nile',
        'Corniche Corner',
      ]);

      // Sign-out forgets it.
      venues.useSession(null);
      await pumpEventQueue();
      expect(venues.venues, isEmpty);
    });

    test('a microtask after dispose does nothing', () async {
      final venues = VenuesProvider(null, liveServices([]).venues);
      venues.useSession(session('uid-sara'));
      venues.dispose();
      await pumpEventQueue();
    });
  });

  group('initialRouteFor', () {
    test('demo starts on Welcome', () {
      expect(initialRouteFor(AuthProvider.demo()), Routes.auth);
    });

    test('signed out starts on Welcome; members on Home; managers on '
        'their venue', () async {
      final auth = AuthProvider(liveServices([]), clock: FixedClock(now));
      expect(initialRouteFor(auth), Routes.auth);

      await auth.signIn(email: 'sara@example.com', password: 'secret1');
      expect(initialRouteFor(auth), Routes.home);

      await auth.signIn(email: 'omar@example.com', password: 'secret1');
      expect(initialRouteFor(auth), Routes.manage);

      // A manager who has not linked a venue yet starts on the setup.
      await auth.signIn(email: 'mariam@example.com', password: 'secret1');
      expect(initialRouteFor(auth), Routes.manageSetup);
      await auth.signOut();
      auth.dispose();
    });
  });
}

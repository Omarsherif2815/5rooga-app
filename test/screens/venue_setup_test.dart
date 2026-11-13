import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/venue/venue_setup_screen.dart';
import 'package:rooga/screens/venue/venue_shell.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/users_api.dart';
import 'package:rooga/services/venues_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

final now = DateTime(2026, 11, 15, 20);
const dbUrl = 'https://rooga-test.firebaseio.com';
const uid = 'uid-omar';

/// A venue manager who has just signed up: no venue yet.
final newManager = Session(
  uid: uid,
  email: 'omar@example.com',
  idToken: 'id',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
  role: UserRole.venueManager,
);

http.Response json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// A fake Firebase: the manager's profile, the claims in [claimed], and
/// every root PATCH recorded in [patches]. With [refuse] every PATCH gets
/// the rules' 401 (as when someone else claimed the venue first).
class FakeFirebase {
  FakeFirebase({
    Map<String, String>? claimed,
    this.refuse = false,
    this.profileVenue,
    List<Venue>? venues,
    this.venuesDown = false,
  }) : claimed = claimed ?? {},
       venues = venues ?? FakeData.venues;

  final Map<String, String> claimed;
  final bool refuse;

  /// `users/{uid}/venueId` on the server (e.g. a claim whose answer was
  /// lost), or null.
  final String? profileVenue;

  /// The venues in the database.
  final List<Venue> venues;

  /// When true, reading `venues` fails (503) until it is set to false.
  bool venuesDown;
  final patches = <Map<String, dynamic>>[];

  Future<http.Response> handle(http.Request r) async {
    if (r.url.host == 'securetoken.googleapis.com') {
      return json({
        'id_token': 'id2',
        'refresh_token': 'refresh2',
        'expires_in': '3600',
        'user_id': uid,
      });
    }
    final path = r.url.path;
    if (r.method == 'PATCH' && path == '/.json') {
      if (refuse) {
        // The claim lost: someone else's is there now.
        claimed['cafe-nile'] = 'someone-else';
        return json({'error': 'Permission denied'}, 401);
      }
      patches.add(jsonDecode(r.body) as Map<String, dynamic>);
      return json(jsonDecode(r.body));
    }
    if (r.method == 'GET') {
      return switch (path) {
        '/venueManagers.json' => json(claimed),
        '/users/$uid.json' => json({
          'name': 'Omar',
          'email': 'omar@example.com',
          'role': 'venueManager',
          'venueId': ?profileVenue,
        }),
        // The seed: the fake venues, with the same ids.
        '/venues.json' =>
          venuesDown
              ? json({'error': 'down'}, 503)
              : json({for (final v in venues) v.id: v.toJson()}),
        '/menus.json' => json({for (final v in venues) v.id: v.menuToJson()}),
        _ => json(null),
      };
    }
    fail('Unexpected request: ${r.method} ${r.url}');
  }
}

/// Opens `/manage/setup` in live mode, signed in as [newManager].
Future<AuthProvider> openSetup(
  WidgetTester tester,
  FakeFirebase firebase, {
  ThemeMode mode = ThemeMode.light,
}) async {
  SharedPreferences.setMockInitialValues({
    AuthProvider.prefsKey: jsonEncode(newManager.toJson()),
  });
  final client = MockClient(firebase.handle);
  final db = DbApi(baseUrl: dbUrl, client: client);
  final services = Services(
    db: db,
    auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
    users: UsersApi(db),
    venues: VenuesApi(db),
  );
  final auth = AuthProvider(services, clock: FixedClock(now));
  await auth.restore();
  await pumpRoute(
    tester,
    Routes.manageSetup,
    services: services,
    auth: auth,
    mode: mode,
  );
  return auth;
}

Future<void> finish(WidgetTester tester, AuthProvider auth) async {
  await tester.pumpWidget(const SizedBox());
  auth.dispose();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

bool canGoBack(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first).canPop();

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('lists only the venues without a manager', (tester) async {
    final firebase = FakeFirebase(
      claimed: {'sakia-rooftop': 'uid-1', 'strike-alley': 'uid-2'},
    );
    final auth = await openSetup(tester, firebase);

    expect(find.byType(VenueSetupScreen), findsOneWidget);
    expect(find.text('Café Nile'), findsOneWidget);
    expect(find.text('The Locked Room'), findsOneWidget);
    expect(find.text('Sakia Rooftop'), findsNothing);
    expect(find.text('Strike Alley Maadi'), findsNothing);
    expect(tester.takeException(), isNull);
    await finish(tester, auth);
  });

  testWidgets('claiming Café Nile links it and opens /manage', (tester) async {
    final firebase = FakeFirebase();
    final auth = await openSetup(tester, firebase);

    await tapText(tester, 'Café Nile');
    expect(find.text('Claim Café Nile?'), findsOneWidget);
    await tapText(tester, 'Claim Café Nile');

    expect(firebase.patches, [
      {'venueManagers/cafe-nile': uid, 'users/$uid/venueId': 'cafe-nile'},
    ]);
    expect(auth.session?.venueId, 'cafe-nile');
    final prefs = await SharedPreferences.getInstance();
    final saved = Session.fromJson(
      jsonDecode(prefs.getString(AuthProvider.prefsKey)!)
          as Map<String, dynamic>,
    );
    expect(saved.venueId, 'cafe-nile');

    expect(find.byType(VenueShell), findsOneWidget);
    expect(find.text('Café Nile · venue manager'), findsOneWidget);
    expect(canGoBack(tester), isFalse);
    expect(tester.takeException(), isNull);
    await finish(tester, auth);
  });

  testWidgets('Cancel in the dialog writes nothing', (tester) async {
    final firebase = FakeFirebase();
    final auth = await openSetup(tester, firebase);

    await tapText(tester, 'Café Nile');
    await tapText(tester, 'Cancel');

    expect(firebase.patches, isEmpty);
    expect(auth.session?.venueId, isNull);
    expect(find.byType(VenueSetupScreen), findsOneWidget);
    await finish(tester, auth);
  });

  testWidgets('a claim someone else won says so and stays', (tester) async {
    final firebase = FakeFirebase(refuse: true);
    final auth = await openSetup(tester, firebase);

    await tapText(tester, 'Café Nile');
    await tapText(tester, 'Claim Café Nile');

    expect(find.text('Café Nile already has a manager.'), findsOneWidget);
    expect(auth.session?.venueId, isNull);
    expect(find.byType(VenueSetupScreen), findsOneWidget);
    // The list is read again: Café Nile is gone.
    expect(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text('Café Nile'),
      ),
      findsNothing,
    );
    await finish(tester, auth);
  });

  testWidgets('adding a venue that is not listed', (tester) async {
    final firebase = FakeFirebase();
    final auth = await openSetup(tester, firebase);

    await tapText(tester, "My venue isn't listed");
    await tapText(tester, 'Add venue');
    expect(find.text("Enter your venue's name."), findsOneWidget);
    expect(find.text('Enter the area, e.g. Zamalek.'), findsOneWidget);
    expect(firebase.patches, isEmpty);

    await tester.enterText(find.byKey(const Key('venueName')), 'Koshary Lab');
    await tester.enterText(find.byKey(const Key('venueArea')), ' Dokki ');
    await tapText(tester, 'Café');
    await tapText(tester, 'Add venue');

    final patch = firebase.patches.single;
    final id = auth.session!.venueId!;
    expect(id, hasLength(20));
    expect(patch, {
      'venues/$id': {
        'name': 'Koshary Lab',
        'area': 'Dokki',
        'kind': 'cafe',
        'needsPreorder': false,
        'deposit': 0,
      },
      'venueManagers/$id': uid,
      'users/$uid/venueId': id,
    });

    // The new venue's own pages, not Café Nile's.
    expect(find.byType(VenueShell), findsOneWidget);
    expect(find.text('Koshary Lab · venue manager'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester, auth);
  });

  testWidgets('a failed venues load says so; Retry loads them', (tester) async {
    final firebase = FakeFirebase(venuesDown: true);
    final auth = await openSetup(tester, firebase);

    // Never the fake venues instead.
    expect(
      find.text("Couldn't load the venues. Check your connection."),
      findsOneWidget,
    );
    expect(find.text('Café Nile'), findsNothing);

    firebase.venuesDown = false;
    await tapText(tester, 'Retry');
    expect(find.text('Café Nile'), findsOneWidget);
    expect(
      find.text("Couldn't load the venues. Check your connection."),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await finish(tester, auth);
  });

  testWidgets('an empty database lists no venues', (tester) async {
    final auth = await openSetup(tester, FakeFirebase(venues: const []));
    expect(
      find.text('No venues are listed yet. Add yours below.'),
      findsOneWidget,
    );
    expect(find.text('Café Nile'), findsNothing);
    await finish(tester, auth);
  });

  testWidgets('a claim that already landed (answer lost) opens the venue', (
    tester,
  ) async {
    // The server already has the claim; this phone never heard back, so
    // the rules refuse the second one.
    final firebase = FakeFirebase(refuse: true, profileVenue: 'cafe-nile');
    final auth = await openSetup(tester, firebase);

    await tapText(tester, 'Café Nile');
    await tapText(tester, 'Claim Café Nile');

    expect(auth.session?.venueId, 'cafe-nile');
    expect(find.text('Café Nile already has a manager.'), findsNothing);
    expect(find.byType(VenueShell), findsOneWidget);
    expect(find.text('Café Nile · venue manager'), findsOneWidget);
    expect(canGoBack(tester), isFalse);
    await finish(tester, auth);
  });

  testWidgets('works in dark mode', (tester) async {
    final auth = await openSetup(tester, FakeFirebase(), mode: ThemeMode.dark);
    expect(find.text('Venues without a manager'), findsOneWidget);
    await tapText(tester, "My venue isn't listed");
    expect(find.text('Add your venue'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester, auth);
  });

  testWidgets('demo: every venue is listed and nothing is fetched', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.manageSetup);
    expect(find.text('Café Nile'), findsOneWidget);
    expect(find.text('Sakia Rooftop'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('UserProvider follows the session venue', () {
    test('the same user claiming a venue gets its id', () async {
      final users = UserProvider(
        UsersApi(
          DbApi(
            baseUrl: dbUrl,
            client: MockClient((r) async {
              if (r.url.path == '/users/$uid.json') {
                return json({'name': 'Omar', 'role': 'venueManager'});
              }
              return json(null);
            }),
          ),
        ),
      );
      users.useSession(newManager);
      await pumpEventQueue();
      expect(users.user.venueId, isNull);

      var notified = 0;
      users.addListener(() => notified++);
      users.useSession(newManager.copyWith(venueId: 'cafe-nile'));
      expect(users.user.venueId, 'cafe-nile');
      expect(notified, 0, reason: 'never notifies during a build');
      await pumpEventQueue();
      expect(notified, 1);
      users.dispose();
    });
  });
}

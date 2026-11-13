import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/screens/new_outing/new_outing_screen.dart';
import 'package:rooga/screens/outing/edit_outing_sheet.dart';
import 'package:rooga/screens/profile/profile_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/users_api.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/outings.dart';
import '../helpers.dart';

const dbUrl = 'https://rooga-test.firebaseio.com';
final now = DateTime(2026, 11, 15, 20);

final session = Session(
  uid: 'uid-sara',
  email: 'sara@5rooga.test',
  idToken: 'tok',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
);

http.Response json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

String dbPath(http.Request r) =>
    r.url.path.replaceAll(RegExp(r'^/|\.json$'), '');

/// A database where Sara (code ABCDEF) has [friends], Omar Khaled has the
/// code H4TR9B and Ali Hassan has 7MNPQR. Every request goes to
/// [requests]; PATCHes answer with [patchStatus].
MockClient database(
  List<http.Request> requests, {
  Map<String, Object?> friends = const {},
  int patchStatus = 200,
  bool Function()? offline,
}) => MockClient((request) async {
  requests.add(request);
  if (offline?.call() ?? false) throw http.ClientException('offline');
  if (request.method == 'PATCH') {
    return json(jsonDecode(request.body), patchStatus);
  }
  return json(switch (dbPath(request)) {
    'users/uid-sara' => {
      'name': 'Sara Hassan',
      'email': 'sara@5rooga.test',
      'role': 'member',
      'friendCode': 'ABCDEF',
      if (friends.isNotEmpty) 'friends': friends,
    },
    'friendCodes/ABCDEF' => {'uid': 'uid-sara', 'name': 'Sara Hassan'},
    'friendCodes/H4TR9B' => {'uid': 'uid-omar', 'name': 'Omar Khaled'},
    'friendCodes/7MNPQR' => {'uid': 'uid-ali', 'name': 'Ali Hassan'},
    _ => null,
  });
});

/// Lets the microtask and the (mock) requests finish.
Future<void> settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

List<http.Request> patches(List<http.Request> requests) => [
  for (final r in requests)
    if (r.method == 'PATCH') r,
];

void main() {
  group('UsersApi', () {
    UsersApi api(List<http.Request> requests) => UsersApi(
      DbApi(baseUrl: dbUrl, token: 'tok', client: database(requests)),
    );

    test('lookupCode reads one code and finds its owner', () async {
      final requests = <http.Request>[];
      final owner = await api(requests).lookupCode('H4TR9B');
      expect(owner, (uid: 'uid-omar', name: 'Omar Khaled'));
      expect(requests.single.method, 'GET');
      expect(requests.single.url.path, '/friendCodes/H4TR9B.json');
      expect(requests.single.url.queryParameters['auth'], 'tok');
    });

    test('lookupCode is null when no one has the code', () async {
      expect(await api([]).lookupCode('ZZZZZZ'), isNull);
    });

    test(
      'lookupCode finds your own code too (the provider refuses it)',
      () async {
        expect(await api([]).lookupCode('ABCDEF'), (
          uid: 'uid-sara',
          name: 'Sara Hassan',
        ));
      },
    );

    test('addFriend patches users/{me}/friends/{uid}', () async {
      final requests = <http.Request>[];
      await api(requests).addFriend('uid-sara', 'uid-omar', 'Omar');
      expect(requests.single.method, 'PATCH');
      expect(requests.single.url.path, '/users/uid-sara/friends/uid-omar.json');
      expect(jsonDecode(requests.single.body), {'name': 'Omar'});
    });

    test('normalizeCode tidies what was typed and refuses non-codes', () {
      expect(UsersApi.normalizeCode('h4tr9b'), 'H4TR9B');
      expect(UsersApi.normalizeCode(' H4T R9B '), 'H4TR9B');
      expect(UsersApi.normalizeCode('H4T-R9B'), 'H4TR9B');
      expect(UsersApi.normalizeCode('H4TR9'), isNull);
      expect(UsersApi.normalizeCode('H4TR9BX'), isNull);
      // Codes never use O, I, 0 or 1; nor characters a path can't hold.
      expect(UsersApi.normalizeCode('H4TR0B'), isNull);
      expect(UsersApi.normalizeCode('H4TROB'), isNull);
      expect(UsersApi.normalizeCode('H4T/9B'), isNull);
      expect(UsersApi.normalizeCode(''), isNull);
    });
  });

  group('UserProvider.addFriend', () {
    Future<(UserProvider, List<http.Request>)> signedIn({
      Map<String, Object?> friends = const {},
      int patchStatus = 200,
    }) async {
      final requests = <http.Request>[];
      final user = UserProvider(
        UsersApi(
          DbApi(
            baseUrl: dbUrl,
            client: database(
              requests,
              friends: friends,
              patchStatus: patchStatus,
            ),
          ),
        ),
      )..useSession(session);
      await settle();
      requests.clear();
      return (user, requests);
    }

    test('found: writes the friend and adds them, sorted by name', () async {
      final (user, requests) = await signedIn(
        friends: {
          'uid-mariam': {'name': 'Mariam'},
        },
      );
      var notified = 0;
      user.addListener(() => notified++);

      final friend = await user.addFriend('h4tr9b');

      expect(friend.id, 'uid-omar');
      expect(friend.name, 'Omar', reason: 'first name, like the organizer');
      expect(
        [for (final r in requests) dbPath(r)],
        ['friendCodes/H4TR9B', 'users/uid-sara/friends/uid-omar'],
      );
      expect(jsonDecode(patches(requests).single.body), {'name': 'Omar'});
      expect([for (final f in user.friends) f.name], ['Mariam', 'Omar']);
      expect([for (final f in user.friends) f.colorIndex], [1, 2]);
      expect(notified, 1);
    });

    test('not found: says so and writes nothing', () async {
      final (user, requests) = await signedIn();
      await expectLater(
        user.addFriend('ZZZZZZ'),
        throwsA(
          isA<FriendCodeException>().having(
            (e) => e.message,
            'message',
            'No one has that code',
          ),
        ),
      );
      expect(patches(requests), isEmpty);
      expect(user.friends, isEmpty);
    });

    test('own code: refused before any request', () async {
      final (user, requests) = await signedIn();
      await expectLater(
        user.addFriend('abcdef'),
        throwsA(
          isA<FriendCodeException>().having(
            (e) => e.message,
            'message',
            "That's your own code",
          ),
        ),
      );
      expect(requests, isEmpty);
    });

    test('own code found by the lookup is refused too', () async {
      // The profile hasn't loaded (no friendCode yet), so only the lookup
      // can tell.
      final requests = <http.Request>[];
      final user = UserProvider(
        UsersApi(
          DbApi(
            baseUrl: dbUrl,
            client: MockClient((r) async {
              requests.add(r);
              return json(switch (dbPath(r)) {
                'friendCodes/ABCDEF' => {'uid': 'uid-sara', 'name': 'Sara'},
                _ => null,
              });
            }),
          ),
        ),
      )..useSession(session);
      await settle();
      expect(user.user.friendCode, isNull);

      await expectLater(
        user.addFriend('ABCDEF'),
        throwsA(isA<FriendCodeException>()),
      );
      expect(patches(requests), isEmpty);
    });

    test('a friend already in the list is returned, nothing written', () async {
      final (user, requests) = await signedIn(
        friends: {
          'uid-omar': {'name': 'Omar'},
        },
      );
      final friend = await user.addFriend('H4TR9B');
      expect(friend.id, 'uid-omar');
      expect(patches(requests), isEmpty);
      expect(user.friends, hasLength(1));
    });

    test(
      'a code with the wrong letters is refused without a request',
      () async {
        final (user, requests) = await signedIn();
        await expectLater(
          user.addFriend('OOPS'),
          throwsA(isA<FriendCodeException>()),
        );
        expect(requests, isEmpty);
      },
    );

    test('a refused write throws and adds no one', () async {
      final (user, _) = await signedIn(patchStatus: 403);
      await expectLater(user.addFriend('H4TR9B'), throwsA(isA<DbException>()));
      expect(user.friends, isEmpty);
    });

    test('demo: the fake friends, and no code belongs to anyone', () async {
      final user = UserProvider();
      expect(user.friends, FakeData.friends);
      expect(user.user.friendCode, 'K7P2QX');
      await expectLater(
        user.addFriend('K7P2QX'),
        throwsA(
          isA<FriendCodeException>().having(
            (e) => e.message,
            'message',
            "That's your own code",
          ),
        ),
      );
      await expectLater(
        user.addFriend('H4TR9B'),
        throwsA(
          isA<FriendCodeException>().having(
            (e) => e.message,
            'message',
            'No one has that code',
          ),
        ),
      );
      expect(user.friends, FakeData.friends);
    });
  });

  group('Profile friend code card (demo)', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('shows the code and copies it (${mode.name})', (
        tester,
      ) async {
        final copied = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied.add((call.arguments as Map)['text'] as String);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await pumpRoute(tester, '/profile', mode: mode);

        expect(find.text('YOUR FRIEND CODE'), findsOneWidget);
        expect(find.text('K7P2QX'), findsOneWidget);
        expect(find.text('4 friends you can invite.'), findsOneWidget);

        await tester.tap(find.text('Copy'));
        await tester.pumpAndSettle();
        expect(copied, ['K7P2QX']);
        expect(find.text('Friend code copied.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    Future<void> tryCode(WidgetTester tester, String code) async {
      await tester.enterText(find.byType(TextField), code);
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
    }

    testWidgets('the Add a friend dialog shows each error under the field', (
      tester,
    ) async {
      await pumpRoute(tester, '/profile', mode: ThemeMode.dark);
      await tester.tap(find.text('Add a friend'));
      await tester.pumpAndSettle();
      expect(find.text('Friend code'), findsOneWidget);

      await tryCode(tester, 'k7p2qx');
      expect(find.text("That's your own code"), findsOneWidget);

      await tryCode(tester, 'H4TR9B');
      expect(find.text('No one has that code'), findsOneWidget);
      expect(find.text("That's your own code"), findsNothing);

      await tryCode(tester, 'AB');
      expect(
        find.text('A friend code has 6 letters and numbers, like H4TR9B'),
        findsOneWidget,
      );

      // Typing clears the error; Cancel closes without adding anyone.
      await tester.enterText(find.byType(TextField), 'H4T');
      await tester.pump();
      expect(find.textContaining('6 letters'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Friend code'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('demo pickers still list the fake friends', () {
    testWidgets('New outing', (tester) async {
      await pumpRoute(tester, '/new-outing');
      await tester.scrollUntilVisible(
        find.widgetWithText(FilterChip, FakeData.friends.last.name),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      for (final f in FakeData.friends) {
        expect(find.widgetWithText(FilterChip, f.name), findsOneWidget);
      }
      expect(find.text('Add a friend'), findsNothing);
    });
  });

  /// A button that opens the Edit sheet of [lunchRequest] (Youssef, Sara
  /// and Omar are in it).
  Widget editButton() => Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showEditOutingSheet(context, lunchRequest()),
        child: const Text('Edit'),
      ),
    ),
  );

  testWidgets('demo Edit sheet offers the fake friends not yet invited', (
    tester,
  ) async {
    await pumpThemed(tester, editButton());
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Invite more friends'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Ali'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Mariam'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Sara'), findsNothing);
    expect(find.text('Add a friend'), findsNothing);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'Edit sheet with no friends offers Add a friend (${mode.name})',
      (tester) async {
        usePhoneScreen(tester);
        final users = UsersApi(
          DbApi(baseUrl: dbUrl, client: MockClient((_) async => json(null))),
        );
        await tester.pumpWidget(
          AppProviders(
            user: UserProvider(users),
            child: MaterialApp(
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: mode,
              home: editButton(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();
        expect(
          find.text('Add friends with their friend code to invite them.'),
          findsOneWidget,
        );
        expect(find.byType(FilterChip), findsNothing);
        await tester.tap(find.text('Add a friend'));
        await tester.pumpAndSettle();
        expect(find.text('Friend code'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  group('live', () {
    /// Opens [home] signed in as Sara, on a database with [friends].
    Future<List<http.Request>> pumpLive(
      WidgetTester tester,
      Widget home, {
      Map<String, Object?> friends = const {},
      ThemeMode mode = ThemeMode.light,
      bool Function()? offline,
    }) async {
      usePhoneScreen(tester);
      SharedPreferences.setMockInitialValues({
        AuthProvider.prefsKey: jsonEncode(session.toJson()),
      });
      final requests = <http.Request>[];
      final client = database(requests, friends: friends, offline: offline);
      final dbApi = DbApi(baseUrl: dbUrl, client: client);
      final services = Services(
        db: dbApi,
        auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
        users: UsersApi(dbApi),
      );
      final auth = AuthProvider(services, clock: FixedClock(now));
      addTearDown(auth.dispose);
      await tester.runAsync(auth.restore);

      await tester.pumpWidget(
        AppProviders(
          services: services,
          auth: auth,
          clock: FixedClock(now),
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: mode,
            home: home,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return requests;
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('Profile adds a friend by code (${mode.name})', (
        tester,
      ) async {
        final requests = await pumpLive(
          tester,
          const ProfileScreen(),
          mode: mode,
        );
        expect(find.text('ABCDEF'), findsOneWidget);
        expect(find.text("You haven't added any friends yet."), findsOneWidget);

        await tester.tap(find.text('Add a friend'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'h4tr9b');
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();

        expect(find.text('Friend code'), findsNothing, reason: 'closed');
        expect(find.text('Omar is now in your friends.'), findsOneWidget);
        expect(find.text('1 friend you can invite.'), findsOneWidget);
        final patch = patches(requests).single;
        expect(dbPath(patch), 'users/uid-sara/friends/uid-omar');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('no connection is said in the dialog, which stays open', (
      tester,
    ) async {
      var offline = false;
      await pumpLive(tester, const ProfileScreen(), offline: () => offline);
      await tester.tap(find.text('Add a friend'));
      await tester.pumpAndSettle();
      offline = true;
      await tester.enterText(find.byType(TextField), 'H4TR9B');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('No internet connection.'), findsOneWidget);
      expect(find.text('Friend code'), findsOneWidget);
    });

    testWidgets('New outing with no friends offers Add a friend', (
      tester,
    ) async {
      await pumpLive(tester, const NewOutingScreen());
      await tester.scrollUntilVisible(
        find.text('Add a friend'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Add friends with their friend code to invite them.'),
        findsOneWidget,
      );
      expect(find.byType(FilterChip), findsNothing);

      await tester.tap(find.text('Add a friend'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '7MNPQR');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      // Ali is in the picker at once, ready to invite.
      expect(find.text('Ali is now in your friends.'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Ali'), findsOneWidget);
      expect(find.text('Add a friend'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('New outing lists the friends from the database', (
      tester,
    ) async {
      await pumpLive(
        tester,
        const NewOutingScreen(),
        friends: {
          'uid-omar': {'name': 'Omar'},
          'uid-ali': {'name': 'Ali'},
        },
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(FilterChip, 'Omar'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.widgetWithText(FilterChip, 'Ali'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Sara'), findsNothing);
      expect(find.widgetWithText(FilterChip, 'Mariam'), findsNothing);
    });
  });
}

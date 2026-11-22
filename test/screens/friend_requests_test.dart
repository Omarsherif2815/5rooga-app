import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/screens/new_outing/new_outing_screen.dart';
import 'package:rooga/screens/outing/edit_outing_sheet.dart';
import 'package:rooga/screens/profile/friends_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/backend_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/users_api.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/outings.dart';
import '../helpers.dart';

const dbUrl = 'https://rooga-test.firebaseio.com';
const backendUrl = 'https://backend.test';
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

/// Sara (@sara) has [friends] and the friend [requests]; Omar Khaled is
/// @omar_k. Ali has a request from Sara waiting. The backend answers 200.
/// Every request goes to [log].
MockClient server(
  List<http.Request> log, {
  Map<String, Object?> friends = const {},
  Map<String, Object?> requests = const {},
  bool Function()? offline,
}) => MockClient((request) async {
  log.add(request);
  if (offline?.call() ?? false) throw http.ClientException('offline');
  if (request.url.host == 'backend.test') return json({'ok': true});
  if (request.method != 'GET') return json(null);
  return json(switch (dbPath(request)) {
    'users/uid-sara' => {
      'name': 'Sara Hassan',
      'email': 'sara@5rooga.test',
      'role': 'member',
      'username': 'sara',
      if (friends.isNotEmpty) 'friends': friends,
    },
    'friendRequests/uid-sara' => requests.isEmpty ? null : requests,
    'people' => {
      'uid-sara': {'name': 'Sara Hassan', 'username': 'sara'},
      'uid-omar': {'name': 'Omar Khaled', 'username': 'omar_k'},
      'uid-ali': {'name': 'Ali Hassan', 'username': 'ali'},
      'uid-mona': {'name': 'Mona', 'username': 'mona'},
      'uid-mariam': {'name': 'Mariam Adel', 'username': 'mimi'},
    },
    'usernames/sara' => 'uid-sara',
    'usernames/omar_k' => 'uid-omar',
    'usernames/ali' => 'uid-ali',
    'users/uid-omar/name' => 'Omar Khaled',
    'users/uid-ali/name' => 'Ali Hassan',
    'users/uid-mona/name' => 'Mona',
    'usernames/mona' => 'uid-mona',
    'users/uid-mona/blocked/uid-sara' => {'name': 'Sara'},
    'users/uid-sara/blocked' => {
      'uid-ali': {'name': 'Ali', 'username': 'ali'},
    },
    'friendRequests/uid-ali/uid-sara' => {'name': 'Sara Hassan'},
    _ => null,
  });
});

/// Lets the microtask and the (mock) requests finish.
Future<void> settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('UsersApi', () {
    UsersApi api(List<http.Request> log) =>
        UsersApi(DbApi(baseUrl: dbUrl, token: 'tok', client: server(log)));

    test('usernameError and cleanUsername', () {
      expect(UsersApi.usernameError('sara_99'), isNull);
      expect(UsersApi.usernameError('ab'), isNotNull);
      expect(UsersApi.usernameError('a' * 21), isNotNull);
      expect(UsersApi.usernameError('Sara'), isNotNull);
      expect(UsersApi.usernameError('sa ra'), isNotNull);
      expect(UsersApi.cleanUsername(' @Sara '), 'sara');
    });

    test('createProfile writes the profile and claims the username', () async {
      final log = <http.Request>[];
      await api(log).createProfile(session, 'Sara Hassan', 'sara');
      final body = jsonDecode(log.single.body) as Map<String, dynamic>;
      expect(log.single.method, 'PATCH');
      expect(body['usernames/sara'], 'uid-sara');
      expect((body['users/uid-sara'] as Map)['username'], 'sara');
    });

    test('searchPeople matches part of a username or name', () async {
      List<String> names(List<FoundUser> found) => [
        for (final p in found) p.name,
      ];
      // "has" is in two names; "ali" is a username and part of a name.
      expect(names(await api([]).searchPeople('has')), [
        'Ali Hassan',
        'Sara Hassan',
      ]);
      // The exact username comes first, then the rest by name.
      expect(names(await api([]).searchPeople('ali')), ['Ali Hassan']);
      expect(names(await api([]).searchPeople('mar')), [
        'Mariam Adel',
        'Omar Khaled',
      ]);
      expect(await api([]).searchPeople('nobody'), isEmpty);
    });

    test('createProfile also adds the people entry', () async {
      final log = <http.Request>[];
      await api(log).createProfile(session, 'Sara Hassan', 'sara');
      final body = jsonDecode(log.single.body) as Map<String, dynamic>;
      expect(body['people/uid-sara'], {
        'name': 'Sara Hassan',
        'username': 'sara',
        'photoUrl': null,
      });
    });

    test('fetchRequests lists the requests, oldest first', () async {
      final users = UsersApi(
        DbApi(
          baseUrl: dbUrl,
          client: server(
            [],
            requests: {
              'uid-ali': {'name': 'Ali Hassan', 'username': 'ali', 'at': 'b'},
              'uid-omar': {'name': 'Omar', 'username': 'omar_k', 'at': 'a'},
            },
          ),
        ),
      );
      expect(await users.fetchRequests('uid-sara'), [
        (uid: 'uid-omar', name: 'Omar', username: 'omar_k'),
        (uid: 'uid-ali', name: 'Ali Hassan', username: 'ali'),
      ]);
    });
  });

  group('UserProvider (live)', () {
    Future<(UserProvider, List<http.Request>)> signedIn({
      Map<String, Object?> friends = const {},
      Map<String, Object?> requests = const {},
    }) async {
      final log = <http.Request>[];
      final client = server(log, friends: friends, requests: requests);
      final user = UserProvider(
        UsersApi(DbApi(baseUrl: dbUrl, client: client)),
        null,
        BackendApi(baseUrl: backendUrl, client: client),
      )..useSession(session);
      await settle();
      log.clear();
      return (user, log);
    }

    /// How the one person [text] finds stands with Sara.
    Future<FriendStatus> statusOf(UserProvider user, String text) async =>
        (await user.searchPeople(text)).single.status;

    test('searchPeople tells how each person stands with you', () async {
      final (user, _) = await signedIn(
        friends: {
          'uid-omar': {'name': 'Omar'},
        },
      );
      expect(await statusOf(user, '@Sara'), FriendStatus.you);
      expect(await statusOf(user, 'omar'), FriendStatus.friend);
      expect(await statusOf(user, 'ali h'), FriendStatus.requested);
      expect(await statusOf(user, 'mimi'), FriendStatus.none);
      // Mona blocked Sara, so Sara can't find her.
      expect(await user.searchPeople('mona'), isEmpty);
      expect(user.searchPeople('m'), throwsA(isA<FriendException>()));
    });

    test('signing in keeps the people entry up to date', () async {
      final log = <http.Request>[];
      final client = server(log);
      UserProvider(
        UsersApi(DbApi(baseUrl: dbUrl, client: client)),
        null,
        null,
      ).useSession(session);
      await settle();
      final publish = log.singleWhere((r) => dbPath(r) == 'people/uid-sara');
      expect(publish.method, 'PATCH');
      expect(jsonDecode(publish.body), {
        'name': 'Sara Hassan',
        'username': 'sara',
        'photoUrl': null,
      });
    });

    test(
      'searchPeople: someone who already asked you is not asked back',
      () async {
        final (user, _) = await signedIn(
          requests: {
            'uid-omar': {'name': 'Omar Khaled', 'username': 'omar_k'},
          },
        );
        expect(await statusOf(user, 'omar_k'), FriendStatus.askedYou);
      },
    );

    test('sendRequest and cancelRequest', () async {
      final (user, log) = await signedIn();
      await user.sendRequest('uid-omar');
      expect(log.single.url.path, '/api/friends/request');
      expect(jsonDecode(log.single.body), {'toUid': 'uid-omar'});
      log.clear();
      await user.cancelRequest('uid-omar');
      expect(log.single.method, 'DELETE');
      expect(dbPath(log.single), 'friendRequests/uid-omar/uid-sara');
    });

    test('accept asks the backend and adds the friend', () async {
      final (user, log) = await signedIn(
        requests: {
          'uid-omar': {'name': 'Omar Khaled', 'username': 'omar_k'},
        },
      );
      expect(user.requests, hasLength(1));
      await user.accept(user.requests.single);
      expect(log.single.url.path, '/api/friends/accept');
      expect(jsonDecode(log.single.body), {'fromUid': 'uid-omar'});
      expect(user.requests, isEmpty);
      expect([for (final f in user.friends) f.name], ['Omar']);
    });

    test('decline deletes the request', () async {
      final (user, log) = await signedIn(
        requests: {
          'uid-omar': {'name': 'Omar Khaled', 'username': 'omar_k'},
        },
      );
      await user.decline(user.requests.single);
      expect(log.single.method, 'DELETE');
      expect(dbPath(log.single), 'friendRequests/uid-sara/uid-omar');
      expect(user.requests, isEmpty);
      expect(user.friends, isEmpty);
    });

    test('removeFriend and block go through the backend', () async {
      final (user, log) = await signedIn(
        friends: {
          'uid-omar': {'name': 'Omar'},
          'uid-ali': {'name': 'Ali'},
        },
      );
      await user.removeFriend(user.friends.last);
      expect(log.single.url.path, '/api/friends/remove');
      expect(jsonDecode(log.single.body), {'uid': 'uid-omar', 'block': false});
      expect([for (final f in user.friends) f.name], ['Ali']);
      log.clear();
      await user.removeFriend(user.friends.single, block: true);
      expect(jsonDecode(log.single.body), {'uid': 'uid-ali', 'block': true});
      expect(user.friends, isEmpty);
      expect([for (final b in user.blocked) b.uid], ['uid-ali']);
    });

    test('refreshFriends reads the blocked; unblock deletes', () async {
      final (user, log) = await signedIn();
      await user.refreshFriends();
      expect(user.blocked, [(uid: 'uid-ali', name: 'Ali', username: 'ali')]);
      log.clear();
      await user.unblock(user.blocked.single);
      expect(log.single.method, 'DELETE');
      expect(dbPath(log.single), 'users/uid-sara/blocked/uid-ali');
      expect(user.blocked, isEmpty);
    });
  });

  test('demo: the fake friends are found by part of their names', () async {
    final user = UserProvider();
    expect(user.friends, FakeData.friends);
    expect(user.user.username, 'youssef');
    expect((await user.searchPeople('sar')).single.status, FriendStatus.friend);
    expect((await user.searchPeople('yous')).single.status, FriendStatus.you);
    expect(await user.searchPeople('nobody'), isEmpty);
    expect(user.sendRequest('x'), throwsA(isA<FriendException>()));
  });

  testWidgets('demo Profile: Friends row and the Add a friend dialog', (
    tester,
  ) async {
    await pumpRoute(tester, '/profile');
    expect(find.text('@YOUSSEF'), findsOneWidget);
    // The player card counts the friends.
    expect(find.text('FRIENDS'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendsScreen), findsOneWidget);

    await tester.tap(find.text('Add a friend'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'sara');
    await tester.tap(find.byTooltip('Find'));
    await tester.pumpAndSettle();
    expect(find.text('Already your friend'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.tap(find.byTooltip('Find'));
    await tester.pumpAndSettle();
    expect(find.text('No one matches that.'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('demo Friends: remove, block and unblock ask first', (
    tester,
  ) async {
    await pumpRoute(tester, '/friends');
    expect(find.text('SQUAD · 4'), findsOneWidget);

    await tester.tap(find.byTooltip('More for Sara: remove or block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove friend'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Sara?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove friend'));
    await tester.pumpAndSettle();
    expect(find.text('SQUAD · 3'), findsOneWidget);

    await tester.tap(find.byTooltip('More for Omar: remove or block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block Omar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Block'));
    await tester.pumpAndSettle();
    expect(find.text('SQUAD · 2'), findsOneWidget);
    expect(find.text('BLOCKED'), findsOneWidget);
    expect(find.text('@omar'), findsOneWidget);

    await tester.tap(find.text('Unblock'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Unblock'));
    await tester.pumpAndSettle();
    expect(find.text('BLOCKED'), findsNothing);
    expect(tester.takeException(), isNull);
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
    expect(find.widgetWithText(FilterChip, 'Ali'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Sara'), findsNothing);
    expect(find.text('Add a friend'), findsNothing);
  });

  group('live', () {
    /// Opens [home] signed in as Sara.
    Future<List<http.Request>> pumpLive(
      WidgetTester tester,
      Widget home, {
      Map<String, Object?> friends = const {},
      Map<String, Object?> requests = const {},
      bool Function()? offline,
    }) async {
      usePhoneScreen(tester);
      SharedPreferences.setMockInitialValues({
        AuthProvider.prefsKey: jsonEncode(session.toJson()),
      });
      final log = <http.Request>[];
      final client = server(
        log,
        friends: friends,
        requests: requests,
        offline: offline,
      );
      final dbApi = DbApi(baseUrl: dbUrl, client: client);
      final services = Services(
        db: dbApi,
        auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
        users: UsersApi(dbApi),
        backend: BackendApi(baseUrl: backendUrl, client: client),
      );
      final auth = AuthProvider(services, clock: FixedClock(now));
      addTearDown(auth.dispose);
      await tester.runAsync(auth.restore);

      await tester.pumpWidget(
        AppProviders(
          services: services,
          auth: auth,
          clock: FixedClock(now),
          child: MaterialApp(theme: AppTheme.dark, home: home),
        ),
      );
      await tester.pumpAndSettle();
      return log;
    }

    testWidgets('Friends finds people as you type and sends a request', (
      tester,
    ) async {
      final log = await pumpLive(tester, const FriendsScreen());
      await tester.tap(find.text('Add a friend'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'omar');
      // The search starts by itself after a short pause.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Omar Khaled'), findsOneWidget);
      expect(find.text('@omar_k'), findsOneWidget);

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.text('Request sent'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(log.last.url.path, '/api/friends/request');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Friends accepts a friend request', (tester) async {
      final log = await pumpLive(
        tester,
        const FriendsScreen(),
        requests: {
          'uid-omar': {'name': 'Omar Khaled', 'username': 'omar_k'},
        },
      );
      expect(find.text('FRIEND REQUESTS'), findsOne);
      expect(
        find.bySemanticsLabel(RegExp('Omar Khaled sent you a friend request')),
        findsOne,
      );
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(log.last.url.path, '/api/friends/accept');
      expect(find.text('Omar Khaled is now your friend.'), findsOneWidget);
      expect(find.text('SQUAD · 1'), findsOneWidget);
      expect(find.text('Accept'), findsNothing);
    });

    testWidgets('no connection is said in the dialog, which stays open', (
      tester,
    ) async {
      var offline = false;
      await pumpLive(tester, const FriendsScreen(), offline: () => offline);
      await tester.tap(find.text('Add a friend'));
      await tester.pumpAndSettle();
      offline = true;
      await tester.enterText(find.byType(TextField), 'omar_k');
      await tester.tap(find.byTooltip('Find'));
      await tester.pumpAndSettle();
      expect(find.text('No internet connection.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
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
        find.text('Add friends by their username to invite them.'),
        findsOneWidget,
      );
      expect(find.byType(FilterChip), findsNothing);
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
    });
  });
}

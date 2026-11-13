import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/users_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

const dbUrl = 'https://rooga-test.firebaseio.com';
final now = DateTime.utc(2026, 11, 15, 18, 2, 11);

http.Response json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

final saraSession = Session(
  uid: 'uid-sara',
  email: 'sara@5rooga.test',
  idToken: 'tok',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
);

/// A [UsersApi] whose requests go to [handler], with the token `tok`.
UsersApi usersApi(Future<http.Response> Function(http.Request) handler) {
  final db = DbApi(baseUrl: dbUrl, token: 'tok', client: MockClient(handler));
  return UsersApi(db, now: () => now);
}

void main() {
  group('createProfile', () {
    test('writes the profile and the username in one root PATCH', () async {
      final requests = <http.Request>[];
      final api = usersApi((r) async {
        requests.add(r);
        return json(jsonDecode(r.body));
      });

      final user = await api.createProfile(saraSession, 'Sara Hassan', 'sara');

      expect(requests, hasLength(1));
      final request = requests.single;
      expect(request.method, 'PATCH');
      expect(request.url.toString(), '$dbUrl/.json?auth=tok');
      expect(jsonDecode(request.body), {
        'users/uid-sara': {
          'name': 'Sara Hassan',
          'email': 'sara@5rooga.test',
          'role': 'member',
          'username': 'sara',
          'createdAt': '2026-11-15T18:02:11.000Z',
        },
        'usernames/sara': 'uid-sara',
        'people/uid-sara': {
          'name': 'Sara Hassan',
          'username': 'sara',
          'photoUrl': null,
        },
      });
      expect(user.username, 'sara');
      expect(user.firstName, 'Sara');
    });

    test('keeps a venue manager role', () async {
      Object? body;
      final api = usersApi((r) async {
        body = jsonDecode(r.body);
        return json(body);
      });
      await api.createProfile(
        saraSession.copyWith(role: UserRole.venueManager),
        'Omar',
        'omar',
      );
      expect(((body as Map)['users/uid-sara'] as Map)['role'], 'venueManager');
      expect((body as Map).containsKey('people/uid-sara'), isFalse);
    });

    test('a taken username (refused by the rules) throws', () async {
      final api = usersApi(
        (r) async => json({'error': 'Permission denied'}, 401),
      );
      await expectLater(
        api.createProfile(saraSession, 'Sara', 'sara'),
        throwsA(isA<DbException>()),
      );
    });

    test('no connection is not retried', () async {
      var calls = 0;
      final api = usersApi((r) async {
        calls++;
        throw http.ClientException('offline');
      });
      await expectLater(
        api.createProfile(saraSession, 'Sara', 'sara'),
        throwsA(isA<http.ClientException>()),
      );
      expect(calls, 1);
    });

    test('a server error is not retried', () async {
      var calls = 0;
      final api = usersApi((r) async {
        calls++;
        return json({'error': 'boom'}, 500);
      });
      await expectLater(
        api.createProfile(saraSession, 'Sara', 'sara'),
        throwsA(isA<DbException>()),
      );
      expect(calls, 1);
    });
  });

  group('fetch', () {
    test('reads the profile and the friends sorted by name', () async {
      late Uri url;
      final api = usersApi((r) async {
        url = r.url;
        return json({
          'name': 'Sara Hassan',
          'email': 'sara@5rooga.test',
          'role': 'member',
          'username': 'sara',
          'createdAt': '2026-11-15T18:02:11.000Z',
          'friends': {
            'uid-omar': {'name': 'Omar'},
            'uid-ali': {'name': 'Ali'},
          },
        });
      });

      final profile = await api.fetch('uid-sara');

      expect(url.path, '/users/uid-sara.json');
      expect(profile!.user.name, 'Sara Hassan');
      expect(profile.user.username, 'sara');
      expect([for (final f in profile.friends) f.name], ['Ali', 'Omar']);
      expect([for (final f in profile.friends) f.id], ['uid-ali', 'uid-omar']);
      expect([for (final f in profile.friends) f.colorIndex], [1, 2]);
    });

    test('is null when the account has no profile', () async {
      final api = usersApi((r) async => json(null));
      expect(await api.fetch('uid-sara'), isNull);
    });
  });

  group('fetchPoints', () {
    test('reads loyalty/{uid}', () async {
      late Uri url;
      final api = usersApi((r) async {
        url = r.url;
        return json({'points': 316});
      });
      expect(await api.fetchPoints('uid-sara'), 316);
      expect(url.path, '/loyalty/uid-sara.json');
    });

    test('is 0 before the first online payment', () async {
      final api = usersApi((r) async => json(null));
      expect(await api.fetchPoints('uid-sara'), 0);
    });
  });

  test('setPhotoUrl patches the profile', () async {
    late http.Request request;
    final api = usersApi((r) async {
      request = r;
      return json(jsonDecode(r.body));
    });
    await api.setPhotoUrl('uid-sara', 'https://res.cloudinary.com/x.jpg');
    expect(request.method, 'PATCH');
    expect(request.url.path, '/users/uid-sara.json');
    expect(jsonDecode(request.body), {
      'photoUrl': 'https://res.cloudinary.com/x.jpg',
    });
  });

  test('saveFcmToken and removeFcmToken use users/{uid}/fcmTokens', () async {
    final requests = <http.Request>[];
    final api = usersApi((r) async {
      requests.add(r);
      return json(r.method == 'DELETE' ? null : jsonDecode(r.body));
    });

    await api.saveFcmToken('uid-sara', 'abc:123');
    await api.removeFcmToken('uid-sara', 'abc:123');

    expect(requests[0].method, 'PATCH');
    expect(requests[0].url.path, '/users/uid-sara/fcmTokens.json');
    expect(jsonDecode(requests[0].body), {'abc:123': true});
    expect(requests[1].method, 'DELETE');
    expect(requests[1].url.path, '/users/uid-sara/fcmTokens/abc:123.json');
  });

  test('AuthProvider.signUp writes the profile through UsersApi', () async {
    SharedPreferences.setMockInitialValues({});
    final requests = <http.Request>[];
    final client = MockClient((r) async {
      requests.add(r);
      if (r.url.host == 'identitytoolkit.googleapis.com') {
        return json({
          'localId': 'uid-sara',
          'email': 'sara@5rooga.test',
          'idToken': 'id-1',
          'refreshToken': 'refresh-1',
          'expiresIn': '3600',
        });
      }
      return json(r.method == 'GET' ? null : jsonDecode(r.body));
    });
    final db = DbApi(baseUrl: dbUrl, client: client);
    final services = Services(
      db: db,
      auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
      users: UsersApi(db, now: () => now),
    );
    final auth = AuthProvider(services, clock: FixedClock(now));
    addTearDown(auth.dispose);

    await auth.signUp(
      name: 'Sara',
      username: 'sara',
      email: 'sara@5rooga.test',
      password: 'secret1',
    );

    final patch = requests.singleWhere((r) => r.method == 'PATCH');
    expect(patch.url.toString(), '$dbUrl/.json?auth=id-1');
    expect((jsonDecode(patch.body) as Map).keys, [
      'users/uid-sara',
      'usernames/sara',
      'people/uid-sara',
    ]);
    expect(auth.needsProfile, isFalse);
  });
}

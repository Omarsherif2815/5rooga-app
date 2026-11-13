import 'dart:convert';
import 'dart:math';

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

/// Picks the given letters of [UsersApi.codeAlphabet], in order.
class FakeRandom implements Random {
  FakeRandom(String codes)
    : _values = [
        for (final c in codes.split('')) UsersApi.codeAlphabet.indexOf(c),
      ];

  final List<int> _values;
  var _i = 0;

  @override
  int nextInt(int max) => _values[_i++ % _values.length];

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}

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
UsersApi usersApi(
  Future<http.Response> Function(http.Request) handler, {
  String codes = 'K7P2QX',
}) {
  final db = DbApi(baseUrl: dbUrl, token: 'tok', client: MockClient(handler));
  return UsersApi(db, random: FakeRandom(codes), now: () => now);
}

void main() {
  group('createProfile', () {
    test('writes the profile and the friend code in one root PATCH', () async {
      final requests = <http.Request>[];
      final api = usersApi((r) async {
        requests.add(r);
        return json(jsonDecode(r.body));
      });

      final user = await api.createProfile(saraSession, 'Sara Hassan');

      expect(requests, hasLength(1));
      final request = requests.single;
      expect(request.method, 'PATCH');
      expect(request.url.toString(), '$dbUrl/.json?auth=tok');
      expect(jsonDecode(request.body), {
        'users/uid-sara': {
          'name': 'Sara Hassan',
          'email': 'sara@5rooga.test',
          'role': 'member',
          'friendCode': 'K7P2QX',
          'createdAt': '2026-11-15T18:02:11.000Z',
        },
        'friendCodes/K7P2QX': {'uid': 'uid-sara', 'name': 'Sara Hassan'},
      });
      expect(user.friendCode, 'K7P2QX');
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
      );
      expect(((body as Map)['users/uid-sara'] as Map)['role'], 'venueManager');
    });

    test('tries a new code when the rules refuse a taken one', () async {
      final bodies = <Map<String, dynamic>>[];
      final api = usersApi((r) async {
        bodies.add(jsonDecode(r.body) as Map<String, dynamic>);
        return bodies.length == 1
            ? json({'error': 'Permission denied'}, 401)
            : json(bodies.last);
      }, codes: 'K7P2QXABCDEF');

      final user = await api.createProfile(saraSession, 'Sara');

      expect(bodies, hasLength(2));
      expect(bodies[0].keys, contains('friendCodes/K7P2QX'));
      expect(bodies[1].keys, contains('friendCodes/ABCDEF'));
      expect((bodies[1]['users/uid-sara'] as Map)['friendCode'], 'ABCDEF');
      expect(user.friendCode, 'ABCDEF');
    });

    test('gives up after 3 refused codes', () async {
      var calls = 0;
      final api = usersApi((r) async {
        calls++;
        return json({'error': 'Permission denied'}, 401);
      });
      await expectLater(
        api.createProfile(saraSession, 'Sara'),
        throwsA(isA<DbException>()),
      );
      expect(calls, UsersApi.maxCodeTries);
    });

    test('no connection is not retried', () async {
      var calls = 0;
      final api = usersApi((r) async {
        calls++;
        throw http.ClientException('offline');
      });
      await expectLater(
        api.createProfile(saraSession, 'Sara'),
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
        api.createProfile(saraSession, 'Sara'),
        throwsA(isA<DbException>()),
      );
      expect(calls, 1);
    });
  });

  test('friend codes use only the allowed letters', () {
    final api = UsersApi(
      DbApi(baseUrl: dbUrl, client: MockClient((_) async => json(null))),
      random: Random(7),
    );
    final pattern = RegExp(r'^[A-HJ-NP-Z2-9]{6}$');
    for (var i = 0; i < 200; i++) {
      expect(api.newFriendCode(), matches(pattern));
    }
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
          'friendCode': 'K7P2QX',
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
      expect(profile.user.friendCode, 'K7P2QX');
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
      return json(jsonDecode(r.body));
    });
    final db = DbApi(baseUrl: dbUrl, client: client);
    final services = Services(
      db: db,
      auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
      users: UsersApi(db, random: FakeRandom('K7P2QX'), now: () => now),
    );
    final auth = AuthProvider(services, clock: FixedClock(now));
    addTearDown(auth.dispose);

    await auth.signUp(
      name: 'Sara',
      email: 'sara@5rooga.test',
      password: 'secret1',
      role: UserRole.member,
    );

    final patch = requests.singleWhere((r) => r.method == 'PATCH');
    expect(patch.url.toString(), '$dbUrl/.json?auth=id-1');
    expect((jsonDecode(patch.body) as Map).keys, [
      'users/uid-sara',
      'friendCodes/K7P2QX',
    ]);
    expect(auth.needsProfile, isFalse);
  });
}

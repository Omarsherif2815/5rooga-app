import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException;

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

/// The answer Firebase gives to a token refresh.
http.Response refreshed({String id = 'id-2', String refresh = 'refresh-2'}) =>
    json({
      'expires_in': '3600',
      'token_type': 'Bearer',
      'refresh_token': refresh,
      'id_token': id,
      'user_id': 'uid-sara',
      'project_id': 'rooga-test',
    });

const signInBody = {
  'localId': 'uid-sara',
  'email': 'sara@example.com',
  'idToken': 'id-1',
  'refreshToken': 'refresh-1',
  'expiresIn': '3600',
};

/// A saved session for Sara whose token expires at [expiresAt].
Session saraSession(DateTime expiresAt) => Session(
  uid: 'uid-sara',
  email: 'sara@example.com',
  idToken: 'id-1',
  refreshToken: 'refresh-1',
  expiresAt: expiresAt,
  role: UserRole.venueManager,
  venueId: 'cafe-nile',
);

void saveSession(Session session) {
  SharedPreferences.setMockInitialValues({
    AuthProvider.prefsKey: jsonEncode(session.toJson()),
  });
}

Future<String?> savedJson() async =>
    (await SharedPreferences.getInstance()).getString(AuthProvider.prefsKey);

/// Live services whose every request (Auth and database) goes to [handler].
Services liveServices(Handler handler) {
  final client = MockClient(handler);
  final db = DbApi(baseUrl: dbUrl, client: client);
  return Services(
    db: db,
    auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
  );
}

AuthProvider provider(Services services, {CreateProfile? createProfile}) =>
    AuthProvider(
      services,
      clock: FixedClock(now),
      createProfile: createProfile,
    );

bool isRefresh(http.Request r) => r.url.host == 'securetoken.googleapis.com';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('demo', () {
    test('is signed in as Youssef and never signs out', () async {
      final auth = AuthProvider.demo(clock: FixedClock(now));
      expect(auth.isDemo, isTrue);
      expect(auth.isSignedIn, isTrue);
      expect(auth.session!.uid, 'youssef');

      await auth.restore();
      expect(await auth.refreshIfNeeded(force: true), isTrue);
      await auth.signOut();

      expect(auth.session!.uid, 'youssef');
      expect(await savedJson(), isNull);
      expect(auth.hasRefreshTimer, isFalse);
    });

    test('a database without Auth is still demo', () {
      final auth = provider(
        Services(
          db: DbApi(
            baseUrl: dbUrl,
            client: MockClient((_) async {
              fail('no request expected');
            }),
          ),
        ),
      );
      expect(auth.isDemo, isTrue);
      expect(auth.session!.uid, 'youssef');
    });
  });

  group('restore', () {
    test('nothing saved means signed out', () async {
      final auth = provider(
        liveServices((_) async => fail('no request expected')),
      );
      expect(auth.isSignedIn, isFalse);
      await auth.restore();
      expect(auth.isSignedIn, isFalse);
    });

    test('a fresh session is used as it is', () async {
      saveSession(saraSession(now.add(const Duration(minutes: 40))));
      final services = liveServices((_) async => fail('no request expected'));
      final auth = provider(services);

      await auth.restore();

      expect(auth.session!.uid, 'uid-sara');
      expect(auth.session!.role, UserRole.venueManager);
      expect(auth.session!.venueId, 'cafe-nile');
      expect(services.db!.token, 'id-1');
      expect(auth.hasRefreshTimer, isTrue);
      auth.dispose();
    });

    test('an expired session refreshes on restore', () async {
      saveSession(saraSession(now.subtract(const Duration(minutes: 1))));
      final requests = <http.Request>[];
      final services = liveServices((request) async {
        requests.add(request);
        return refreshed();
      });
      final auth = provider(services);

      await auth.restore();

      expect(requests, hasLength(1));
      expect(isRefresh(requests.single), isTrue);
      expect(requests.single.bodyFields['refresh_token'], 'refresh-1');
      expect(auth.session!.idToken, 'id-2');
      expect(auth.session!.refreshToken, 'refresh-2');
      expect(auth.session!.expiresAt, now.add(const Duration(hours: 1)));
      // The role and venue are kept.
      expect(auth.session!.venueId, 'cafe-nile');
      expect(services.db!.token, 'id-2');
      final saved = jsonDecode((await savedJson())!) as Map<String, dynamic>;
      expect(saved['idToken'], 'id-2');
      expect(saved['refreshToken'], 'refresh-2');
      auth.dispose();
    });

    test('a token expiring within 5 minutes refreshes too', () async {
      saveSession(saraSession(now.add(const Duration(minutes: 4))));
      var calls = 0;
      final auth = provider(
        liveServices((_) async {
          calls++;
          return refreshed();
        }),
      );
      await auth.restore();
      expect(calls, 1);
      expect(auth.session!.idToken, 'id-2');
      auth.dispose();
    });

    test('a rejected refresh signs out', () async {
      saveSession(saraSession(now.subtract(const Duration(minutes: 1))));
      final services = liveServices(
        (_) async => firebaseError('INVALID_REFRESH_TOKEN'),
      );
      final auth = provider(services);

      await auth.restore();

      expect(auth.isSignedIn, isFalse);
      expect(services.db!.token, isNull);
      expect(await savedJson(), isNull);
    });

    test('an offline refresh keeps the session', () async {
      saveSession(saraSession(now.subtract(const Duration(minutes: 1))));
      final services = liveServices(
        (_) async => throw http.ClientException('offline'),
      );
      final auth = provider(services);

      await auth.restore();

      expect(auth.isSignedIn, isTrue);
      expect(auth.session!.idToken, 'id-1');
      expect(services.db!.token, 'id-1');
      expect(await savedJson(), isNotNull);
    });

    test('a TLS error on refresh keeps the session and never throws', () async {
      // http's IOClient doesn't wrap a HandshakeException (e.g. a café
      // Wi-Fi login page), so it reaches AuthProvider as it is.
      saveSession(saraSession(now.subtract(const Duration(minutes: 1))));
      final services = liveServices(
        (_) async => throw const HandshakeException('captive portal'),
      );
      final auth = provider(services);

      await auth.restore();

      expect(auth.isSignedIn, isTrue);
      expect(auth.session!.idToken, 'id-1');
      expect(await savedJson(), isNotNull);
      expect(await auth.refreshIfNeeded(force: true), isFalse);
    });

    test('an unreadable refresh answer keeps the session', () async {
      saveSession(saraSession(now.subtract(const Duration(minutes: 1))));
      final auth = provider(liveServices((_) async => json({'id_token': 1})));

      await auth.restore();

      expect(auth.isSignedIn, isTrue);
      expect(auth.session!.idToken, 'id-1');
    });

    test('a broken saved entry is removed', () async {
      SharedPreferences.setMockInitialValues({AuthProvider.prefsKey: '{"x"'});
      final auth = provider(liveServices((_) async => fail('no request')));
      await auth.restore();
      expect(auth.isSignedIn, isFalse);
      expect(await savedJson(), isNull);
    });
  });

  group('syncProfile (after restore)', () {
    /// Sara's saved session (a manager of Café Nile) and a database whose
    /// `users/uid-sara` is [profile].
    Future<(AuthProvider, List<http.Request>)> restored(
      Object? Function() profile,
    ) async {
      saveSession(saraSession(now.add(const Duration(minutes: 40))));
      final requests = <http.Request>[];
      final auth = provider(
        liveServices((request) async {
          requests.add(request);
          final body = profile();
          if (body is http.ClientException) throw body;
          return json(body);
        }),
      );
      await auth.restore();
      return (auth, requests);
    }

    test('a missing profile asks for it, even after a restart', () async {
      final (auth, requests) = await restored(() => null);
      expect(auth.needsProfile, isFalse);
      var notified = 0;
      auth.addListener(() => notified++);

      await auth.syncProfile();

      expect(requests.single.url.path, '/users/uid-sara.json');
      expect(auth.needsProfile, isTrue);
      expect(auth.isSignedIn, isTrue);
      expect(notified, 1);
      auth.dispose();
    });

    test('the role and venue come from the profile and are saved', () async {
      // Saved as Café Nile's manager, but the profile says Strike Alley
      // (e.g. the admin moved them to another venue).
      final (auth, _) = await restored(
        () => {'name': 'Sara', 'role': 'venueManager', 'venueId': 'strike'},
      );
      var notified = 0;
      auth.addListener(() => notified++);

      await auth.syncProfile();

      expect(auth.session!.venueId, 'strike');
      expect(auth.needsProfile, isFalse);
      expect(notified, 1);
      final saved = jsonDecode((await savedJson())!) as Map<String, dynamic>;
      expect(saved['venueId'], 'strike');
      auth.dispose();
    });

    test('a venue the profile no longer has is dropped', () async {
      final (auth, _) = await restored(
        () => {'name': 'Sara', 'role': 'venueManager'},
      );
      await auth.syncProfile();
      expect(auth.session!.venueId, isNull);
      expect(auth.session!.isManager, isTrue);
      auth.dispose();
    });

    test('nothing changed: no notify', () async {
      final (auth, _) = await restored(
        () => {'name': 'Sara', 'role': 'venueManager', 'venueId': 'cafe-nile'},
      );
      var notified = 0;
      auth.addListener(() => notified++);
      await auth.syncProfile();
      expect(notified, 0);
      expect(auth.session!.venueId, 'cafe-nile');
      auth.dispose();
    });

    test('offline keeps the session as it is and never throws', () async {
      final (auth, _) = await restored(() => http.ClientException('offline'));
      await auth.syncProfile();
      expect(auth.isSignedIn, isTrue);
      expect(auth.session!.venueId, 'cafe-nile');
      expect(auth.needsProfile, isFalse);
      auth.dispose();
    });

    test('signed out: reads nothing', () async {
      final auth = provider(liveServices((_) async => fail('no request')));
      await auth.syncProfile();
      expect(auth.isSignedIn, isFalse);
    });
  });

  group('completeProfile', () {
    test('writes the profile when there is none', () async {
      final written = <String>[];
      final auth = provider(
        liveServices(
          (r) async => r.url.host == 'identitytoolkit.googleapis.com'
              ? json(signInBody)
              : json(null),
        ),
        createProfile: (session, name, _) async =>
            written.add('$name ${session.role.name}'),
      );
      await auth.signIn(email: 'sara@example.com', password: 'secret1');
      expect(auth.needsProfile, isTrue);

      await auth.completeProfile(name: 'Sara', username: 'sara');

      expect(written, ['Sara member']);
      expect(auth.needsProfile, isFalse);
      expect(auth.session!.role, UserRole.member);
      auth.dispose();
    });

    test('keeps a profile whose first write did land (answer lost)', () async {
      // The sign-up's PATCH reached the server; only its answer was lost.
      Object? profile;
      final written = <String>[];
      final auth = provider(
        liveServices(
          (r) async => r.url.host == 'identitytoolkit.googleapis.com'
              ? json(signInBody)
              : json(profile),
        ),
        createProfile: (session, name, _) async {
          written.add(name);
          if (written.length == 1) {
            profile = {
              'name': name,
              'role': session.role.name,
              'username': 'sara',
            };
            throw http.ClientException('connection closed');
          }
        },
      );
      await auth.signUp(
        name: 'Sara',
        username: 'sara',
        email: 'sara@example.com',
        password: 'secret1',
      );
      expect(auth.needsProfile, isTrue);

      // The profile is kept as it is; nothing is written again.
      await auth.completeProfile(name: 'Sara H', username: 'sara');

      expect(written, ['Sara']);
      expect(auth.needsProfile, isFalse);
      expect(auth.session!.role, UserRole.member);
      auth.dispose();
    });

    test('an older account without a username picks one', () async {
      final patches = <Object?>[];
      final client = MockClient((r) async {
        if (r.url.host == 'identitytoolkit.googleapis.com') {
          return json(signInBody);
        }
        if (r.method == 'PATCH') {
          patches.add(jsonDecode(r.body));
          return json(jsonDecode(r.body));
        }
        return json(switch (r.url.path) {
          '/users/uid-sara.json' => {'name': 'Sara', 'role': 'member'},
          '/usernames/taken.json' => 'uid-omar',
          _ => null,
        });
      });
      final db = DbApi(baseUrl: dbUrl, client: client);
      final auth = provider(
        Services(
          db: db,
          auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
          users: UsersApi(db),
        ),
      );
      await auth.signIn(email: 'sara@example.com', password: 'secret1');
      expect(auth.needsProfile, isTrue);
      expect(auth.needsName, isFalse, reason: 'the profile is there');

      await expectLater(
        auth.completeProfile(name: '', username: 'taken'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            AuthException.usernameTaken,
          ),
        ),
      );
      await auth.completeProfile(name: '', username: 'sara');
      expect(patches, [
        {'users/uid-sara/username': 'sara', 'usernames/sara': 'uid-sara'},
      ]);
      expect(auth.needsProfile, isFalse);
      auth.dispose();
    });

    test('offline throws and keeps asking', () async {
      var offline = false;
      final auth = provider(
        liveServices((r) async {
          if (r.url.host == 'identitytoolkit.googleapis.com') {
            return json(signInBody);
          }
          if (offline) throw http.ClientException('offline');
          return json(null);
        }),
        createProfile: (_, _, _) async => fail('nothing is written offline'),
      );
      await auth.signIn(email: 'sara@example.com', password: 'secret1');
      offline = true;
      await expectLater(
        auth.completeProfile(name: 'Sara', username: 'sara'),
        throwsA(isA<http.ClientException>()),
      );
      expect(auth.needsProfile, isTrue);
      auth.dispose();
    });
  });

  group('refreshIfNeeded', () {
    test('two concurrent calls make one request', () async {
      saveSession(saraSession(now.add(const Duration(minutes: 40))));
      final answer = Completer<http.Response>();
      var calls = 0;
      final auth = provider(
        liveServices((_) {
          calls++;
          return answer.future;
        }),
      );
      await auth.restore();

      final first = auth.refreshIfNeeded(force: true);
      final second = auth.refreshIfNeeded(force: true);
      answer.complete(refreshed());

      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(calls, 1);
      expect(auth.session!.idToken, 'id-2');

      // Once finished, a new call makes a new request.
      final next = auth.refreshIfNeeded(force: true);
      expect(await next, isTrue);
      expect(calls, 2);
      auth.dispose();
    });

    test('does nothing while the token is fresh', () async {
      saveSession(saraSession(now.add(const Duration(minutes: 40))));
      final auth = provider(liveServices((_) async => fail('no request')));
      await auth.restore();
      expect(await auth.refreshIfNeeded(), isTrue);
      auth.dispose();
    });

    test('a refresh does not notify listeners', () async {
      saveSession(saraSession(now.add(const Duration(minutes: 40))));
      final auth = provider(liveServices((_) async => refreshed()));
      await auth.restore();
      var notified = 0;
      auth.addListener(() => notified++);

      await auth.refreshIfNeeded(force: true);

      expect(auth.session!.idToken, 'id-2');
      expect(notified, 0);
      auth.dispose();
    });

    test('a 401 from the database refreshes and retries once', () async {
      saveSession(saraSession(now.add(const Duration(minutes: 40))));
      final dbTokens = <String?>[];
      final services = liveServices((request) async {
        if (isRefresh(request)) return refreshed();
        dbTokens.add(request.url.queryParameters['auth']);
        return dbTokens.length == 1
            ? json({'error': 'Auth token is expired'}, 401)
            : json({'name': 'Café Nile'});
      });
      final auth = provider(services);
      await auth.restore();

      final venue = await services.db!.get('venues/cafe-nile');

      expect(venue, {'name': 'Café Nile'});
      expect(dbTokens, ['id-1', 'id-2']);
      auth.dispose();
    });

    testWidgets('the timer refreshes 5 minutes before expiry', (tester) async {
      saveSession(saraSession(now.add(const Duration(minutes: 10))));
      var calls = 0;
      final auth = provider(
        liveServices((_) async {
          calls++;
          return refreshed();
        }),
      );
      await auth.restore();
      expect(auth.hasRefreshTimer, isTrue);

      await tester.pump(const Duration(minutes: 4));
      expect(calls, 0);
      await tester.pump(const Duration(minutes: 1, seconds: 1));
      expect(calls, 1);
      expect(auth.session!.idToken, 'id-2');
      auth.dispose();
    });
  });

  group('sign in, sign up, sign out', () {
    test('signIn reads the role and venue and saves the session', () async {
      final requests = <http.Request>[];
      final services = liveServices((request) async {
        requests.add(request);
        if (request.url.path.endsWith('accounts:signInWithPassword')) {
          return json(signInBody);
        }
        return json({
          'name': 'Sara Hany',
          'role': 'venueManager',
          'venueId': 'cafe-nile',
        });
      });
      final auth = provider(services);
      var notified = 0;
      auth.addListener(() => notified++);

      await auth.signIn(email: 'sara@example.com', password: 'secret1');

      expect(
        requests.last.url.toString(),
        '$dbUrl/users/uid-sara.json?auth=id-1',
      );
      expect(auth.session!.role, UserRole.venueManager);
      expect(auth.session!.venueId, 'cafe-nile');
      expect(auth.needsProfile, isFalse);
      expect(services.db!.token, 'id-1');
      expect(notified, 1);
      final saved = jsonDecode((await savedJson())!) as Map<String, dynamic>;
      expect(saved['uid'], 'uid-sara');
      expect(saved['role'], 'venueManager');
      auth.dispose();
    });

    test('signIn without a profile asks for it', () async {
      final auth = provider(
        liveServices((request) async {
          if (request.url.host == 'identitytoolkit.googleapis.com') {
            return json(signInBody);
          }
          return json(null);
        }),
      );
      await auth.signIn(email: 'sara@example.com', password: 'secret1');
      expect(auth.isSignedIn, isTrue);
      expect(auth.needsProfile, isTrue);
      auth.dispose();
    });

    test('wrong password throws and stays signed out', () async {
      final services = liveServices(
        (_) async => firebaseError('INVALID_LOGIN_CREDENTIALS'),
      );
      final auth = provider(services);
      await expectLater(
        auth.signIn(email: 'sara@example.com', password: 'nope'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'INVALID_LOGIN_CREDENTIALS',
          ),
        ),
      );
      expect(auth.isSignedIn, isFalse);
      expect(services.db!.token, isNull);
      expect(await savedJson(), isNull);
    });

    test('signUp makes a member account and writes the profile', () async {
      Session? written;
      String? writtenName;
      final auth = provider(
        liveServices((_) async => json(signInBody)),
        createProfile: (session, name, _) async {
          written = session;
          writtenName = name;
        },
      );

      await auth.signUp(
        name: 'Sara Hany',
        username: 'sara',
        email: 'sara@example.com',
        password: 'secret1',
      );

      expect(written!.uid, 'uid-sara');
      expect(written!.role, UserRole.member);
      expect(writtenName, 'Sara Hany');
      expect(auth.session!.role, UserRole.member);
      expect(auth.needsProfile, isFalse);
      expect(await savedJson(), isNotNull);
      auth.dispose();
    });

    test('a failed profile write still signs in, then asks again', () async {
      final auth = provider(
        liveServices((_) async => json(signInBody)),
        createProfile: (_, _, _) async => throw http.ClientException('offline'),
      );
      await auth.signUp(
        name: 'Sara',
        username: 'sara',
        email: 'sara@example.com',
        password: 'secret1',
      );
      expect(auth.isSignedIn, isTrue);
      expect(auth.needsProfile, isTrue);
      auth.dispose();
    });

    test('signOut clears prefs, the token and the session', () async {
      saveSession(saraSession(now.add(const Duration(minutes: 40))));
      final services = liveServices((_) async => fail('no request'));
      final auth = provider(services);
      await auth.restore();
      expect(await savedJson(), isNotNull);
      var notified = 0;
      auth.addListener(() => notified++);

      await auth.signOut();

      expect(auth.isSignedIn, isFalse);
      expect(auth.hasRefreshTimer, isFalse);
      expect(services.db!.token, isNull);
      expect(await savedJson(), isNull);
      expect(notified, 1);
    });

    test('signOut deletes the push token while the ID token works', () async {
      saveSession(saraSession(now.add(const Duration(minutes: 40))));
      final requests = <http.Request>[];
      final client = MockClient((r) async {
        requests.add(r);
        return json(null);
      });
      final db = DbApi(baseUrl: dbUrl, client: client);
      final services = Services(
        db: db,
        auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
        users: UsersApi(db),
      );
      final auth = provider(services);
      await auth.restore();
      auth.pushToken = 'fcm-1';

      await auth.signOut();
      await pumpEventQueue();

      expect(auth.pushToken, isNull);
      final request = requests.single;
      expect(request.method, 'DELETE');
      expect(request.url.path, '/users/uid-sara/fcmTokens/fcm-1.json');
      expect(request.url.queryParameters['auth'], 'id-1');
      expect(services.db!.token, isNull);
    });

    test(
      'a refresh that finishes during signOut does not sign back in',
      () async {
        saveSession(saraSession(now.add(const Duration(minutes: 40))));
        final answer = Completer<http.Response>();
        final services = liveServices((_) => answer.future);
        final auth = provider(services);
        await auth.restore();

        final refresh = auth.refreshIfNeeded(force: true);
        await pumpEventQueue();
        final out = auth.signOut();
        answer.complete(refreshed());
        await Future.wait([refresh, out]);
        await pumpEventQueue();

        expect(auth.isSignedIn, isFalse);
        expect(auth.hasRefreshTimer, isFalse);
        expect(services.db!.token, isNull);
        expect(await savedJson(), isNull);
        // The next cold start stays signed out.
        final next = provider(liveServices((_) async => fail('no request')));
        await next.restore();
        expect(next.isSignedIn, isFalse);
      },
    );
  });
}

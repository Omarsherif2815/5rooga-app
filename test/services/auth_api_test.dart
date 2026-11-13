import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/services/auth_api.dart';

final now = DateTime(2026, 11, 15, 20);

/// An AuthApi whose every request is answered by [handler].
AuthApi api(Future<http.Response> Function(http.Request request) handler) =>
    AuthApi(apiKey: 'test-key', client: MockClient(handler), now: () => now);

http.Response json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response firebaseError(String message) => json({
  'error': {'code': 400, 'message': message, 'errors': <Object>[]},
}, 400);

const signInBody = {
  'kind': 'identitytoolkit#VerifyPasswordResponse',
  'localId': 'uid-sara',
  'email': 'sara@example.com',
  'displayName': '',
  'idToken': 'id-1',
  'registered': true,
  'refreshToken': 'refresh-1',
  'expiresIn': '3600',
};

void main() {
  test('signUp posts email and password and returns a session', () async {
    late http.Request seen;
    final auth = api((request) async {
      seen = request;
      return json({...signInBody, 'kind': 'identitytoolkit#SignupNewUser'});
    });

    final session = await auth.signUp('sara@example.com', 'secret1');

    expect(seen.method, 'POST');
    expect(
      seen.url.toString(),
      'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=test-key',
    );
    expect(jsonDecode(seen.body), {
      'email': 'sara@example.com',
      'password': 'secret1',
      'returnSecureToken': true,
    });
    expect(session.uid, 'uid-sara');
    expect(session.email, 'sara@example.com');
    expect(session.idToken, 'id-1');
    expect(session.refreshToken, 'refresh-1');
    expect(session.expiresAt, now.add(const Duration(hours: 1)));
    expect(session.role, UserRole.member);
    expect(session.venueId, isNull);
  });

  test('signIn uses signInWithPassword', () async {
    late http.Request seen;
    final auth = api((request) async {
      seen = request;
      return json(signInBody);
    });

    final session = await auth.signIn('sara@example.com', 'secret1');

    expect(seen.url.path, '/v1/accounts:signInWithPassword');
    expect(seen.url.queryParameters, {'key': 'test-key'});
    expect(jsonDecode(seen.body)['returnSecureToken'], true);
    expect(session.uid, 'uid-sara');
    expect(session.idToken, 'id-1');
  });

  test('refresh sends a form body and reads the snake_case answer', () async {
    late http.Request seen;
    final auth = api((request) async {
      seen = request;
      return json({
        'access_token': 'id-2',
        'expires_in': '3600',
        'token_type': 'Bearer',
        'refresh_token': 'refresh-2',
        'id_token': 'id-2',
        'user_id': 'uid-sara',
        'project_id': '123',
      });
    });

    final tokens = await auth.refresh('refresh-1');

    expect(
      seen.url.toString(),
      'https://securetoken.googleapis.com/v1/token?key=test-key',
    );
    expect(
      seen.headers['content-type'],
      startsWith('application/x-www-form-urlencoded'),
    );
    expect(seen.bodyFields, {
      'grant_type': 'refresh_token',
      'refresh_token': 'refresh-1',
    });
    expect(tokens.uid, 'uid-sara');
    expect(tokens.idToken, 'id-2');
    expect(tokens.refreshToken, 'refresh-2');
    expect(tokens.expiresAt, now.add(const Duration(hours: 1)));
  });

  group('errors', () {
    Future<AuthException> failure(
      String message,
      Future<Object> Function(AuthApi auth) call,
    ) async {
      final auth = api((_) async => firebaseError(message));
      try {
        await call(auth);
      } on AuthException catch (e) {
        return e;
      }
      fail('expected an AuthException');
    }

    test('EMAIL_EXISTS', () async {
      final e = await failure('EMAIL_EXISTS', (a) => a.signUp('s@x.com', 'p'));
      expect(e.code, 'EMAIL_EXISTS');
      expect(e.message, 'That email already has an account. Sign in instead.');
    });

    test('WEAK_PASSWORD keeps only the code before the colon', () async {
      final e = await failure(
        'WEAK_PASSWORD : Password should be at least 6 characters',
        (a) => a.signUp('s@x.com', 'p'),
      );
      expect(e.code, 'WEAK_PASSWORD');
      expect(e.message, 'Use at least 6 characters.');
    });

    test('INVALID_LOGIN_CREDENTIALS', () async {
      final e = await failure(
        'INVALID_LOGIN_CREDENTIALS',
        (a) => a.signIn('s@x.com', 'wrong1'),
      );
      expect(e.code, 'INVALID_LOGIN_CREDENTIALS');
      expect(e.message, 'Wrong email or password.');
      expect(e.endsSession, isFalse);
    });

    test('TOO_MANY_ATTEMPTS_TRY_LATER with a sentence after a space', () async {
      final e = await failure(
        'TOO_MANY_ATTEMPTS_TRY_LATER : Access to this account has been '
        'temporarily disabled',
        (a) => a.signIn('s@x.com', 'p'),
      );
      expect(e.code, 'TOO_MANY_ATTEMPTS_TRY_LATER');
      expect(e.message, 'Too many tries. Wait a minute.');
    });

    test('a rejected refresh token ends the session', () async {
      final e = await failure('INVALID_REFRESH_TOKEN', (a) => a.refresh('r'));
      expect(e.code, 'INVALID_REFRESH_TOKEN');
      expect(e.endsSession, isTrue);
      expect(
        (await failure('TOKEN_EXPIRED', (a) => a.refresh('r'))).endsSession,
        isTrue,
      );
      expect(
        (await failure('USER_NOT_FOUND', (a) => a.refresh('r'))).endsSession,
        isTrue,
      );
    });

    test('an unknown or unreadable error is UNKNOWN', () async {
      final auth = api((_) async => http.Response('Bad gateway', 502));
      await expectLater(
        auth.signIn('s@x.com', 'p'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', 'UNKNOWN')
              .having(
                (e) => e.message,
                'message',
                'Something went wrong. Try again.',
              ),
        ),
      );
    });

    test('no connection is a network error, not a sign-out', () async {
      final auth = api((_) async => throw http.ClientException('offline'));
      await expectLater(
        auth.refresh('r'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', AuthException.network)
              .having((e) => e.endsSession, 'endsSession', isFalse)
              .having(
                (e) => e.message,
                'message',
                startsWith('No internet connection.'),
              ),
        ),
      );
    });
  });

  group('sendPasswordReset', () {
    test('asks Firebase for a PASSWORD_RESET email', () async {
      late http.Request seen;
      final auth = api((request) async {
        seen = request;
        return json({'email': 'sara@example.com'});
      });
      await auth.sendPasswordReset('sara@example.com');
      expect(
        seen.url.toString(),
        'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode'
        '?key=test-key',
      );
      expect(jsonDecode(seen.body), {
        'requestType': 'PASSWORD_RESET',
        'email': 'sara@example.com',
      });
    });

    test('an unknown email is not an error', () async {
      final auth = api((_) async => firebaseError('EMAIL_NOT_FOUND'));
      await auth.sendPasswordReset('nobody@example.com');
    });

    test('other errors are thrown', () async {
      final auth = api((_) async => throw http.ClientException('offline'));
      await expectLater(
        auth.sendPasswordReset('sara@example.com'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            AuthException.network,
          ),
        ),
      );
    });
  });

  group('Session', () {
    final session = Session(
      uid: 'uid-omar',
      email: 'omar@example.com',
      idToken: 'id-1',
      refreshToken: 'refresh-1',
      expiresAt: DateTime.utc(2026, 11, 15, 21),
      role: UserRole.venueManager,
      venueId: 'cafe-nile',
    );

    test('JSON round trip', () {
      final copy = Session.fromJson(
        jsonDecode(jsonEncode(session.toJson())) as Map<String, dynamic>,
      );
      expect(copy.uid, 'uid-omar');
      expect(copy.email, 'omar@example.com');
      expect(copy.idToken, 'id-1');
      expect(copy.refreshToken, 'refresh-1');
      expect(copy.expiresAt.isAtSameMomentAs(session.expiresAt), isTrue);
      expect(copy.role, UserRole.venueManager);
      expect(copy.isManager, isTrue);
      expect(copy.venueId, 'cafe-nile');
    });

    test('a member without a venue round-trips without venueId', () {
      final member = Session(
        uid: 'uid-sara',
        email: 'sara@example.com',
        idToken: 'id',
        refreshToken: 'r',
        expiresAt: DateTime.utc(2026),
      );
      final json = member.toJson();
      expect(json.containsKey('venueId'), isFalse);
      expect(json['role'], 'member');
      final copy = Session.fromJson(json);
      expect(copy.role, UserRole.member);
      expect(copy.venueId, isNull);
    });

    test('copyWith swaps the tokens and keeps the rest', () {
      final later = DateTime.utc(2026, 11, 15, 22);
      final refreshed = session.copyWith(
        idToken: 'id-2',
        refreshToken: 'refresh-2',
        expiresAt: later,
      );
      expect(refreshed.idToken, 'id-2');
      expect(refreshed.refreshToken, 'refresh-2');
      expect(refreshed.expiresAt, later);
      expect(refreshed.uid, 'uid-omar');
      expect(refreshed.role, UserRole.venueManager);
      expect(refreshed.venueId, 'cafe-nile');
    });

    test('expiresSoon', () {
      final expires = session.expiresAt;
      final margin = const Duration(minutes: 5);
      expect(
        session.expiresSoon(expires.subtract(const Duration(minutes: 10))),
        isFalse,
      );
      expect(
        session.expiresSoon(
          expires.subtract(const Duration(minutes: 4)),
          margin: margin,
        ),
        isTrue,
      );
      expect(session.expiresSoon(expires), isTrue);
    });
  });
}

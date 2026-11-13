import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/app_user.dart';
import '../models/session.dart';

/// A failed sign-up, sign-in or token refresh.
///
/// [code] is Firebase's error code, e.g. `EMAIL_EXISTS`. Firebase sometimes
/// adds a sentence after it (`WEAK_PASSWORD : Password should be at least
/// 6 characters`); only the code is kept. A lost connection has the code
/// [network].
class AuthException implements Exception {
  const AuthException(this.code);

  /// The code used when the phone could not reach Firebase.
  static const network = 'NETWORK_ERROR';

  /// Our own code (not Firebase's): someone already has the username.
  static const usernameTaken = 'USERNAME_TAKEN';

  /// Our own code: Change password was given the wrong current password.
  static const wrongPassword = 'WRONG_CURRENT_PASSWORD';

  final String code;

  /// The code from a Firebase error message: everything before the first
  /// space or colon.
  factory AuthException.fromMessage(String message) {
    final end = message.indexOf(RegExp('[ :]'));
    final code = (end == -1 ? message : message.substring(0, end)).trim();
    return AuthException(code.isEmpty ? 'UNKNOWN' : code);
  }

  /// True when the refresh token no longer works, so the user has to sign
  /// in again.
  bool get endsSession => const {
    'INVALID_REFRESH_TOKEN',
    'TOKEN_EXPIRED',
    'USER_NOT_FOUND',
    'USER_DISABLED',
  }.contains(code);

  /// A short sentence to show the user.
  String get message => switch (code) {
    'EMAIL_EXISTS' => 'That email already has an account. Sign in instead.',
    'WEAK_PASSWORD' => 'Use at least 6 characters.',
    'INVALID_LOGIN_CREDENTIALS' ||
    'EMAIL_NOT_FOUND' ||
    'INVALID_PASSWORD' => 'Wrong email or password.',
    'INVALID_EMAIL' => 'Enter a valid email address.',
    'TOO_MANY_ATTEMPTS_TRY_LATER' => 'Too many tries. Wait a minute.',
    'USER_DISABLED' => 'This account has been turned off.',
    'CREDENTIAL_TOO_OLD_LOGIN_AGAIN' =>
      'Please sign out and sign in again, then try once more.',
    usernameTaken => 'That username is taken. Pick another one.',
    wrongPassword => 'Your current password is wrong.',
    network =>
      'No internet connection. Check your Wi-Fi or mobile data and '
          'try again.',
    _ => 'Something went wrong. Try again.',
  };

  @override
  String toString() => 'AuthException($code)';
}

/// New tokens from [AuthApi.refresh].
class AuthTokens {
  const AuthTokens({
    required this.uid,
    required this.idToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String uid;
  final String idToken;
  final String refreshToken;
  final DateTime expiresAt;
}

/// Firebase Auth over REST (email and password), using the web API key.
///
/// Sign-up and sign-in return a [Session] with the member role; the
/// AuthProvider then reads the real role and venue from `users/{uid}`.
class AuthApi {
  AuthApi({required this.apiKey, http.Client? client, DateTime Function()? now})
    : _client = client ?? http.Client(),
      _now = now ?? DateTime.now;

  final String apiKey;
  final http.Client _client;
  final DateTime Function() _now;

  static const _accounts = 'https://identitytoolkit.googleapis.com/v1/accounts';
  static const _tokenUrl = 'https://securetoken.googleapis.com/v1/token';

  /// Creates an account. Throws [AuthException] (e.g. `EMAIL_EXISTS`).
  Future<Session> signUp(String email, String password) =>
      _withPassword('signUp', email, password);

  /// Signs in. Throws [AuthException] (e.g. `INVALID_LOGIN_CREDENTIALS`).
  Future<Session> signIn(String email, String password) =>
      _withPassword('signInWithPassword', email, password);

  /// Asks Firebase to email a "reset your password" link to [email].
  ///
  /// An unknown email is not an error here: the app says the same thing
  /// either way, so nobody can test which emails have an account.
  Future<void> sendPasswordReset(String email) async {
    try {
      await _post(
        Uri.parse('$_accounts:sendOobCode?key=$apiKey'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'requestType': 'PASSWORD_RESET', 'email': email}),
      );
    } on AuthException catch (e) {
      if (e.code != 'EMAIL_NOT_FOUND') rethrow;
    }
  }

  /// Sets a new password for the account behind [idToken]
  /// (`accounts:update`). Firebase signs the old tokens out, so the answer
  /// carries new ones; keep them. Throws [AuthException], e.g.
  /// `WEAK_PASSWORD` or `CREDENTIAL_TOO_OLD_LOGIN_AGAIN`.
  Future<AuthTokens> changePassword(String idToken, String newPassword) async {
    final body = await _post(
      Uri.parse('$_accounts:update?key=$apiKey'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'idToken': idToken,
        'password': newPassword,
        'returnSecureToken': true,
      }),
    );
    return AuthTokens(
      uid: body['localId'] as String,
      idToken: body['idToken'] as String,
      refreshToken: body['refreshToken'] as String,
      expiresAt: _expiresAt(body['expiresIn']),
    );
  }

  /// Swaps [refreshToken] for a new ID token. The answer uses snake_case
  /// (`id_token`, `user_id`), unlike sign-in.
  Future<AuthTokens> refresh(String refreshToken) async {
    final body = await _post(
      Uri.parse('$_tokenUrl?key=$apiKey'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {'grant_type': 'refresh_token', 'refresh_token': refreshToken},
    );
    return AuthTokens(
      uid: body['user_id'] as String,
      idToken: body['id_token'] as String,
      refreshToken: body['refresh_token'] as String,
      expiresAt: _expiresAt(body['expires_in']),
    );
  }

  Future<Session> _withPassword(
    String action,
    String email,
    String password,
  ) async {
    final body = await _post(
      Uri.parse('$_accounts:$action?key=$apiKey'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'password': password,
        'returnSecureToken': true,
      }),
    );
    return Session(
      uid: body['localId'] as String,
      email: body['email'] as String? ?? email,
      idToken: body['idToken'] as String,
      refreshToken: body['refreshToken'] as String,
      expiresAt: _expiresAt(body['expiresIn']),
      role: UserRole.member,
    );
  }

  /// Firebase sends the lifetime in seconds, as a string ("3600").
  DateTime _expiresAt(Object? expiresIn) {
    final seconds = int.tryParse('$expiresIn') ?? 3600;
    return _now().add(Duration(seconds: seconds));
  }

  /// Sends one POST and returns the JSON answer, or throws [AuthException].
  Future<Map<String, dynamic>> _post(
    Uri uri, {
    required Map<String, String> headers,
    required Object body,
  }) async {
    final http.Response response;
    try {
      response = await _client.post(uri, headers: headers, body: body);
    } on http.ClientException {
      // No connection (the http package wraps socket errors in this).
      throw const AuthException(AuthException.network);
    }
    Object? json;
    try {
      json = jsonDecode(response.body);
    } on FormatException {
      json = null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (json is Map<String, dynamic>) return json;
      throw const AuthException('UNKNOWN');
    }
    final error = json is Map ? json['error'] : null;
    final message = error is Map ? error['message'] : null;
    throw message is String
        ? AuthException.fromMessage(message)
        : const AuthException('UNKNOWN');
  }
}

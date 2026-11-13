import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../logic/money.dart';

/// A payment the backend refused (or that couldn't be checked), with the
/// text to show. [code] is the backend's error code, e.g. `AMOUNT_MISMATCH`.
class BackendException implements Exception {
  const BackendException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'BackendException($code): $message';
}

/// Shown when the app has no backend: AI is off in demo mode, or
/// `BACKEND_URL` is missing from `.env` (`.env` is packed into the app when
/// it's built, so a hot reload isn't enough).
String aiOffText({required bool demo}) => demo
    ? 'AI suggestions are off in demo mode.'
    : "AI isn't set up in this app: add BACKEND_URL to .env, then stop "
          'the app and run it again.';

/// Says which cause made an AI request fail: the server isn't set up, the
/// user is signed out, the AI timed out, Google has no such model, the
/// outing is gone, another server error, or no connection.
String aiErrorText(Object error) => switch (error) {
  BackendException(code: 'AI_NOT_SET_UP' || 'NOT_SET_UP') =>
    "The server isn't set up for AI yet.",
  BackendException(code: 'NO_TOKEN' || 'BAD_TOKEN') =>
    "You're signed out. Sign in again, then try again.",
  BackendException(code: 'AI_TIMEOUT') ||
  TimeoutException() => 'The AI took too long to answer. Try again.',
  BackendException(code: 'AI_NO_MODEL') =>
    "The server's AI model wasn't found (Google 404). The server needs a "
        'current GEMINI_MODEL.',
  BackendException(code: 'NOT_FOUND') =>
    "This outing isn't on the server any more. Make a new outing.",
  BackendException(:final message) => 'Server error: $message',
  _ => 'No connection to the server. Check your internet.',
};

/// What the AI suggests for "who pays 0" ([BackendApi.splitRules]).
class SplitRules {
  const SplitRules({
    required this.exceptions,
    required this.note,
    required this.ignored,
  });

  /// Member id → reason, e.g. `{'omar': 'Birthday'}`. Only people going.
  final Map<String, String> exceptions;

  /// A one-line summary, e.g. "Omar pays 0 (Birthday)."; null when empty.
  final String? note;

  /// What the AI understood but the app can't do, e.g. "Sara covers Mariam".
  final List<String> ignored;
}

/// Our Vercel backend (`BACKEND_URL` in `.env`). Each request carries the
/// user's sign-in token, so the backend knows who is paying.
///
/// Card payments go through Paymob in TEST MODE (sandbox: no real money).
class BackendApi {
  BackendApi({
    required String baseUrl,
    http.Client? client,
    this.paymentTimeout = const Duration(seconds: 15),
  }) : baseUrl = baseUrl.endsWith('/')
           ? baseUrl.substring(0, baseUrl.length - 1)
           : baseUrl,
       _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  /// Long enough for a cold start of the function.
  final Duration paymentTimeout;

  /// The AI needs a little longer (the backend waits for Gemini).
  static const _aiTimeout = Duration(seconds: 20);

  /// The signed-in user's ID token (set by `Services.setToken`).
  String? token;

  /// Starts a card payment with Paymob (TEST MODE) for the outing
  /// [outingId]: the share (`kind` "share", with [pointsUsed] points off)
  /// or the deposit ("deposit"). The backend checks [amount] like any
  /// payment and answers the Paymob checkout page to open. Nothing is paid
  /// yet: Paymob tells the backend (webhook) when the card payment went
  /// through, and the live outing then shows "Paid".
  ///
  /// Throws a [BackendException] when the backend refuses (e.g. 503
  /// `PAYMOB_NOT_SET_UP`, 409 `ALREADY_PAID`), a `TimeoutException` when it
  /// doesn't answer in time and an `http.ClientException` when there is no
  /// connection.
  Future<Uri> startCardPayment({
    required String outingId,
    required String kind,
    required Money amount,
    required int pointsUsed,
  }) async {
    final (status, json) = await _post('/api/payments/paymob/start', {
      'outingId': outingId,
      'kind': kind,
      'amount': amount.piastres,
      'pointsUsed': pointsUsed,
    }, paymentTimeout);
    final url = json['checkoutUrl'];
    if (status == 200 && url is String && url.startsWith('https://')) {
      return Uri.parse(url);
    }
    throw _error(status, json, "Couldn't start the card payment. Try again.");
  }

  /// Organizer: asks the AI (Gemini, on the backend) who pays 0 from a
  /// sentence like "It's Omar's birthday, he doesn't pay". Writes nothing;
  /// the app shows the [SplitRules] and the organizer applies them.
  ///
  /// Throws like [startCardPayment]; the code `AI_NOT_SET_UP` means the backend
  /// has no Gemini key yet.
  Future<SplitRules> splitRules({
    required String outingId,
    required String text,
  }) async {
    final (status, json) = await _post('/api/ai/split-rules', {
      'outingId': outingId,
      'text': text,
    }, _aiTimeout);
    if (status != 200) {
      throw _error(status, json, "Couldn't read that.");
    }
    final exceptions = <String, String>{};
    for (final e in json['exceptions'] is List ? json['exceptions'] : []) {
      if (e is Map && e['memberId'] is String && e['reason'] is String) {
        exceptions[e['memberId'] as String] = e['reason'] as String;
      }
    }
    final note = json['note'];
    return SplitRules(
      exceptions: exceptions,
      note: note is String && note.isNotEmpty ? note : null,
      ignored: [
        for (final i in json['ignored'] is List ? json['ignored'] : [])
          if (i is String) i,
      ],
    );
  }

  /// Asks the AI (Gemini, on the backend) for up to 3 of our venues that
  /// fit a wish like "Something active and cheap near Zamalek", for a
  /// group of [groupSize]. Returns venue id → short reason, best first.
  /// Writes nothing.
  ///
  /// Throws like [splitRules].
  Future<Map<String, String>> venueSuggestions({
    required String prompt,
    required int groupSize,
  }) async {
    final (status, json) = await _post('/api/ai/venue-suggestions', {
      'prompt': prompt,
      'groupSize': groupSize,
    }, _aiTimeout);
    if (status != 200) {
      throw _error(status, json, "Couldn't suggest places.");
    }
    return {
      for (final s in json['suggestions'] is List ? json['suggestions'] : [])
        if (s is Map && s['venueId'] is String)
          s['venueId'] as String: s['reason'] is String
              ? s['reason'] as String
              : '',
    };
  }

  /// Tells the backend that [event] (e.g. `bookingAccepted`) just happened
  /// in the outing [outingId], so it writes an update in the recipients'
  /// notifications and sends them a push. [to] names the people for
  /// `invited` and `cashConfirmed`; for the other events the backend works out who to
  /// tell from the outing itself.
  ///
  /// Throws like [startCardPayment]. The app calls it fire and forget.
  Future<void> notify(String event, String outingId, {List<String>? to}) async {
    final (status, json) = await _post('/api/notify', {
      'event': event,
      'outingId': outingId,
      'to': ?to,
    }, const Duration(seconds: 10));
    if (status != 200) throw _error(status, json, "Couldn't send the update.");
  }

  /// Asks the backend to push "Test notification" to the signed-in user's
  /// own phones (`POST /api/notify/test`). Returns how many saved phones it
  /// [tried] and how many [succeeded]. Throws like [startCardPayment].
  Future<({int tried, int succeeded})> sendTestPush() async {
    final (status, json) = await _post(
      '/api/notify/test',
      {},
      const Duration(seconds: 10),
    );
    if (status != 200) throw _error(status, json, "Couldn't send the test.");
    return (
      tried: (json['tried'] as num?)?.toInt() ?? 0,
      succeeded: (json['succeeded'] as num?)?.toInt() ?? 0,
    );
  }

  /// Sends a friend request to [toUid] (`POST /api/friends/request`). The
  /// server writes `friendRequests/{toUid}/{me}` and tells them (inbox and
  /// push). Throws like [startCardPayment].
  Future<void> sendFriendRequest(String toUid) async {
    final (status, json) = await _post('/api/friends/request', {
      'toUid': toUid,
    }, const Duration(seconds: 10));
    if (status != 200) {
      throw _error(status, json, "Couldn't send the request.");
    }
  }

  /// Accepts [fromUid]'s friend request (`POST /api/friends/accept`). The
  /// server checks the request exists, makes both people friends of each
  /// other and tells the sender. Throws like [startCardPayment].
  Future<void> acceptFriendRequest(String fromUid) async {
    final (status, json) = await _post('/api/friends/accept', {
      'fromUid': fromUid,
    }, const Duration(seconds: 10));
    if (status != 200) throw _error(status, json, "Couldn't accept.");
  }

  /// Ends the friendship with [uid] on both sides
  /// (`POST /api/friends/remove`). With [block] the server also writes
  /// `users/{me}/blocked/{uid}` and drops requests both ways.
  Future<void> removeFriend(String uid, {bool block = false}) async {
    final (status, json) = await _post('/api/friends/remove', {
      'uid': uid,
      'block': block,
    }, const Duration(seconds: 10));
    if (status != 200) throw _error(status, json, "Couldn't do that.");
  }

  /// POSTs [body] as JSON to [path] with the sign-in token. Returns the
  /// status code and the JSON answer (empty when it isn't a JSON object).
  Future<(int, Map)> _post(
    String path,
    Map<String, Object?> body,
    Duration timeout,
  ) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl$path'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${token ?? ''}',
          },
          body: jsonEncode(body),
        )
        .timeout(timeout);
    debugPrint('Backend $path: ${response.statusCode}');
    Object? json;
    try {
      json = jsonDecode(response.body);
    } on FormatException {
      json = null;
    }
    return (response.statusCode, json is Map ? json : const {});
  }

  /// The backend's `{error, message}` answer as a [BackendException].
  BackendException _error(int status, Map json, String fallback) {
    final message = json['message'];
    return BackendException(
      json['error'] is String ? json['error'] as String : 'HTTP_$status',
      message is String && message.isNotEmpty ? message : fallback,
    );
  }
}

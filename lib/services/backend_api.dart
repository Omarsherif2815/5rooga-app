import 'dart:convert';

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

/// What the backend answers after an online payment.
class OnlinePayment {
  const OnlinePayment({
    required this.pointsUsed,
    required this.pointsEarned,
    required this.balance,
  });

  final int pointsUsed;
  final int pointsEarned;

  /// The user's points balance after this payment.
  final int balance;
}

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
/// Online payments are SIMULATED: the backend checks the amount and
/// records the payment; no money moves.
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

  /// Pays [amount] of the outing [outingId] online: the share (`kind`
  /// "share", with [pointsUsed] points off) or the deposit ("deposit").
  ///
  /// Paying twice is refused by the backend (409 `ALREADY_PAID`).
  /// Throws a [BackendException] when the backend refuses, a
  /// `TimeoutException` when it doesn't answer in time and an
  /// `http.ClientException` when there is no connection.
  Future<OnlinePayment> payOnline({
    required String outingId,
    required String kind,
    required Money amount,
    required int pointsUsed,
  }) async {
    final (status, json) = await _post('/api/payments/online', {
      'outingId': outingId,
      'kind': kind,
      'amount': amount.piastres,
      'pointsUsed': pointsUsed,
    }, paymentTimeout);
    if (status == 200 && json['ok'] == true) {
      return OnlinePayment(
        pointsUsed: (json['pointsUsed'] as num?)?.toInt() ?? 0,
        pointsEarned: (json['pointsEarned'] as num?)?.toInt() ?? 0,
        balance: (json['balance'] as num?)?.toInt() ?? 0,
      );
    }
    throw _error(status, json, "The payment didn't go through. Try again.");
  }

  /// Organizer: asks the AI (Gemini, on the backend) who pays 0 from a
  /// sentence like "It's Omar's birthday, he doesn't pay". Writes nothing;
  /// the app shows the [SplitRules] and the organizer applies them.
  ///
  /// Throws like [payOnline]; the code `AI_NOT_SET_UP` means the backend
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
  /// Inbox and sends them a push. [to] names the people for `invited` and
  /// `cashConfirmed`; for the other events the backend works out who to
  /// tell from the outing itself.
  ///
  /// Throws like [payOnline]. The app calls it fire and forget.
  Future<void> notify(String event, String outingId, {List<String>? to}) async {
    final (status, json) = await _post('/api/notify', {
      'event': event,
      'outingId': outingId,
      'to': ?to,
    }, const Duration(seconds: 10));
    if (status != 200) throw _error(status, json, "Couldn't send the update.");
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

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/backend_api.dart';
import 'package:rooga/services/services.dart';

import '../helpers.dart';
import 'finishing_test.dart' show tapText;

/// Two of our venues, and one the app doesn't know (left out).
final _answer = {
  'suggestions': [
    {'venueId': 'smash-padel', 'reason': 'Active, in Zamalek'},
    {'venueId': 'made-up', 'reason': 'Not ours'},
    {'venueId': 'cafe-nile', 'reason': 'Cheap dinner after'},
  ],
};

BackendApi _backend(MockClientHandler handler) =>
    BackendApi(baseUrl: 'https://backend.test', client: MockClient(handler))
      ..token = 'id-youssef';

/// Is the venue [name] ticked on the New outing form?
bool _picked(WidgetTester tester, String name) => tester
    .widget<CheckboxListTile>(
      find.ancestor(
        of: find.text(name),
        matching: find.byType(CheckboxListTile),
      ),
    )
    .value!;

void main() {
  test('venueSuggestions sends the wish and reads the answer', () async {
    late http.Request sent;
    final api = _backend((request) async {
      sent = request;
      return http.Response(jsonEncode(_answer), 200);
    });

    final result = await api.venueSuggestions(prompt: 'Padel', groupSize: 3);

    expect(
      sent.url.toString(),
      'https://backend.test/api/ai/venue-suggestions',
    );
    expect(sent.headers['Authorization'], 'Bearer id-youssef');
    expect(jsonDecode(sent.body), {'prompt': 'Padel', 'groupSize': 3});
    expect(result, {
      'smash-padel': 'Active, in Zamalek',
      'made-up': 'Not ours',
      'cafe-nile': 'Cheap dinner after',
    });
  });

  Future<void> openSheet(WidgetTester tester, MockClientHandler handler) async {
    await pumpRoute(
      tester,
      Routes.newOuting,
      services: Services(backend: _backend(handler)),
    );
    await tapText(tester, 'Suggest places');
    await tester.enterText(
      find.byType(TextField).last,
      'Something active near Zamalek',
    );
    await tapText(tester, 'Suggest');
  }

  testWidgets('suggestions are ticked and added to places', (tester) async {
    await openSheet(
      tester,
      (_) async => http.Response(jsonEncode(_answer), 200),
    );

    expect(find.text('Active, in Zamalek'), findsOneWidget);
    expect(find.text('Add 2 to places'), findsOneWidget);
    expect(find.text('Cheap dinner after'), findsOneWidget);
    expect(find.text('Not ours'), findsNothing);

    // Untick Café Nile, keep the padel court.
    await tapText(tester, 'Cheap dinner after');
    await tapText(tester, 'Add 1 to places');

    expect(find.textContaining('to places'), findsNothing);
    expect(_picked(tester, 'Zamalek Smash Padel'), isTrue);
    expect(_picked(tester, 'Café Nile'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failure says so and offers "Pick places yourself"', (
    tester,
  ) async {
    await openSheet(
      tester,
      (_) async => http.Response(
        jsonEncode({
          'error': 'AI_TIMEOUT',
          'message': 'The AI took too long to answer.',
        }),
        504,
      ),
    );

    expect(
      find.text('The AI took too long to answer. Try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('to places'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);

    await tapText(tester, 'Pick places yourself');
    expect(find.text('What do you feel like?'), findsNothing);
    expect(_picked(tester, 'Café Nile'), isFalse);
  });

  testWidgets('no backend: says AI is not set up', (tester) async {
    await pumpRoute(tester, Routes.newOuting);
    await tapText(tester, 'Suggest places');

    expect(find.text(aiOffText(demo: true)), findsOneWidget);
    expect(find.text('Pick places yourself'), findsOneWidget);
  });

  test('aiErrorText says which cause happened', () {
    String text(String code) => aiErrorText(BackendException(code, 'Boom.'));
    expect(text('AI_NOT_SET_UP'), "The server isn't set up for AI yet.");
    expect(text('NOT_SET_UP'), "The server isn't set up for AI yet.");
    expect(text('BAD_TOKEN'), contains('signed out'));
    // Timeouts and busy answers show the server's own text (it lists the
    // models it tried).
    expect(
      aiErrorText(
        BackendException(
          'AI_TIMEOUT',
          'The AI took too long to answer. Tried: m1 slow.',
        ),
      ),
      'The AI took too long to answer. Tried: m1 slow. Try again.',
    );
    expect(text('AI_BUSY'), 'Boom. Try again.');
    expect(aiErrorText(TimeoutException('slow')), contains('too long'));
    expect(text('AI_FAILED'), 'Server error: Boom.');
    expect(text('AI_NO_MODEL'), contains('model'));
    expect(text('NOT_FOUND'), contains("isn't on the server"));
    expect(aiErrorText(http.ClientException('no net')), contains('connection'));
    expect(aiOffText(demo: false), contains('BACKEND_URL'));
  });

  testWidgets('a 401 says the user is signed out', (tester) async {
    await openSheet(
      tester,
      (_) async => http.Response(
        jsonEncode({'error': 'BAD_TOKEN', 'message': 'Please sign in again.'}),
        401,
      ),
    );

    expect(
      find.text("You're signed out. Sign in again, then try again."),
      findsOneWidget,
    );
  });
}

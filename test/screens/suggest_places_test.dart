import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/new_outing/suggest_places_sheet.dart';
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

  Future<void> openSheet(
    WidgetTester tester,
    MockClientHandler handler,
    ThemeMode mode,
  ) async {
    await pumpRoute(
      tester,
      Routes.newOuting,
      mode: mode,
      services: Services(backend: _backend(handler)),
    );
    await tapText(tester, 'Suggest places');
    await tester.enterText(
      find.byType(TextField).last,
      'Something active near Zamalek',
    );
    await tapText(tester, 'Suggest');
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('suggestions are ticked and added to places (${mode.name})', (
      tester,
    ) async {
      await openSheet(
        tester,
        (_) async => http.Response(jsonEncode(_answer), 200),
        mode,
      );

      expect(find.text('Active, in Zamalek'), findsOneWidget);
      expect(find.text('Cheap dinner after'), findsOneWidget);
      expect(find.text('Not ours'), findsNothing);

      // Untick Café Nile, keep the padel court.
      await tapText(tester, 'Cheap dinner after');
      await tapText(tester, 'Add to places');

      expect(find.text('Add to places'), findsNothing);
      expect(_picked(tester, 'Zamalek Smash Padel'), isTrue);
      expect(_picked(tester, 'Café Nile'), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a failure says so and offers "Pick places yourself"', (
    tester,
  ) async {
    await openSheet(
      tester,
      (_) async => http.Response(
        jsonEncode({'error': 'AI_TIMEOUT', 'message': 'Too slow.'}),
        504,
      ),
      ThemeMode.light,
    );

    expect(find.text(suggestFailedText), findsOneWidget);
    expect(find.text('Add to places'), findsNothing);

    await tapText(tester, 'Pick places yourself');
    expect(find.text('What do you feel like?'), findsNothing);
    expect(_picked(tester, 'Café Nile'), isFalse);
  });

  testWidgets('no backend: says AI is not set up', (tester) async {
    await pumpRoute(tester, Routes.newOuting);
    await tapText(tester, 'Suggest places');

    expect(find.text(suggestNotSetUpText), findsOneWidget);
    expect(find.text('Pick places yourself'), findsOneWidget);
  });
}

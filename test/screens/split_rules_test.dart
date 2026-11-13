import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/bill/exceptions_sheet.dart';
import 'package:rooga/services/backend_api.dart';
import 'package:rooga/services/services.dart';

import '../helpers.dart';
import 'finishing_test.dart' show organisedDinner, tapText;

/// The backend's answer for "It's Omar's birthday, Sara covers Mariam".
final _answer = {
  'exceptions': [
    {'memberId': 'omar', 'reason': 'Birthday'},
    {'memberId': 'nobody', 'reason': 'Guest'}, // not going: left out
  ],
  'note': 'Omar pays 0 (Birthday).',
  'ignored': ['Sara covers Mariam (not supported)'],
};

BackendApi _backend(MockClientHandler handler) =>
    BackendApi(baseUrl: 'https://backend.test', client: MockClient(handler))
      ..token = 'id-youssef';

void main() {
  test('splitRules sends the sentence and reads the suggestion', () async {
    late http.Request sent;
    final api = _backend((request) async {
      sent = request;
      return http.Response(jsonEncode(_answer), 200);
    });

    final rules = await api.splitRules(outingId: '-Nx1', text: 'Omar!');

    expect(sent.url.toString(), 'https://backend.test/api/ai/split-rules');
    expect(sent.headers['Authorization'], 'Bearer id-youssef');
    expect(jsonDecode(sent.body), {'outingId': '-Nx1', 'text': 'Omar!'});
    expect(rules.exceptions, {'omar': 'Birthday', 'nobody': 'Guest'});
    expect(rules.note, 'Omar pays 0 (Birthday).');
    expect(rules.ignored, ['Sara covers Mariam (not supported)']);
  });

  test('a missing Gemini key comes back as AI_NOT_SET_UP', () async {
    final api = _backend(
      (_) async => http.Response(
        jsonEncode({
          'error': 'AI_NOT_SET_UP',
          'message': "AI suggestions aren't set up yet.",
        }),
        503,
      ),
    );
    expect(
      api.splitRules(outingId: '-Nx1', text: 'x'),
      throwsA(
        isA<BackendException>().having((e) => e.code, 'code', 'AI_NOT_SET_UP'),
      ),
    );
  });

  test('setExceptions keeps the AI note; a manual save removes it', () {
    final (outings, id) = organisedDinner();
    outings.setExceptions(id, {'omar': 'Birthday'}, note: 'Omar pays 0.');
    expect(outings.byId(id).exceptionReasons, {'omar': 'Birthday'});
    expect(outings.byId(id).exceptionsNote, 'Omar pays 0.');

    outings.setExceptions(id, {'omar': 'Birthday'});
    expect(outings.byId(id).exceptionsNote, isNull);
  });

  Future<void> openSheet(
    WidgetTester tester,
    MockClientHandler handler,
    ThemeMode mode,
  ) async {
    final (outings, id) = organisedDinner();
    await pumpRoute(
      tester,
      Routes.bill,
      arguments: id,
      outings: outings,
      mode: mode,
      services: Services(backend: _backend(handler)),
    );
    await tapText(tester, 'Review');
    await tester.enterText(
      find.byType(TextField),
      "It's Omar's birthday, Sara covers Mariam",
    );
    await tapText(tester, 'Suggest');
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('preview, then Apply saves who pays 0 (${mode.name})', (
      tester,
    ) async {
      await openSheet(
        tester,
        (_) async => http.Response(jsonEncode(_answer), 200),
        mode,
      );

      expect(find.text('Omar pays 0 (Birthday).'), findsOneWidget);
      expect(find.text('Omar · Birthday'), findsOneWidget);
      expect(find.textContaining('Guest'), findsNothing);
      expect(
        find.text('Not applied: Sara covers Mariam (not supported)'),
        findsOneWidget,
      );

      await tapText(tester, 'Apply');

      expect(find.text('The bill is split again.'), findsOneWidget);
      // The bill's exceptions card shows the AI's note.
      expect(find.text('Omar pays 0 (Birthday).'), findsOneWidget);
      expect(find.text('EXCEPTIONS (AI)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a 504 shows the fallback; the manual list stays', (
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

    expect(find.text(aiFallbackText), findsOneWidget);
    expect(find.text('Apply'), findsNothing);
    expect(find.text('Save and split again'), findsOneWidget);
  });

  testWidgets('no backend: says AI is not set up, manual list works', (
    tester,
  ) async {
    final (outings, id) = organisedDinner();
    await pumpRoute(tester, Routes.bill, arguments: id, outings: outings);
    await tapText(tester, 'Review');

    expect(find.text(aiNotSetUpText), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Save and split again'), findsOneWidget);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:rooga/providers/notifications_provider.dart';
import 'package:rooga/screens/notifications/notifications_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/backend_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/theme/app_theme.dart';

import '../helpers.dart';

/// #21: "Send me a test notification" on the Notifications screen asks the
/// backend to push to this user's own phones and shows the result.
void main() {
  const tooltip = 'Send me a test notification';

  /// A live app whose backend answers [answer] (with [status]) to
  /// `/api/notify/test`. Every backend request goes to [log].
  Services live(
    List<http.Request> log,
    Map<String, Object?> answer, [
    int status = 200,
  ]) {
    final client = MockClient((request) async {
      log.add(request);
      return http.Response(jsonEncode(answer), status);
    });
    return Services(
      db: DbApi(baseUrl: 'https://rooga-test.firebaseio.com', client: client),
      auth: AuthApi(apiKey: 'test-key', client: client),
      backend: BackendApi(baseUrl: 'https://backend.test', client: client),
    );
  }

  Future<void> pumpScreen(WidgetTester tester, Services services) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<Services>.value(value: services),
          ChangeNotifierProvider(create: (_) => NotificationsProvider()),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const NotificationsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sends the test and shows how many phones got it', (
    tester,
  ) async {
    final log = <http.Request>[];
    await pumpScreen(
      tester,
      live(log, {'ok': true, 'tried': 1, 'succeeded': 1}),
    );

    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();

    expect(log.single.url.path, '/api/notify/test');
    expect(log.single.method, 'POST');
    expect(
      find.text('Test notification sent to 1 of 1 phone.'),
      findsOneWidget,
    );
  });

  testWidgets('a server error is shown', (tester) async {
    final log = <http.Request>[];
    final answer = {'error': 'NOT_SET_UP', 'message': 'Not set up.'};
    await pumpScreen(tester, live(log, answer, 503));

    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();

    expect(find.text('Server error: Not set up.'), findsOneWidget);
  });

  testWidgets('the demo has no test button', (tester) async {
    await pumpScreen(tester, const Services.demo());
    expect(find.byTooltip(tooltip), findsNothing);
  });

  test('testPushText explains each result', () {
    expect(testPushText(0, 0), contains('Allow notifications'));
    expect(testPushText(2, 0), contains("couldn't reach"));
    expect(testPushText(2, 2), 'Test notification sent to 2 of 2 phones.');
  });
}

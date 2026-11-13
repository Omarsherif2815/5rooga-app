import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/payments_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/theme/app_theme.dart';

import '../helpers.dart';
import '../providers/outings_live_test.dart'
    show FakeOutingsApi, orderJson, seeded, session;

/// A booked outing at Café Nile organised by Youssef; Youssef and Sara
/// have ordered.
Map<String, Object?> confirmedJson() => {
  ...orderJson(),
  'status': 'confirmed',
  'orders': {
    'youssef': {'grill': 1},
    'sara': {'shawarma': 1},
  },
  'ordersConfirmed': {'youssef': true, 'sara': true},
};

Future<void> settleLive(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(Duration.zero);
  }
}

/// The live bill page of `-N5`, as [uid] sees it.
Future<OutingsProvider> pumpLiveBill(
  WidgetTester tester,
  String uid, {
  ThemeMode mode = ThemeMode.light,
}) async {
  final db = seeded('-N5', confirmedJson());
  final outings = OutingsProvider(null, FakeOutingsApi(db))
    ..useSession(session(uid));
  addTearDown(outings.dispose);
  final user = UserProvider();
  usePhoneScreen(tester);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: outings),
        ChangeNotifierProvider.value(value: user),
        ChangeNotifierProvider(
          create: (_) => PaymentsProvider(outings: outings, user: user),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        onGenerateInitialRoutes: (_) => [
          onGenerateRoute(
            const RouteSettings(name: Routes.bill, arguments: '-N5'),
          ),
        ],
        onGenerateRoute: onGenerateRoute,
      ),
    ),
  );
  await settleLive(tester);
  return outings;
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('the organizer closes the bill, then can pay (${mode.name})', (
      tester,
    ) async {
      final outings = await pumpLiveBill(tester, 'youssef', mode: mode);
      expect(find.text('Paying opens once the bill is closed.'), findsOne);

      await tester.tap(find.widgetWithText(FilledButton, 'Close the bill'));
      await tester.pumpAndSettle();
      expect(find.text('Close the bill?'), findsOneWidget);
      // The sheet's button (the card's is behind it).
      await tester.tap(
        find.widgetWithText(FilledButton, 'Close the bill').last,
      );
      await settleLive(tester);
      await tester.pumpAndSettle();

      expect(outings.byId('-N5').status, OutingStatus.billClosed);
      expect(find.text('Bill closed. Everyone can pay now.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Close the bill'), findsNothing);
      expect(find.text('Paying opens once the bill is closed.'), findsNothing);
      expect(find.textContaining(RegExp(r'^Pay \d')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a member waits for the organizer and has no close card', (
    tester,
  ) async {
    await pumpLiveBill(tester, 'sara');
    expect(
      find.text('Waiting for Youssef to close the bill. You can pay then.'),
      findsOneWidget,
    );
    expect(find.text('Close the bill'), findsNothing);
  });

  testWidgets('the demo has no close card', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'padel-doubles');
    expect(find.text('Close the bill'), findsNothing);
  });
}

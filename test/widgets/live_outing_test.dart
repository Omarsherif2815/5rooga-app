import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:rooga/widgets/live_outing.dart';

import '../helpers.dart';
import '../providers/outings_live_test.dart'
    show FakeOutingsApi, SharedDb, seeded, session, voteJson;

const gone = 'This outing is no longer available';

/// Shows the outing's name, read only from the `StreamProvider`.
Widget nameFromStream(BuildContext context) =>
    Scaffold(body: Text('Name: ${context.watch<Outing?>()!.name}'));

/// Youssef's live provider on [db], following his session.
OutingsProvider livePhone(SharedDb db) {
  final outings = OutingsProvider(null, FakeOutingsApi(db))
    ..useSession(session('youssef'));
  addTearDown(outings.dispose);
  return outings;
}

Future<void> pumpLive(
  WidgetTester tester,
  OutingsProvider outings,
  String outingId, {
  ThemeMode mode = ThemeMode.light,
}) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: outings,
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        home: LiveOuting(outingId: outingId, builder: nameFromStream),
      ),
    ),
  );
}

/// Lets the fake database's reads, writes and stream events run.
Future<void> settleLive(WidgetTester tester) async {
  // Zero-length timers too (the fake database answers after one).
  for (var i = 0; i < 10; i++) {
    await tester.pump(Duration.zero);
  }
}

void main() {
  testWidgets('an update arrives through the stream', (tester) async {
    final db = seeded('-N1', voteJson());
    final outings = livePhone(db);
    await pumpLive(tester, outings, '-N1');
    await settleLive(tester);
    expect(find.text('Name: Friday dinner'), findsOneWidget);

    db.apply({'outings/-N1/name': 'Dinner on the Nile'});
    await settleLive(tester);
    expect(find.text('Name: Dinner on the Nile'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing id shows a spinner, then "no longer available"', (
    tester,
  ) async {
    final db = SharedDb();
    // Opened before the session's streams start (e.g. from a notification
    // at startup).
    final outings = livePhone(db);
    await pumpLive(tester, outings, '-N404');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(gone), findsNothing);

    await settleLive(tester);
    expect(tester.takeException(), isNull, reason: 'never a StateError');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(gone), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    // "Try again" reads it once more (still missing).
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await settleLive(tester);
    expect(find.text(gone), findsOneWidget);

    // Created later (e.g. the push arrived before the write): it shows.
    db.apply({'outings/-N404': voteJson()});
    await settleLive(tester);
    expect(find.text('Name: Friday dinner'), findsOneWidget);
  });

  testWidgets('an outing the user loses access to goes away cleanly', (
    tester,
  ) async {
    final db = seeded('-N1', voteJson());
    final outings = livePhone(db);
    await pumpLive(tester, outings, '-N1', mode: ThemeMode.dark);
    await settleLive(tester);
    expect(find.text('Name: Friday dinner'), findsOneWidget);

    db.deny('outings/-N1');
    await settleLive(tester);
    expect(tester.takeException(), isNull);
    expect(find.text(gone), findsOneWidget);
  });

  testWidgets('demo: an unknown outing page says so, never throws', (
    tester,
  ) async {
    for (final route in [Routes.outing, Routes.bill, Routes.menu]) {
      await pumpRoute(tester, route, arguments: 'no-such-outing');
      expect(tester.takeException(), isNull, reason: route);
      expect(find.text(gone), findsOneWidget, reason: route);
      // Nothing to read again in the demo.
      expect(find.text('Try again'), findsNothing, reason: route);
    }
  });

  testWidgets('demo: a known outing page is built as before', (tester) async {
    await pumpRoute(tester, Routes.outing, arguments: 'friday-dinner');
    expect(find.text(gone), findsNothing);
    expect(find.text('Friday dinner'), findsWidgets);
  });
}

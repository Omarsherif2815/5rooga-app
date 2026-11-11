import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/data/outings_provider.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

void main() {
  final evening = clockProvider.overrideWithValue(
    () => DateTime(2026, 11, 11, 19, 30),
  );

  Future<void> openHome(
    WidgetTester tester, {
    ThemeMode mode = ThemeMode.light,
  }) => pumpRoute(tester, Routes.home, mode: mode, overrides: [evening]);

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('shows greeting, points, invite and upcoming (${mode.name})', (
      tester,
    ) async {
      await openHome(tester, mode: mode);

      expect(find.text('Good evening'), findsOneWidget);
      expect(find.text('Youssef'), findsOneWidget);
      expect(find.text('5ROOGA POINTS'), findsOneWidget);
      expect(find.text('240'), findsOneWidget);
      // Blocks of 100: 240 points are worth 20 EGP off, not 24.
      expect(find.text('= 20 EGP off'), findsOneWidget);
      expect(find.text('60 more for another 10 EGP'), findsOneWidget);
      expect(find.text('1 pt / 10 EGP'), findsOneWidget);
      expect(find.text('New outing'), findsOneWidget);
      expect(find.text('INVITE · MARIAM'), findsOneWidget);
      expect(find.text('Strike Alley Maadi · Sat 6:00 PM'), findsOneWidget);
      expect(find.text('Upcoming'), findsOneWidget);
      expect(find.text('Café Nile · 8:00 PM'), findsOneWidget);
      expect(find.text('Zamalek Smash Padel · 9:00 PM'), findsOneWidget);
      expect(find.text('Voting on 2 places'), findsOneWidget);
      expect(find.text('TBD'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Inbox'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('upcoming is sorted by date, TBD last, with status chips', (
    tester,
  ) async {
    await openHome(tester);

    // .last: Friday dinner is also on the Next up card at the top.
    final friday = tester.getTopLeft(find.text('Friday dinner').last).dy;
    final padel = tester.getTopLeft(find.text('Padel doubles')).dy;
    final escape = tester.getTopLeft(find.text('Escape room')).dy;
    expect(friday, lessThan(padel));
    expect(padel, lessThan(escape));

    expect(find.text('Deposits'), findsOneWidget);
    expect(find.text('Booked'), findsOneWidget);
    expect(find.text('Voting'), findsOneWidget);
  });

  testWidgets('joining an invite moves it into Upcoming', (tester) async {
    await openHome(tester);

    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();

    expect(find.text('INVITE · MARIAM'), findsNothing);
    expect(find.text('You joined Bowling night.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Bowling night'), 100);
    expect(find.text('Strike Alley Maadi · 6:00 PM'), findsOneWidget);
    // Bowling (Sat 14) comes before Padel (Sun 15).
    expect(
      tester.getTopLeft(find.text('Bowling night')).dy,
      lessThan(tester.getTopLeft(find.text('Padel doubles')).dy),
    );
  });

  testWidgets('Friday dinner opens the outing; paying with points updates '
      'the points card', (tester) async {
    await openHome(tester);

    await tester.tap(find.text('Friday dinner').first);
    await tester.pumpAndSettle();
    expect(find.text('Outing'), findsOneWidget);

    await tester.tap(find.text('Bill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay 760 EGP · earn 76 points'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay 760 EGP'));
    await tester.pumpAndSettle();

    // Back to Home: 240 − 200 + 76 = 116 points, worth 10 EGP off.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('116'), findsOneWidget);
    expect(find.text('= 10 EGP off'), findsOneWidget);
    expect(find.text('84 more for another 10 EGP'), findsOneWidget);
  });

  testWidgets('the tabs switch and keep Home', (tester) async {
    await openHome(tester);

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Plan an outing here'), findsWidgets);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Youssef'), findsOneWidget);
  });

  testWidgets('icon buttons have labels and targets are 48 dp', (tester) async {
    await openHome(tester);
    expect(find.byTooltip('Notifications, 3 waiting for you'), findsOneWidget);
    expect(find.byTooltip('Inbox, 3 waiting for you'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}

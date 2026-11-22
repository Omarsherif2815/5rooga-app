import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/widgets/status_chip.dart';

import '../helpers.dart';

void main() {
  final evening = FixedClock(DateTime(2026, 11, 11, 19, 30));

  Future<void> openHome(WidgetTester tester) =>
      pumpRoute(tester, Routes.home, clock: evening);

  /// A tall phone, so the whole of Home is built at once.
  Future<void> useTallScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 2400 * 3);
    await tester.pumpAndSettle();
  }

  testWidgets('shows greeting, next outing, points, invite and upcoming', (
    tester,
  ) async {
    await openHome(tester);
    await useTallScreen(tester);

    expect(find.text('WED 11 NOV · GOOD EVENING'), findsOneWidget);
    expect(find.text('YOUSSEF'), findsOneWidget);
    expect(find.text('240 PTS'), findsOneWidget);
    // Blocks of 100: 240 points are worth 20 EGP off, not 24.
    expect(find.text('20 EGP off ready'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('40 of 100 points to the next 10 EGP')),
      findsOneWidget,
    );
    expect(find.text('NEW OUTING'), findsOneWidget);
    // The next outing is the scoreboard at the top.
    expect(find.text('NEXT FIXTURE · CAFÉ NILE'), findsOneWidget);
    expect(find.text('THU 12 NOV · KICK-OFF 8:00 PM'), findsOneWidget);
    // The invite is a stadium ticket.
    expect(find.text('INVITE · MARIAM'), findsOneWidget);
    expect(find.text('STRIKE ALLEY MAADI'), findsOneWidget);
    expect(find.text('SAT'), findsOneWidget);
    expect(find.text('UPCOMING'), findsOneWidget);
    expect(find.text('Zamalek Smash Padel · 9:00 PM'), findsOneWidget);
    expect(find.text('Voting on 2 places'), findsOneWidget);
    expect(find.text('TBD'), findsOneWidget);
    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('OUTINGS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('upcoming is sorted by date, TBD last, with status chips', (
    tester,
  ) async {
    await openHome(tester);
    await useTallScreen(tester);

    final friday = tester.getTopLeft(find.text('FRIDAY DINNER')).dy;
    final padel = tester.getTopLeft(find.text('Padel doubles')).dy;
    final escape = tester.getTopLeft(find.text('Escape room')).dy;
    expect(friday, lessThan(padel));
    expect(padel, lessThan(escape));

    // The next outing waits for your deposit; the rest show their status.
    expect(find.text('YOUR TURN'), findsOneWidget);
    Finder chip(String label) => find.descendant(
      of: find.byType(StatusChip),
      matching: find.text(label),
    );
    expect(chip('BOOKED'), findsOneWidget);
    expect(chip('VOTING'), findsOneWidget);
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

    await tester.tap(find.text('FRIDAY DINNER').first);
    await tester.pumpAndSettle();
    expect(find.text('FRIDAY DINNER'), findsOneWidget);

    await tester.tap(find.text('BILL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay my share'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay 760 EGP'));
    await tester.pumpAndSettle();

    // Back to Home: 240 − 200 + 76 = 116 points, worth 10 EGP off.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('116 PTS'), findsOneWidget);
    expect(find.text('10 EGP off ready'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('16 of 100 points to the next 10 EGP')),
      findsOneWidget,
    );
  });

  testWidgets('the tabs switch and keep Home', (tester) async {
    await openHome(tester);

    await tester.tap(find.text('EXPLORE'));
    await tester.pumpAndSettle();
    expect(find.text('Search places or areas'), findsOneWidget);

    await tester.tap(find.text('HOME'));
    await tester.pumpAndSettle();
    expect(find.text('YOUSSEF'), findsOneWidget);
  });

  testWidgets('icon buttons have labels and targets are 48 dp', (tester) async {
    await openHome(tester);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

void main() {
  // Opens the Friday dinner outing.
  Future<void> openFriday(
    WidgetTester tester, {
    ThemeMode mode = ThemeMode.light,
  }) =>
      pumpRoute(tester, Routes.outing, arguments: 'friday-dinner', mode: mode);

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('shows the Friday dinner outing (${mode.name})', (
      tester,
    ) async {
      await openFriday(tester, mode: mode);

      expect(find.text('Outing'), findsOneWidget);
      expect(find.text('Friday dinner'), findsOneWidget);
      expect(find.text('Café Nile · Zamalek'), findsOneWidget);
      expect(find.text('Thursday, 8:00 PM · table for 4'), findsOneWidget);
      expect(find.text('THU'), findsOneWidget);
      expect(find.text('NOV'), findsOneWidget);
      expect(
        find.text('Organised by Sara', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Live'), findsOneWidget);
      // Your share so far, with a way into the bill.
      expect(find.text('YOUR SHARE'), findsOneWidget);
      expect(find.text('780 EGP'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('2 of 4 paid'), 100);
      expect(
        find.text('400 / 800 EGP collected · 200 EGP each', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('View bill'), findsOneWidget);
      expect(find.text('Pay my deposit'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('only the steps that apply are shown, with their state', (
    tester,
  ) async {
    await openFriday(tester);

    // One place, so no vote. Café Nile needs ordering and a deposit.
    expect(find.bySemanticsLabel('Step 1 of 4, Order, done'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Step 2 of 4, Deposits, current step'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Step 4 of 4, Bill, not started'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('Vote')), findsNothing);
  });

  testWidgets('paying my deposit asks first, then updates outing and bill', (
    tester,
  ) async {
    await openFriday(tester);

    await tester.tap(find.text('Pay my deposit'));
    await tester.pumpAndSettle();
    expect(find.text('Pay your deposit?'), findsOneWidget);
    await tester.tap(find.text('Pay 200 EGP'));
    await tester.pumpAndSettle();

    expect(find.text('Deposit paid: 200 EGP.'), findsOneWidget);
    expect(
      find.text('Your deposit is paid. Waiting for 1 more person.'),
      findsOneWidget,
    );
    // My share drops by my deposit.
    expect(find.text('580 EGP'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('3 of 4 paid'), 100);

    await tester.tap(find.text('View bill'));
    await tester.pumpAndSettle();
    expect(find.text('The bill'), findsOneWidget);
    expect(find.text('−600 EGP'), findsOneWidget);
    expect(find.text('2,133 EGP'), findsOneWidget);
  });

  testWidgets('the Bill step opens the bill', (tester) async {
    await openFriday(tester);
    await tester.tap(find.text('Bill'));
    await tester.pumpAndSettle();
    expect(find.text('The bill'), findsOneWidget);
  });

  testWidgets('voting on someone else\'s outing', (tester) async {
    await pumpRoute(tester, Routes.outing, arguments: 'escape-room');

    expect(find.text('Voting between 2 places'), findsOneWidget);
    expect(find.text('Date to be decided · 4 people'), findsOneWidget);
    expect(find.text('Where should we go?'), findsOneWidget);
    expect(find.text('3 of 4 voted'), findsOneWidget);
    expect(find.text('Tap a place above to vote.'), findsOneWidget);

    await tester.tap(find.text('Puzzle Box'));
    await tester.pumpAndSettle();

    expect(find.text('4 of 4 voted'), findsOneWidget);
    expect(find.text('2 votes'), findsNWidgets(2));
    expect(
      find.text('Thanks for voting! Ali will pick the place.'),
      findsOneWidget,
    );
    // Only the organizer can close the vote.
    expect(find.textContaining('Go with'), findsNothing);
  });

  testWidgets('bottom buttons fit on one line', (tester) async {
    await openFriday(tester);
    final lineHeight = tester.getSize(find.text('Pay my deposit')).height;
    expect(tester.getSize(find.text('View bill')).height, lineHeight);
  });

  testWidgets('touch targets are at least 48 dp', (tester) async {
    await openFriday(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}

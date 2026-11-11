import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

void main() {
  Finder payDeposit() => find.widgetWithText(FilledButton, 'Pay my deposit');

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('shows the Friday dinner outing (${mode.name})', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.outing, mode: mode);

      expect(find.text('Outing'), findsOneWidget);
      expect(find.text('Friday dinner'), findsOneWidget);
      expect(find.text('Café Nile · Zamalek'), findsOneWidget);
      expect(find.text('Thursday, 8:00 PM · table for 4'), findsOneWidget);
      expect(find.text('THU'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('NOV'), findsOneWidget);
      expect(
        find.text('Organised by Sara', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('2 of 4 paid'), findsOneWidget);
      expect(
        find.text('400 / 800 EGP collected · 200 EGP each', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Due · 200 EGP'), findsNWidgets(2));
      expect(find.text('Paid'), findsNWidgets(2));
      expect(find.text('You'), findsOneWidget);
      expect(payDeposit(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('steps say their state to screen readers', (tester) async {
    await pumpRoute(tester, Routes.outing);

    expect(find.bySemanticsLabel('Step 1 of 4, Planned, done'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Step 2 of 4, Deposits, current step'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Step 4 of 4, Bill, not started'),
      findsOneWidget,
    );
  });

  testWidgets('paying my deposit updates the outing and the bill', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.outing);

    await tester.tap(payDeposit());
    await tester.pumpAndSettle();

    expect(find.text('3 of 4 paid'), findsOneWidget);
    expect(
      find.text('600 / 800 EGP collected · 200 EGP each', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Due · 200 EGP'), findsOneWidget); // only Omar now
    expect(find.text('Deposit paid: 200 EGP.'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Deposit paid'),
    );
    expect(button.onPressed, isNull);

    // The Bill step opens the bill, which now counts my deposit.
    await tester.tap(find.text('Bill'));
    await tester.pumpAndSettle();

    expect(find.text('The bill'), findsOneWidget);
    expect(find.text('−600 EGP'), findsOneWidget);
    expect(find.text('2,133 EGP'), findsOneWidget);
    expect(find.text('580 EGP'), findsOneWidget);
  });

  testWidgets('the menu and share buttons say they are coming soon', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.outing);

    await tester.tap(find.text('Open the menu'));
    await tester.pumpAndSettle();
    expect(find.text('The menu is coming soon.'), findsOneWidget);

    await tester.tap(find.byTooltip('Share outing'));
    await tester.pumpAndSettle();
    expect(find.text('Sharing is coming soon.'), findsOneWidget);
  });

  testWidgets('"Open the menu" fits on one line', (tester) async {
    await pumpRoute(tester, Routes.outing);
    final lineHeight = tester.getSize(find.text('Pay my deposit')).height;
    expect(tester.getSize(find.text('Open the menu')).height, lineHeight);
  });

  testWidgets('touch targets are at least 48 dp', (tester) async {
    await pumpRoute(tester, Routes.outing);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}

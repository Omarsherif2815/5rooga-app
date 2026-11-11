import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/features/bill/bill_screen.dart';

import '../helpers.dart';

void main() {
  Finder payButton() => find.byType(FilledButton);
  String payLabel(WidgetTester tester) =>
      ((tester.widget<FilledButton>(payButton()).child!) as Text).data!;
  Switch pointsSwitch(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch));

  // The payment options are folded into one line until you tap Change.
  Future<void> openOptions(WidgetTester tester) async {
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('shows the reference bill (${mode.name})', (tester) async {
      await pumpThemed(
        tester,
        const BillScreen(outingId: 'friday-dinner'),
        mode: mode,
      );

      expect(find.text('The bill'), findsOneWidget);
      expect(find.text('Friday dinner · Café Nile'), findsOneWidget);
      expect(find.text('2,333 EGP'), findsOneWidget);
      expect(find.text('2,140 EGP'), findsOneWidget);
      expect(find.text('257 EGP'), findsOneWidget);
      expect(find.text('336 EGP'), findsOneWidget);
      expect(find.text('−400 EGP'), findsOneWidget);
      expect(find.text('4 people · Thu 12 Nov · table 7'), findsOneWidget);
      expect(find.text("Omar's birthday, he pays 0"), findsOneWidget);
      expect(find.text('780 EGP'), findsOneWidget);
      expect(find.text('645 EGP'), findsOneWidget);
      expect(find.text('0 EGP'), findsOneWidget);
      expect(find.text('Not paid'), findsOneWidget);
      expect(find.text('Paying online · using 200 points'), findsOneWidget);
      await openOptions(tester);
      expect(find.text('Use 200 points (−20 EGP)'), findsOneWidget);
      expect(find.text('Balance 240 points'), findsOneWidget);
      expect(payLabel(tester), 'Pay 760 EGP · earn 76 points');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Ali is further down the list', (tester) async {
    await pumpThemed(tester, const BillScreen(outingId: 'friday-dinner'));
    await tester.scrollUntilVisible(find.text('908 EGP'), 100);
    expect(find.text('Paid online'), findsOneWidget);
  });

  testWidgets('turning points off pays the full share', (tester) async {
    await pumpThemed(tester, const BillScreen(outingId: 'friday-dinner'));
    await openOptions(tester);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(pointsSwitch(tester).value, isFalse);
    expect(payLabel(tester), 'Pay 780 EGP · earn 78 points');

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(payLabel(tester), 'Pay 760 EGP · earn 76 points');
  });

  testWidgets('Cash turns points off and disables the switch', (tester) async {
    await pumpThemed(tester, const BillScreen(outingId: 'friday-dinner'));
    await openOptions(tester);

    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();

    expect(pointsSwitch(tester).value, isFalse);
    expect(pointsSwitch(tester).onChanged, isNull);
    expect(find.text('Points work with online payments only'), findsOneWidget);
    expect(payLabel(tester), 'Pay 780 EGP in cash');

    // Back to online: points stay off until switched on again.
    await tester.tap(find.text('Online'));
    await tester.pumpAndSettle();
    expect(pointsSwitch(tester).value, isFalse);
    expect(payLabel(tester), 'Pay 780 EGP · earn 78 points');
  });

  testWidgets('paying online marks You as paid', (tester) async {
    await pumpThemed(tester, const BillScreen(outingId: 'friday-dinner'));

    await tester.tap(payButton());
    await tester.pumpAndSettle();

    // A confirmation sheet shows the breakdown first.
    expect(find.text('Pay your share?'), findsOneWidget);
    expect(find.text('200 points'), findsOneWidget);
    expect(find.text('+76'), findsOneWidget);
    await tester.tap(find.text('Pay 760 EGP'));
    await tester.pumpAndSettle();

    expect(payLabel(tester), 'Paid 760 EGP online');
    expect(tester.widget<FilledButton>(payButton()).onPressed, isNull);
    expect(find.text('Paid 760 EGP. You earned 76 points.'), findsOneWidget);
    expect(find.text('Not paid'), findsNothing);
    // 240 − 200 used + 76 earned.
    // 240 − 200 + 76 = 116 points; the options are folded away once paid.
    expect(find.text('Change'), findsNothing);
  });

  testWidgets('paying in cash leaves it pending', (tester) async {
    await pumpThemed(tester, const BillScreen(outingId: 'friday-dinner'));
    await openOptions(tester);

    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    await tester.tap(payButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, cash'));
    await tester.pumpAndSettle();

    expect(payLabel(tester), 'Cash pending · venue to confirm');
    expect(find.text('Cash · venue to confirm'), findsNWidgets(2));
  });

  testWidgets('cancelling the confirmation pays nothing', (tester) async {
    await pumpThemed(tester, const BillScreen(outingId: 'friday-dinner'));

    await tester.tap(payButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Not paid'), findsOneWidget);
    expect(payLabel(tester), 'Pay 760 EGP · earn 76 points');
  });

  testWidgets('the receipt button lists the items', (tester) async {
    await pumpThemed(tester, const BillScreen(outingId: 'friday-dinner'));

    await tester.tap(find.byTooltip('Itemised bill'));
    await tester.pumpAndSettle();

    expect(find.text('Mezze platter'), findsOneWidget);
    expect(find.text('Shared by everyone'), findsOneWidget);
  });

  testWidgets('touch targets are at least 48 dp', (tester) async {
    await pumpThemed(tester, const BillScreen(outingId: 'friday-dinner'));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}

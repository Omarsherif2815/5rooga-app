import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

void main() {
  Finder payButton() => find.byType(FilledButton);
  String payLabel(WidgetTester tester) =>
      ((tester.widget<FilledButton>(payButton()).child!) as Text).data!;
  Switch pointsSwitch(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch));

  // Change #29: the Pay button first asks how to pay.
  Future<void> choose(WidgetTester tester, String method) async {
    await tester.tap(payButton());
    await tester.pumpAndSettle();
    expect(find.text('How do you want to pay?'), findsOneWidget);
    await tester.tap(find.text(method));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the reference bill', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

    expect(find.text('THE BILL'), findsOneWidget);
    expect(find.text('Friday dinner · Café Nile'), findsOneWidget);
    // The big "left to pay" is on flip digits.
    expect(find.bySemanticsLabel('Left to pay 2,333 EGP'), findsOneWidget);
    expect(find.text('2,140 EGP'), findsOneWidget);
    expect(find.text('257 EGP'), findsOneWidget);
    expect(find.text('336 EGP'), findsOneWidget);
    expect(find.text('−400 EGP'), findsOneWidget);
    expect(find.text('4 people · Thu 12 Nov · table 7'), findsOneWidget);
    expect(find.text("Omar's birthday, he pays 0"), findsOneWidget);
    // My row and "Your share" in the payment panel.
    expect(find.text('780 EGP'), findsNWidgets(2));
    expect(find.text('645 EGP'), findsOneWidget);
    expect(find.text('0 EGP'), findsOneWidget);
    expect(find.text('NOT PAID'), findsOneWidget);
    expect(find.text('BIRTHDAY'), findsOneWidget);
    expect(find.text('Use points'), findsOneWidget);
    expect(find.text('−20 EGP'), findsOneWidget);
    expect(
      find.text(
        'You have 240 points. Turn this on to use 200 of them and take '
        '20 EGP off (every 100 points = 10 EGP). Card payments only.',
      ),
      findsOneWidget,
    );
    expect(payLabel(tester), 'Pay my share');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ali is further down the list', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');
    await tester.scrollUntilVisible(find.text('908 EGP'), 100);
    expect(find.text('PAID BY CARD'), findsOneWidget);
  });

  testWidgets('the method sheet offers Card and Cash, not InstaPay', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

    await tester.tap(payButton());
    await tester.pumpAndSettle();

    expect(find.text('How do you want to pay?'), findsOneWidget);
    expect(find.text('Card'), findsOneWidget);
    expect(
      find.text('760 EGP with 200 points · earn 76 points'),
      findsOneWidget,
    );
    expect(find.text('InstaPay'), findsNothing);
    expect(find.text('Cash at the venue'), findsOneWidget);
  });

  testWidgets('turning points off pays the full share', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(pointsSwitch(tester).value, isFalse);

    await choose(tester, 'Card');
    expect(find.text('Pay 780 EGP'), findsWidgets);
    expect(find.text('+78'), findsOneWidget);
  });

  testWidgets('paying by card (demo) marks You as paid', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

    await choose(tester, 'Card');

    // A confirmation sheet shows the breakdown first.
    expect(find.text('Pay your share by card?'), findsOneWidget);
    expect(find.text('200 points'), findsOneWidget);
    expect(find.text('+76'), findsOneWidget);
    await tester.tap(find.text('Pay 760 EGP'));
    await tester.pumpAndSettle();

    expect(payLabel(tester), 'Paid 760 EGP by card');
    expect(tester.widget<FilledButton>(payButton()).onPressed, isNull);
    expect(find.text('Paid 760 EGP. You earned 76 points.'), findsOneWidget);
    expect(find.text('NOT PAID'), findsNothing);
    // The points switch goes once paid.
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('paying in cash leaves it pending', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

    await choose(tester, 'Cash at the venue');
    expect(find.text('Pay in cash?'), findsOneWidget);
    await tester.tap(find.text('Yes, cash'));
    await tester.pumpAndSettle();

    expect(payLabel(tester), 'Cash pending · venue to confirm');
    // Sara's row and mine.
    expect(find.text('CASH PENDING'), findsNWidgets(2));
  });

  testWidgets('cancelling the confirmation pays nothing', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

    await choose(tester, 'Card');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('NOT PAID'), findsOneWidget);
    expect(payLabel(tester), 'Pay my share');
  });

  testWidgets('the receipt button lists the items', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

    await tester.tap(find.byTooltip('Itemised bill'));
    await tester.pumpAndSettle();

    expect(find.text('Mezze platter'), findsOneWidget);
    expect(find.text('Shared by everyone'), findsOneWidget);
  });

  testWidgets('touch targets are at least 48 dp', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}

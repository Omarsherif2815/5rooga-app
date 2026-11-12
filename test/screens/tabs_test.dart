import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

void main() {
  group('Inbox', () {
    testWidgets('lists what is waiting for you, and the badge counts it', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.inbox);

      expect(find.text('NEEDS YOU'), findsOneWidget);
      expect(find.text('Pay your deposit for Friday dinner'), findsOneWidget);
      expect(find.text('Vote on a place for Escape room'), findsOneWidget);
      expect(find.text('Mariam invited you to Bowling night'), findsOneWidget);
      expect(find.byTooltip('Inbox, 3 waiting for you'), findsOneWidget);
    });

    testWidgets('doing a task removes it', (tester) async {
      await pumpRoute(tester, Routes.inbox);

      await tester.tap(find.text('Vote on a place for Escape room'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Puzzle Box'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Vote on a place for Escape room'), findsNothing);
      expect(find.byTooltip('Inbox, 2 waiting for you'), findsOneWidget);
    });
  });

  group('Explore', () {
    testWidgets('shows the places with their rules', (tester) async {
      await pumpRoute(tester, Routes.explore);

      expect(find.text('Café Nile'), findsOneWidget);
      expect(find.text('Order ahead in the app'), findsOneWidget);
      expect(find.text('Deposit 200 EGP per person'), findsOneWidget);
      expect(find.text('Menu from 62 EGP'), findsOneWidget);
    });

    testWidgets('"Plan an outing here" starts with that place picked', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.explore);

      await tester.scrollUntilVisible(
        find.text('The Locked Room'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final card = find.ancestor(
        of: find.text('The Locked Room'),
        matching: find.byType(Card),
      );
      final button = find.descendant(
        of: card,
        matching: find.byType(FilledButton),
      );
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.text('New outing'), findsOneWidget);
      final tile = tester.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, 'The Locked Room'),
      );
      expect(tile.value, isTrue);
    });
  });

  group('Profile', () {
    testWidgets('shows points and switches the appearance', (tester) async {
      await pumpRoute(tester, Routes.profile);

      expect(find.text('Youssef'), findsOneWidget);
      expect(find.text('240'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);

      final segmented = tester.widget<SegmentedButton<ThemeMode>>(
        find.byType(SegmentedButton<ThemeMode>),
      );
      expect(segmented.selected, {ThemeMode.system});

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SegmentedButton<ThemeMode>>(
              find.byType(SegmentedButton<ThemeMode>),
            )
            .selected,
        {ThemeMode.dark},
      );
    });
  });

  group('Bill breakdown', () {
    testWidgets('tapping a name explains their share', (tester) async {
      await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

      await tester.tap(find.text('You'));
      await tester.pumpAndSettle();

      expect(find.text('How your share is worked out'), findsOneWidget);
      expect(find.text('Mixed grill'), findsOneWidget);
      expect(find.text('Shared items (1 of 4 parts)'), findsOneWidget);
      expect(find.text('121.93 EGP'), findsOneWidget);
      expect(
        find.text("Covering Omar's birthday (1 of 3 parts)"),
        findsOneWidget,
      );
      expect(find.text('+0.11 EGP'), findsOneWidget);
      expect(find.text('Left to pay'), findsOneWidget);
    });

    testWidgets('a deposit shows as already paid', (tester) async {
      await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

      await tester.ensureVisible(find.text('Sara'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sara'));
      await tester.pumpAndSettle();

      expect(find.text("How Sara's share is worked out"), findsOneWidget);
      expect(find.text('Deposit already paid'), findsOneWidget);
      expect(find.text('−200 EGP'), findsOneWidget);
      expect(find.text('645 EGP'), findsWidgets);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

/// The menu's main, vertical list (it also holds horizontal ones).
final verticalList = find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

void main() {
  group('photo menu', () {
    testWidgets('sections, popular picks and sold out', (tester) async {
      await pumpRoute(tester, Routes.menu, arguments: 'friday-dinner');

      expect(find.text('Popular at your table'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Starters'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Drinks'), findsOneWidget);
      // Already in my order: the mixed grill and the lemon mint.
      expect(find.text('2 items · 380 EGP'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Sold out today'),
        200,
        scrollable: verticalList,
      );
      expect(find.text('Sold out today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a section chip jumps to that section', (tester) async {
      await pumpRoute(tester, Routes.menu, arguments: 'friday-dinner');

      await tester.tap(find.widgetWithText(ChoiceChip, 'Desserts'));
      await tester.pumpAndSettle();
      expect(find.text('Molten cake'), findsWidgets);
    });

    testWidgets('dish details show the description and labels', (tester) async {
      await pumpRoute(tester, Routes.menu, arguments: 'friday-dinner');

      await tapText(tester, 'Mezze platter');
      expect(
        find.text('Hummus, baba ghanoush, falafel and warm bread.'),
        findsWidgets,
      );
      expect(find.widgetWithText(Chip, 'Good to share'), findsOneWidget);
      expect(find.text('Add for me'), findsOneWidget);
      expect(find.text('Share with the table'), findsOneWidget);
      expect(
        find.text('Shared dishes are split equally between all 4 people.'),
        findsOneWidget,
      );
    });

    testWidgets('the venue\'s changes show on members\' menus', (tester) async {
      final venues = VenuesProvider()
        ..setAvailable(managedVenueId, 'fries', false);
      await pumpRoute(
        tester,
        Routes.menu,
        arguments: 'friday-dinner',
        venues: venues,
      );

      // The Fries row (the last 'Fries': it's also a popular pick).
      final friesRow = find.ancestor(
        of: find.text('Fries').last,
        matching: find.byType(InkWell),
      );
      await tester.ensureVisible(friesRow.first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: friesRow.first,
          matching: find.text('Sold out today'),
        ),
        findsOneWidget,
      );
    });
  });

  group('home', () {
    testWidgets('Needs you lists what is waiting, without the invites', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.home);

      expect(find.text('NEEDS YOU'), findsOneWidget);
      expect(find.text('Pay your deposit for Friday dinner'), findsOneWidget);
      expect(find.text('Vote on a place for Escape room'), findsOneWidget);
      expect(find.text('Mariam invited you to Bowling night'), findsNothing);

      await tapText(tester, 'Pay your deposit for Friday dinner');
      expect(find.text('Outing'), findsOneWidget);
    });

    testWidgets('joining an invite can be undone', (tester) async {
      await pumpRoute(tester, Routes.home);

      await tapText(tester, 'Join');
      expect(find.text('INVITE · MARIAM'), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('INVITE · MARIAM'), findsOneWidget);
    });
  });

  testWidgets('a vote can be undone', (tester) async {
    await pumpRoute(tester, Routes.outing, arguments: 'escape-room');

    await tapText(tester, 'Puzzle Box');
    expect(find.text('4 of 4 voted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 4 voted'), findsOneWidget);
  });

  testWidgets('the payment panel folds the options into one line', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

    expect(find.text('Paying by card · using 200 points'), findsOneWidget);
    expect(find.byType(SegmentedButton<Object>), findsNothing);

    await tapText(tester, 'Change');
    await tapText(tester, 'Cash');
    await tapText(tester, 'Done');
    expect(find.text('Paying cash at the venue'), findsOneWidget);
    expect(find.text('Pay 780 EGP in cash'), findsOneWidget);
  });
}

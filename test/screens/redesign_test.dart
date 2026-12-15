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
      expect(find.widgetWithText(ChoiceChip, 'STARTERS'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'DRINKS'), findsOneWidget);
      // Already in my order: the mixed grill and the lemon mint.
      expect(find.bySemanticsLabel('2 items · 380 EGP'), findsOneWidget);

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

      await tester.tap(find.widgetWithText(ChoiceChip, 'DESSERTS'));
      await tester.pumpAndSettle();
      expect(find.text('MOLTEN CAKE'), findsWidgets);
    });

    testWidgets('dish details show the description and labels', (tester) async {
      await pumpRoute(tester, Routes.menu, arguments: 'friday-dinner');

      await tapText(tester, 'MEZZE PLATTER');
      expect(
        find.text('Hummus, baba ghanoush, falafel and warm bread.'),
        findsWidgets,
      );
      expect(find.widgetWithText(Chip, 'Good to share'), findsOneWidget);
      expect(find.text('Add for me'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      await tapText(tester, 'Share');
      expect(find.text('Add to the table'), findsOneWidget);
      expect(find.text('Split 4 ways'), findsOneWidget);
      expect(
        find.textContaining('Split equally between all 4 people once'),
        findsOneWidget,
      );
      // Share with Sara only: split between the two of you.
      await tapText(tester, 'Sara');
      expect(find.text('Split 2 ways'), findsOneWidget);
      expect(find.text('Add to share'), findsOneWidget);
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
        of: find.text('FRIES').last,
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
      expect(find.text('FRIDAY DINNER'), findsOneWidget);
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

    await tapText(tester, 'PUZZLE BOX');
    expect(find.text('4 OF 4 VOTED'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('3 OF 4 VOTED'), findsOneWidget);
  });

  testWidgets('the payment panel asks how to pay after Pay (#29)', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');

    expect(find.byType(SegmentedButton<Object>), findsNothing);
    await tapText(tester, 'Pay my share');
    await tapText(tester, 'Cash at the venue');
    expect(find.text('Pay in cash?'), findsOneWidget);
  });
}

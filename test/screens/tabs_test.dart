import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/fake_data.dart';

import '../helpers.dart';

void main() {
  group('Needs you (Home)', () {
    testWidgets('doing a task removes it', (tester) async {
      await pumpRoute(tester, Routes.home);

      await tester.tap(find.text('Vote on a place for Escape room'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Puzzle Box'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Vote on a place for Escape room'), findsNothing);
    });
  });

  group('Outings', () {
    testWidgets('Upcoming lists your outings, and search filters them', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.outings);

      expect(find.text('Friday dinner'), findsOneWidget);
      expect(find.text('Padel doubles'), findsOneWidget);
      expect(find.text('Escape room'), findsOneWidget);
      // An invite not joined yet isn't one of your outings.
      expect(find.text('Bowling night'), findsNothing);

      await tester.enterText(find.byType(SearchBar), 'padel');
      await tester.pumpAndSettle();
      expect(find.text('Padel doubles'), findsOneWidget);
      expect(find.text('Friday dinner'), findsNothing);

      await tester.enterText(find.byType(SearchBar), 'xyz');
      await tester.pumpAndSettle();
      expect(find.text('No outings match your search.'), findsOneWidget);
    });

    testWidgets(
      'Past shows settled and cancelled outings, with what you paid',
      (tester) async {
        final outings = OutingsProvider([
          FakeData.fridayDinner.copyWith(status: OutingStatus.settled),
          FakeData.padelDoubles.copyWith(status: OutingStatus.cancelled),
          FakeData.escapeRoom,
        ]);
        await pumpRoute(tester, Routes.outings, outings: outings);
        expect(find.text('Escape room'), findsOneWidget);
        expect(find.text('Friday dinner'), findsNothing);

        await tester.tap(find.text('Past'));
        await tester.pumpAndSettle();

        expect(find.text('Escape room'), findsNothing);
        expect(find.text('Friday dinner'), findsOneWidget);
        expect(find.text('Padel doubles'), findsOneWidget);
        expect(find.text('Cancelled'), findsOneWidget);
        expect(find.text('Your share '), findsOneWidget);
        expect(find.text('780 EGP'), findsOneWidget);
      },
    );
  });

  group('Explore', () {
    testWidgets('shows the places with their rules', (tester) async {
      await pumpRoute(tester, Routes.explore);

      expect(find.text('Café Nile'), findsOneWidget);
      // Café Nile and Sakia Rooftop both take a pre-order.
      expect(find.text('Order ahead in the app'), findsWidgets);
      expect(find.text('200 EGP deposit'), findsOneWidget);
      // Sakia Rooftop takes full payment before the booking (#28).
      expect(find.text('Pay in full before'), findsOneWidget);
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
    testWidgets('shows points', (tester) async {
      await pumpRoute(tester, Routes.profile);

      expect(find.text('Youssef'), findsOneWidget);
      expect(find.text('240'), findsOneWidget);
      // The app is dark only: no appearance switch.
      expect(find.text('Appearance'), findsNothing);
      expect(
        Theme.of(tester.element(find.text('240'))).brightness,
        Brightness.dark,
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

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
      await tester.tap(find.text('PUZZLE BOX'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Vote on a place for Escape room'), findsNothing);
    });
  });

  group('Outings', () {
    testWidgets('Active lists your outings, and search filters them', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.outings);

      // Active outings are fixture cards with the name in caps.
      expect(find.text('FRIDAY DINNER'), findsOneWidget);
      expect(find.text('PADEL DOUBLES'), findsOneWidget);
      expect(find.text('ESCAPE ROOM'), findsOneWidget);
      // An invite not joined yet isn't one of your outings.
      expect(find.text('BOWLING NIGHT'), findsNothing);

      await tester.enterText(find.byType(SearchBar), 'padel');
      await tester.pumpAndSettle();
      expect(find.text('PADEL DOUBLES'), findsOneWidget);
      expect(find.text('FRIDAY DINNER'), findsNothing);

      await tester.enterText(find.byType(SearchBar), 'xyz');
      await tester.pumpAndSettle();
      expect(find.text('No outings match your search.'), findsOneWidget);
    });

    testWidgets(
      'Past results show settled and cancelled outings, with what you paid',
      (tester) async {
        final outings = OutingsProvider([
          FakeData.fridayDinner.copyWith(status: OutingStatus.settled),
          FakeData.padelDoubles.copyWith(status: OutingStatus.cancelled),
          FakeData.escapeRoom,
        ]);
        await pumpRoute(tester, Routes.outings, outings: outings);
        expect(find.text('ACTIVE · 1'), findsOneWidget);
        expect(find.text('ESCAPE ROOM'), findsOneWidget);
        expect(find.text('FRIDAY DINNER'), findsNothing);

        await tester.scrollUntilVisible(
          find.text('PAST RESULTS'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Friday dinner'), findsOneWidget);
        expect(find.text('Padel doubles'), findsOneWidget);
        expect(find.text('CANCELLED'), findsOneWidget);
        expect(find.text('Your share '), findsOneWidget);
        expect(find.text('780 EGP'), findsOneWidget);
      },
    );

    testWidgets('the amber button opens New outing', (tester) async {
      await pumpRoute(tester, Routes.outings);
      await tester.tap(find.text('NEW OUTING'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);
    });
  });

  group('Explore', () {
    testWidgets('shows the places with their rules', (tester) async {
      await pumpRoute(tester, Routes.explore);

      expect(find.text('CAFÉ NILE'), findsOneWidget);
      // Café Nile and Sakia Rooftop both take a pre-order.
      expect(find.textContaining('Order ahead'), findsWidgets);
      expect(find.textContaining('200 EGP deposit'), findsWidgets);
      // Sakia Rooftop takes full payment before the booking (#28).
      expect(find.textContaining('Pay in full before'), findsWidgets);
      // The average dish.
      expect(find.textContaining('≈ '), findsWidgets);
    });

    testWidgets('"Plan an outing here" starts with that place picked', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.explore);

      await tester.scrollUntilVisible(
        find.text('THE LOCKED ROOM'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('THE LOCKED ROOM'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Plan an outing here'),
      );
      await tester.pumpAndSettle();

      expect(find.text('NEW OUTING'), findsOneWidget);
      final tile = tester.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, 'The Locked Room'),
      );
      expect(tile.value, isTrue);
    });
  });

  group('Profile', () {
    testWidgets('shows points', (tester) async {
      await pumpRoute(tester, Routes.profile);

      expect(find.text('YOUSSEF'), findsOneWidget);
      expect(find.text('240'), findsOneWidget);
      // Profile › Theme: Light / Dark / System, light by default.
      expect(find.text('Theme'), findsOneWidget);
      final choice = tester.widget<SegmentedButton<ThemeMode>>(
        find.byType(SegmentedButton<ThemeMode>),
      );
      expect(choice.selected, {ThemeMode.light});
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
      expect(find.bySemanticsLabel('Your share 780 EGP'), findsOneWidget);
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
      expect(find.bySemanticsLabel("Sara's share 645 EGP"), findsOneWidget);
    });
  });
}

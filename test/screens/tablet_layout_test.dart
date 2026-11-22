import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

/// Resizes the test screen to [width] × [height] dp and redraws.
Future<void> resize(WidgetTester tester, double width, double height) async {
  tester.view.physicalSize = Size(width * 3, height * 3);
  tester.view.devicePixelRatio = 3;
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a phone has the bottom bar, no rail', (tester) async {
    await pumpRoute(tester, Routes.home);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('a 900 × 700 tablet gets the NavigationRail', (tester) async {
    await pumpRoute(tester, Routes.home);
    await resize(tester, 900, 700);

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('OUTINGS'), findsOneWidget);

    // The rail switches tabs.
    await tester.tap(find.text('EXPLORE'));
    await tester.pumpAndSettle();
    expect(find.text('CAFÉ NILE'), findsOneWidget);
  });

  testWidgets('the venue manager gets the rail on a tablet too (dark)', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.manage);
    await resize(tester, 900, 700);

    expect(find.byType(NavigationRail), findsOneWidget);
    await tester.tap(find.text('MENU'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('rotating keeps the open tab and what is typed in it', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.explore);
    await tester.enterText(find.byType(TextField), 'Nile');
    await tester.pumpAndSettle();

    await resize(tester, 844, 390);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Nile'), findsOneWidget, reason: 'the tab kept its state');
    await resize(tester, 390, 844);

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 1);
    expect(find.text('Nile'), findsOneWidget);
  });

  // A phone on its side (844 × 390): every tab draws without overflow.
  for (final route in [
    Routes.home,
    Routes.explore,
    Routes.outings,
    Routes.profile,
    Routes.manage,
    Routes.manageMenu,
    Routes.manageSettings,
  ]) {
    testWidgets('$route in landscape: no overflow, 48 dp targets', (
      tester,
    ) async {
      await pumpRoute(tester, route);
      await resize(tester, 844, 390);

      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationRail), findsOneWidget);
      // Explore and Outings are left out of the target check for their
      // SearchBar, as in list_states_test.dart (the whole 56 dp bar is the
      // real target).
      if (route != Routes.explore && route != Routes.outings) {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      }
    });
  }
}

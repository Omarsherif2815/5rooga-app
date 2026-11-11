import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/core/money.dart';
import 'package:rooga/core/split/split.dart';
import 'package:rooga/data/fake_data.dart';
import 'package:rooga/data/outings_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/theme/app_theme.dart';

import '../helpers.dart';

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

/// An outing organised by the current user, at Café Nile, with everyone's
/// order in: You, Sara and Omar.
(ProviderContainer, String) organisedDinner() {
  final container = ProviderContainer();
  final actions = container.read(outingsProvider.notifier);
  final id = actions.create(
    name: 'Team dinner',
    date: DateTime(2026, 12, 3, 20),
    places: [FakeData.cafeNile],
    friends: [FakeData.sara, FakeData.omar],
  );
  actions.confirmMyOrder(id, own: {'grill': 1}, shared: {});
  return (container, id);
}

Future<void> pumpWith(
  WidgetTester tester,
  ProviderContainer container,
  String location,
) async {
  usePhoneScreen(tester);
  final router = createRouter(initialLocation: location);
  addTearDown(router.dispose);
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('welcome', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('offers both ways in (${mode.name})', (tester) async {
        await pumpRoute(tester, Routes.welcome, mode: mode);

        expect(find.text('5rooga'), findsOneWidget);
        expect(find.text("I'm going out with friends"), findsOneWidget);
        expect(find.text('I manage a venue'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('exceptions', () {
    test('the organizer can mark someone as paying 0', () {
      final (container, id) = organisedDinner();
      addTearDown(container.dispose);
      final actions = container.read(outingsProvider.notifier);

      actions.setExceptions(id, {'omar': 'Birthday'});
      final split = splitBill(container.read(outingProvider(id)).bill);
      expect(split.shareOf('omar').beforeDeposit, Money.zero);
      // Omar had already paid his 200 EGP deposit, so it is owed back.
      expect(split.shareOf('omar').toPay, const Money.egp(-200));
      expect(container.read(outingProvider(id)).exceptionReasons, {
        'omar': 'Birthday',
      });
    });

    test('at least one person has to pay', () {
      final (container, id) = organisedDinner();
      addTearDown(container.dispose);
      container.read(outingsProvider.notifier).setExceptions(id, {
        'youssef': 'Treat',
        'sara': 'Treat',
        'omar': 'Treat',
      });
      expect(container.read(outingProvider(id)).exceptionReasons, isEmpty);
    });

    test('only the organizer can change them', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(outingsProvider.notifier)
          .setExceptions('friday-dinner', const {});
      expect(container.read(outingProvider('friday-dinner')).exceptionReasons, {
        'omar': 'Birthday',
      });
    });

    testWidgets('organizer: Review, switch on, save, and the bill changes', (
      tester,
    ) async {
      final (container, id) = organisedDinner();
      await pumpWith(tester, container, Routes.bill(id));

      expect(
        find.text('Nobody pays 0. Everyone pays their part.'),
        findsOneWidget,
      );
      await tapText(tester, 'Review');
      expect(find.text('Who pays 0?'), findsOneWidget);

      final omarSwitch = find.widgetWithText(SwitchListTile, 'Omar');
      await tester.tap(omarSwitch);
      await tester.pumpAndSettle();
      await tapText(tester, 'Treat');
      await tapText(tester, 'Save and split again');

      expect(find.text('Omar pays 0 · Treat'), findsOneWidget);
      expect(find.text('Treat · covered by the group'), findsOneWidget);
    });

    testWidgets('others see who pays 0, read-only', (tester) async {
      await pumpRoute(tester, Routes.bill('friday-dinner'));

      await tapText(tester, 'See who');
      expect(
        find.textContaining('Only Sara, the organizer, can change this.'),
        findsOneWidget,
      );
      expect(find.text('Save and split again'), findsNothing);
      expect(find.text('Pays 0 · Birthday'), findsOneWidget);
      expect(find.text('Already paid · Pays their part'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Switch),
        ),
        findsNothing,
      );
    });
  });

  group('organizer edits', () {
    testWidgets('invite more friends to an outing I organise', (tester) async {
      await pumpRoute(tester, Routes.outing('padel-doubles'));

      expect(find.text('Thursday, 9:00 PM · table for 4'), findsNothing);
      await tester.tap(find.byTooltip('Edit outing'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Sara');
      await tapText(tester, 'Save changes');

      expect(find.text('Outing updated.'), findsOneWidget);
      expect(find.textContaining('table for 5'), findsOneWidget);
    });

    testWidgets('no Edit button on outings someone else organises', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.outing('escape-room'));
      expect(find.byTooltip('Edit outing'), findsNothing);
    });

    test('setting and clearing the date', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final actions = container.read(outingsProvider.notifier);

      actions.setDate('padel-doubles', null);
      expect(container.read(outingProvider('padel-doubles')).date, isNull);
      actions.setDate('padel-doubles', DateTime(2026, 11, 20, 19));
      expect(
        container.read(outingProvider('padel-doubles')).date,
        DateTime(2026, 11, 20, 19),
      );
    });
  });

  testWidgets('declining an invite removes it from Home and the Inbox', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.home);

    await tapText(tester, 'Bowling night');
    await tapText(tester, 'Not now');

    expect(find.text('You turned down Bowling night.'), findsOneWidget);
    expect(find.text('INVITE · MARIAM'), findsNothing);
    expect(find.byTooltip('Inbox, 2 waiting for you'), findsOneWidget);
  });

  group('Explore search and filters', () {
    testWidgets('search by area', (tester) async {
      await pumpRoute(tester, Routes.explore);

      await tester.enterText(find.byType(SearchBar), 'maadi');
      await tester.pumpAndSettle();

      expect(find.text('Strike Alley Maadi'), findsOneWidget);
      expect(find.text('Café Nile'), findsNothing);
      expect(
        find.text('1 place your group can book through 5rooga.'),
        findsOneWidget,
      );
    });

    testWidgets('filter by type, and say when nothing matches', (tester) async {
      await pumpRoute(tester, Routes.explore);

      final chip = find.widgetWithText(FilterChip, 'Escape room');
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(
        find.text('2 places your group can book through 5rooga.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(SearchBar), 'zamalek');
      await tester.pumpAndSettle();
      expect(
        find.text('No places match. Try another word or clear the filters.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('the bell opens the Inbox', (tester) async {
    await pumpRoute(tester, Routes.home);

    await tester.tap(find.byTooltip('Notifications, 3 waiting for you'));
    await tester.pumpAndSettle();
    expect(find.text('NEEDS YOU'), findsOneWidget);
  });
}

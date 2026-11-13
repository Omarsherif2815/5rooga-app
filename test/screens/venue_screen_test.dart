import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/explore/venue_screen.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/venues_api.dart';
import 'package:rooga/theme/app_theme.dart';

import '../helpers.dart';

/// Makes the screen tall enough to show a whole venue page at once.
Future<void> makeTall(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390 * 3, 3000 * 3);
  await tester.pumpAndSettle();
}

/// Opens Explore and taps [name]'s card.
Future<void> openFromExplore(
  WidgetTester tester,
  String name, {
  ThemeMode mode = ThemeMode.light,
  VenuesProvider? venues,
}) async {
  await pumpRoute(tester, Routes.explore, mode: mode, venues: venues);
  await makeTall(tester);
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('opens Café Nile from Explore and shows its sections ($mode)', (
      tester,
    ) async {
      await openFromExplore(tester, 'Café Nile', mode: mode);

      expect(find.byType(VenueScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Café Nile'),
        ),
        findsOneWidget,
      );
      expect(find.text('Restaurant · Zamalek · Mid'), findsOneWidget);

      // Rules.
      expect(find.text('Everyone orders ahead in the app'), findsOneWidget);
      expect(find.text('Deposit 200 EGP per person to book'), findsOneWidget);

      // The menu by section, in order, with each dish.
      final sections = ['Starters', 'Mains', 'Desserts', 'Drinks'];
      for (final s in sections) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      final tops = [for (final s in sections) tester.getTopLeft(find.text(s))];
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i].dy, greaterThan(tops[i - 1].dy));
      }
      for (final item in FakeData.cafeNile.menu) {
        expect(find.text(item.name), findsOneWidget, reason: item.name);
      }
      expect(find.text('Mezze platter'), findsOneWidget);
      expect(find.text('240 EGP'), findsOneWidget);
      expect(find.text('Vegetarian · Good to share'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('"Plan an outing here" starts with that place picked', (
    tester,
  ) async {
    await openFromExplore(tester, 'Café Nile');

    await tester.tap(find.widgetWithText(FilledButton, 'Plan an outing here'));
    await tester.pumpAndSettle();

    expect(find.text('New outing'), findsOneWidget);
    final tile = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'Café Nile'),
    );
    expect(tile.value, isTrue);
  });

  testWidgets('a place without a menu says so and shows its deposit', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.venue, arguments: FakeData.strikeAlley.id);

    expect(find.text('This place has no menu in the app.'), findsOneWidget);
    expect(find.text('Deposit 150 EGP per person to book'), findsOneWidget);
    expect(find.text('Order when you get there'), findsOneWidget);
    expect(find.text('Starters'), findsNothing);
  });

  testWidgets('a sold-out dish says so in words', (tester) async {
    final soldOut = FakeData.cafeNile.copyWith(
      menu: [
        for (final m in FakeData.cafeNile.menu)
          m.id == 'mezze' ? m.copyWith(available: false) : m,
      ],
    );
    final venues = VenuesProvider([soldOut]);
    await pumpRoute(
      tester,
      Routes.venue,
      arguments: 'cafe-nile',
      venues: venues,
    );
    await makeTall(tester);

    // Mango juice is sold out in the fake data; now the mezze too.
    expect(find.text('Sold out today'), findsNWidgets(2));
    final mezzeRow = find.ancestor(
      of: find.text('Mezze platter'),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(
        of: mezzeRow.first,
        matching: find.text('Sold out today'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows the distance once the position is known', (tester) async {
    final venues = VenuesProvider()..setHere(zamalek.lat, zamalek.lng);
    await pumpRoute(
      tester,
      Routes.venue,
      arguments: FakeData.smashPadel.id,
      venues: venues,
    );

    expect(find.text('0.9 km away'), findsOneWidget);
  });

  testWidgets('no distance without a position', (tester) async {
    await pumpRoute(tester, Routes.venue, arguments: 'cafe-nile');
    expect(find.textContaining('km away'), findsNothing);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('an unknown id shows a not-found state ($mode)', (
      tester,
    ) async {
      await pumpRoute(
        tester,
        Routes.venue,
        arguments: 'no-such-place',
        mode: mode,
      );

      expect(find.text("We couldn't find this place"), findsOneWidget);
      expect(find.text('Plan an outing here'), findsNothing);
      expect(tester.takeException(), isNull);

      // Nothing below it, so Back goes to Explore.
      await tester.tap(find.widgetWithText(FilledButton, 'Back to Explore'));
      await tester.pumpAndSettle();
      expect(find.text("We couldn't find this place"), findsNothing);
      expect(find.text('Search places or areas'), findsOneWidget);
    });
  }

  testWidgets('no id at all is not found either', (tester) async {
    await pumpRoute(tester, Routes.venue);
    expect(find.text("We couldn't find this place"), findsOneWidget);
  });

  testWidgets('live: a spinner while the venues are still loading', (
    tester,
  ) async {
    final reply = Completer<http.Response>();
    final api = VenuesApi(
      DbApi(
        baseUrl: 'https://rooga-test.firebaseio.com',
        client: MockClient((_) => reply.future),
      ),
    );
    final venues = VenuesProvider(null, api);
    unawaited(venues.load());
    usePhoneScreen(tester);
    await tester.pumpWidget(
      AppProviders(
        venues: venues,
        child: MaterialApp(
          theme: AppTheme.light,
          onGenerateRoute: onGenerateRoute,
          onGenerateInitialRoutes: (_) => [
            onGenerateRoute(
              const RouteSettings(name: Routes.venue, arguments: 'cafe-nile'),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Loading the place…'), findsOneWidget);
    expect(find.text("We couldn't find this place"), findsNothing);

    reply.complete(http.Response('null', 200));
    await tester.pumpAndSettle();
    expect(find.text("We couldn't find this place"), findsOneWidget);
  });
}

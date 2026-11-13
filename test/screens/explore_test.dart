import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/explore/explore_screen.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/local_cache.dart';
import 'package:rooga/services/venues_api.dart';
import 'package:rooga/theme/app_theme.dart';

import '../helpers.dart';

const base = 'https://rooga-test.firebaseio.com';

/// The database: Café Nile and Strike Alley, with their menus.
final database = {
  'venues': {
    'cafe-nile': FakeData.cafeNile.toJson(),
    FakeData.strikeAlley.id: FakeData.strikeAlley.toJson(),
  },
  'menus': {
    'cafe-nile': FakeData.cafeNile.menuToJson(),
    FakeData.strikeAlley.id: FakeData.strikeAlley.menuToJson(),
  },
};

/// A live VenuesProvider whose database answers with [respond].
VenuesProvider liveVenues(
  Future<http.Response> Function(http.Request) respond, {
  LocalCache? cache,
}) {
  final api = VenuesApi(DbApi(baseUrl: base, client: MockClient(respond)));
  return VenuesProvider(null, api, null, cache);
}

Future<http.Response> answer(http.Request request) async {
  final key = request.url.path.replaceAll(RegExp(r'^/|\.json$'), '');
  return http.Response(jsonEncode(database[key]), 200);
}

String countText(int n) =>
    '$n ${n == 1 ? 'place' : 'places'} your group can book through 5rooga.';

Future<void> tapChip(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(FilterChip, label);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

void main() {
  test('price words follow priceLevel', () {
    expect(priceLabels[FakeData.sakiaRooftop.priceLevel], 'Budget');
    expect(priceLabels[FakeData.cafeNile.priceLevel], 'Mid');
    expect(priceLabels[FakeData.lockedRoom.priceLevel], 'Treat');
  });

  group('price filter', () {
    testWidgets('Budget shows only the cheap places', (tester) async {
      await pumpRoute(tester, Routes.explore);
      final cheap = FakeData.venues.where((v) => v.priceLevel == 1);

      await tapChip(tester, 'Budget');
      expect(find.text(countText(cheap.length)), findsOneWidget);
      expect(find.text('Sakia Rooftop'), findsOneWidget);
      expect(find.text('Café Nile'), findsNothing);
      expect(find.text('The Locked Room'), findsNothing);
    });

    testWidgets('two prices together show both; off again shows all', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.explore);
      final midOrTreat = FakeData.venues.where((v) => v.priceLevel >= 2);

      await tapChip(tester, 'Mid');
      await tapChip(tester, 'Treat');
      expect(find.text(countText(midOrTreat.length)), findsOneWidget);
      expect(find.text('Café Nile'), findsOneWidget);
      expect(find.text('Sakia Rooftop'), findsNothing);

      await tapChip(tester, 'Mid');
      await tapChip(tester, 'Treat');
      expect(find.text(countText(FakeData.venues.length)), findsOneWidget);
    });

    testWidgets('works with the type filter', (tester) async {
      await pumpRoute(tester, Routes.explore);

      await tapChip(tester, 'Escape room');
      await tapChip(tester, 'Budget');
      expect(
        find.text('No places match. Try another word or clear the filters.'),
        findsOneWidget,
      );
    });

    testWidgets('each place says its price', (tester) async {
      await pumpRoute(tester, Routes.explore);
      expect(find.text('Restaurant · Zamalek · Mid'), findsOneWidget);
    });
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('empty: no match, and Clear filters brings them back ($mode)', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.explore, mode: mode);

      await tester.enterText(find.byType(SearchBar), 'nowhere at all');
      await tester.pumpAndSettle();
      expect(
        find.text('No places match. Try another word or clear the filters.'),
        findsOneWidget,
      );
      expect(find.byType(Card), findsNothing);

      await tester.tap(find.widgetWithText(TextButton, 'Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text(countText(FakeData.venues.length)), findsOneWidget);
      expect(find.text('nowhere at all'), findsNothing);
    });

    testWidgets('error with nothing to show offers Retry ($mode)', (
      tester,
    ) async {
      var offline = true;
      final venues = liveVenues((request) async {
        if (offline) throw http.ClientException('No internet');
        return answer(request);
      });
      await pumpRoute(tester, Routes.explore, mode: mode, venues: venues);

      expect(
        find.text("Couldn't load places. Check your connection."),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);

      offline = false;
      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Café Nile'), findsOneWidget);
      expect(find.text(countText(2)), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  }

  group('Near me', () {
    /// The places' names, top to bottom.
    List<String> shownOrder(WidgetTester tester) {
      final names = [for (final v in FakeData.venues) v.name];
      final shown = names.where((n) => find.text(n).evaluate().isNotEmpty);
      return shown.toList()..sort(
        (a, b) => tester
            .getTopLeft(find.text(a))
            .dy
            .compareTo(tester.getTopLeft(find.text(b)).dy),
      );
    }

    Future<void> pumpTall(
      WidgetTester tester,
      VenuesProvider venues, {
      ThemeMode mode = ThemeMode.light,
    }) async {
      await pumpRoute(tester, Routes.explore, venues: venues, mode: mode);
      // Tall enough to show every place at once.
      tester.view.physicalSize = const Size(390 * 3, 3000 * 3);
      await tester.pumpAndSettle();
    }

    testWidgets('hidden without a LocationService', (tester) async {
      await pumpRoute(tester, Routes.explore);
      expect(find.widgetWithText(FilterChip, 'Near me'), findsNothing);
    });

    testWidgets('setHere sorts by distance and rows show "x.x km"', (
      tester,
    ) async {
      final venues = VenuesProvider();
      await pumpTall(tester, venues);
      expect(shownOrder(tester), [for (final v in FakeData.venues) v.name]);

      venues.setHere(30.0609, 31.2234); // at Café Nile
      await tester.pumpAndSettle();
      expect(shownOrder(tester), nearestFirst);
      expect(find.text('Restaurant · Zamalek · Mid · 0.0 km'), findsOneWidget);
      expect(find.text('Padel court · Zamalek · Mid · 0.9 km'), findsOneWidget);
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('tapping Near me puts the nearest first ($mode)', (
        tester,
      ) async {
        final location = FakeLocation((lat: 30.0609, lng: 31.2234));
        final venues = VenuesProvider(null, null, null, null, location);
        await pumpTall(tester, venues, mode: mode);
        expect(location.asked, 0, reason: 'asks only when tapped');

        await tapChip(tester, 'Near me');
        expect(location.asked, 1);
        expect(shownOrder(tester), nearestFirst);
        final chip = tester.widget<FilterChip>(
          find.widgetWithText(FilterChip, 'Near me'),
        );
        expect(chip.selected, isTrue);

        // Off again: the usual order, distances still shown.
        await tapChip(tester, 'Near me');
        expect(shownOrder(tester), [for (final v in FakeData.venues) v.name]);
        expect(
          find.text('Restaurant · Zamalek · Mid · 0.0 km'),
          findsOneWidget,
        );
      });
    }

    testWidgets('denied keeps the usual order and says how to fix it', (
      tester,
    ) async {
      final location = FakeLocation(null);
      final venues = VenuesProvider(null, null, null, null, location);
      await pumpTall(tester, venues);

      await tapChip(tester, 'Near me');
      expect(location.asked, 1);
      expect(find.text('Turn on location to sort by distance'), findsOneWidget);
      expect(shownOrder(tester), [for (final v in FakeData.venues) v.name]);
      expect(find.textContaining(' km'), findsNothing);
      final chip = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Near me'),
      );
      expect(chip.selected, isFalse);
    });

    testWidgets('Near me works with the filters', (tester) async {
      final venues = VenuesProvider()..setHere(30.0609, 31.2234);
      await pumpTall(tester, venues);

      await tapChip(tester, 'Mid');
      final mid = [
        for (final n in nearestFirst)
          if (FakeData.venues.firstWhere((v) => v.name == n).priceLevel == 2) n,
      ];
      expect(shownOrder(tester), mid);
    });

    test('formatKm has one decimal', () {
      expect(formatKm(0.947), '0.9 km');
      expect(formatKm(12), '12.0 km');
    });
  });

  testWidgets('loading: a spinner until the first load ends', (tester) async {
    final reply = Completer<http.Response>();
    final venues = liveVenues((_) => reply.future);
    usePhoneScreen(tester);
    await tester.pumpWidget(
      AppProviders(
        venues: venues,
        child: MaterialApp(theme: AppTheme.light, home: const ExploreScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Loading places…'), findsOneWidget);
    expect(find.textContaining('No places'), findsNothing);

    // Answer at last, so the request's timeout timer (DbApi) stops.
    reply.complete(http.Response('null', 200));
    await tester.pump();
  });

  testWidgets('an empty database says there are no places yet', (tester) async {
    final venues = liveVenues((_) async => http.Response('null', 200));
    await pumpRoute(tester, Routes.explore, venues: venues);

    expect(
      find.text('No places yet. Pull down to check again.'),
      findsOneWidget,
    );
  });

  testWidgets('a failed refresh keeps the places, with a note and Retry', (
    tester,
  ) async {
    var offline = false;
    final venues = liveVenues((request) async {
      if (offline) throw http.ClientException('No internet');
      return answer(request);
    });
    await pumpRoute(tester, Routes.explore, venues: venues);
    expect(find.text('Café Nile'), findsOneWidget);

    offline = true;
    await tester.runAsync(venues.load);
    await tester.pumpAndSettle();
    expect(
      find.text("Couldn't refresh the places. Check your connection."),
      findsOneWidget,
    );
    expect(find.text('Café Nile'), findsOneWidget);

    offline = false;
    await tester.tap(find.widgetWithText(TextButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('pull to refresh loads the places again', (tester) async {
    var gets = 0;
    final venues = liveVenues((request) async {
      gets++;
      return answer(request);
    });
    await pumpRoute(tester, Routes.explore, venues: venues);
    final before = gets;

    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(gets, greaterThan(before));
    expect(find.text('Café Nile'), findsOneWidget);
  });

  group('offline with saved places', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('rooga_explore');
      Hive.init(dir.path);
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    testWidgets('shows them with "Offline. Showing places saved …"', (
      tester,
    ) async {
      final cache = (await tester.runAsync(() async {
        final cache = await LocalCache.openBox();
        await cache.saveVenues([
          FakeData.cafeNile,
        ], now: DateTime.now().copyWith(hour: 12, minute: 40));
        return cache;
      }))!;
      final venues = liveVenues(
        (_) async => throw http.ClientException('No internet'),
        cache: cache,
      );
      await pumpRoute(tester, Routes.explore, venues: venues);

      expect(find.text('Offline. Showing places saved 12:40'), findsOneWidget);
      expect(find.text('Café Nile'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Retry'), findsOneWidget);
    });
  });
}

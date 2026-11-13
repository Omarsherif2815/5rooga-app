import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/local_cache.dart';
import 'package:rooga/services/venues_api.dart';

import '../helpers.dart';

const offlineNote =
    'Offline. This is the copy saved on your phone. You can make changes '
    'once it loads.';

/// The manager's pages while only the copy kept on the phone is shown
/// (offline): it can be read but not changed, so it can't overwrite newer
/// dishes in the database.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rooga_read_only');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  /// A live provider, offline, with Café Nile in the cache.
  Future<VenuesProvider> offlineWithCache(WidgetTester tester) async {
    final cache = (await tester.runAsync(() async {
      final cache = await LocalCache.openBox();
      await cache.saveVenues([FakeData.cafeNile]);
      return cache;
    }))!;
    final api = VenuesApi(
      DbApi(
        baseUrl: 'https://rooga-test.firebaseio.com',
        client: MockClient((_) async => throw http.ClientException('off')),
      ),
    );
    return VenuesProvider(null, api, null, cache);
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('menu: the saved copy shows, read-only (${mode.name})', (
      tester,
    ) async {
      final venues = await offlineWithCache(tester);
      await pumpRoute(tester, Routes.manageMenu, venues: venues, mode: mode);

      expect(find.text(offlineNote), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Retry'), findsOneWidget);
      expect(find.text(FakeData.cafeNile.menu.first.name), findsOneWidget);
      expect(find.text('Add dish'), findsNothing);
      final switches = tester.widgetList<Switch>(find.byType(Switch));
      expect(switches, isNotEmpty);
      expect(switches.every((s) => s.onChanged == null), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('settings: the switch and deposit are off (${mode.name})', (
      tester,
    ) async {
      final venues = await offlineWithCache(tester);
      await pumpRoute(
        tester,
        Routes.manageSettings,
        venues: venues,
        mode: mode,
      );

      expect(find.text(offlineNote), findsOneWidget);
      final preorder = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(preorder.onChanged, isNull);
      final deposit = tester.widget<ListTile>(
        find.widgetWithText(ListTile, 'Deposit per person'),
      );
      expect(deposit.enabled, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('demo mode: no note and the menu can be changed', (tester) async {
    await pumpRoute(tester, Routes.manageMenu);
    expect(find.text(offlineNote), findsNothing);
    expect(find.text('Add dish'), findsOneWidget);
  });
}

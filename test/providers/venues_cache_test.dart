import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/local_cache.dart';
import 'package:rooga/services/venues_api.dart';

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

Session session(String uid) => Session(
  uid: uid,
  email: '$uid@test.com',
  idToken: 'tok',
  refreshToken: 'ref',
  expiresAt: DateTime(2100),
);

void main() {
  late Directory dir;
  late LocalCache cache;
  late bool offline;
  late int gets;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rooga_venues_cache');
    Hive.init(dir.path);
    cache = await LocalCache.openBox();
    offline = false;
    gets = 0;
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  VenuesProvider provider() {
    final client = MockClient((request) async {
      gets++;
      if (offline) throw http.ClientException('No internet');
      final key = request.url.path.replaceAll(RegExp(r'^/|\.json$'), '');
      return http.Response(jsonEncode(database[key]), 200);
    });
    final api = VenuesApi(DbApi(baseUrl: base, client: client));
    return VenuesProvider(null, api, null, cache);
  }

  test('a successful load is saved to the cache', () async {
    final venues = provider();
    await venues.load();
    expect(venues.loadError, isNull);
    final cached = cache.loadVenues()!;
    expect(cached.venues.map((v) => v.id), [
      'cafe-nile',
      FakeData.strikeAlley.id,
    ]);
    expect(cached.venues.first.menu, hasLength(FakeData.cafeNile.menu.length));
    expect(
      DateTime.now().difference(cached.savedAt),
      lessThan(const Duration(minutes: 1)),
    );
  });

  test('offline: the cached venues show, with loadError', () async {
    await cache.saveVenues([
      FakeData.cafeNile,
    ], now: DateTime.now().copyWith(hour: 12, minute: 40));
    offline = true;
    final venues = provider();
    expect(venues.venues, isEmpty, reason: 'nothing before the first load');

    await venues.load();
    expect(venues.venues.map((v) => v.id), ['cafe-nile']);
    expect(
      venues.byId('cafe-nile').menu,
      hasLength(FakeData.cafeNile.menu.length),
    );
    expect(venues.loadError, 'Offline. Showing places saved 12:40 PM');
    expect(venues.loaded, isFalse, reason: 'not the database copy');
    expect(venues.loading, isFalse);
  });

  test('saved on an earlier day: the message says which day', () async {
    await cache.saveVenues([
      FakeData.cafeNile,
    ], now: DateTime(2025, 11, 3, 9, 5));
    offline = true;
    final venues = provider();
    await venues.load();
    expect(venues.loadError, 'Offline. Showing places saved 3 Nov, 9:05 AM');
  });

  test('the cache shows at once, then the fetch replaces it', () async {
    await cache.saveVenues([FakeData.cafeNile]);
    final venues = provider();
    final seen = <List<String>>[];
    venues.addListener(() => seen.add([for (final v in venues.venues) v.id]));

    await venues.load();
    // First notify (loading): the cached list. Last: the database's.
    expect(seen.first, ['cafe-nile']);
    expect(seen.last, ['cafe-nile', FakeData.strikeAlley.id]);
    expect(venues.loaded, isTrue);
    expect(venues.loadError, isNull);
  });

  test('offline without a cache: no venues and the plain error', () async {
    offline = true;
    final venues = provider();
    await venues.load();
    expect(venues.venues, isEmpty);
    expect(venues.loadError, contains('No internet'));
  });

  test('sign-out clears the list; the next sign-in shows the cache', () async {
    final venues = provider();
    venues.useSession(session('uid-sara'));
    await pumpEventQueue();
    expect(venues.venues, hasLength(2));

    venues.useSession(null);
    await pumpEventQueue();
    expect(venues.venues, isEmpty);

    offline = true;
    venues.useSession(session('uid-omar'));
    await pumpEventQueue();
    expect(venues.venues, hasLength(2));
    expect(venues.loadError, startsWith('Offline. Showing places saved '));
  });

  group('refreshIfStale', () {
    test('does nothing while signed out', () async {
      final venues = provider();
      await venues.refreshIfStale();
      expect(gets, 0);
    });

    test('fresh venues are not loaded again', () async {
      final venues = provider();
      venues.useSession(session('uid-sara'));
      await pumpEventQueue();
      final after = gets;
      await venues.refreshIfStale();
      expect(gets, after);
    });

    test('older than maxAge: loads again', () async {
      final venues = provider();
      venues.useSession(session('uid-sara'));
      await pumpEventQueue();
      final after = gets;
      await venues.refreshIfStale(maxAge: Duration.zero);
      expect(gets, greaterThan(after));
    });

    test('only the cache shown (a failed fetch): tries again', () async {
      await cache.saveVenues([FakeData.cafeNile]);
      offline = true;
      final venues = provider();
      venues.useSession(session('uid-sara'));
      await pumpEventQueue();
      expect(venues.loadError, isNotNull);

      offline = false;
      await venues.refreshIfStale();
      expect(venues.loadError, isNull);
      expect(venues.venues, hasLength(2));
    });
  });

  test('without a database the cache is never read or written', () async {
    // Given the cache but no api (as if demo mode had been wired wrong).
    await cache.saveVenues([FakeData.strikeAlley]);
    final venues = VenuesProvider(null, null, null, cache);
    await venues.load();
    await venues.refreshIfStale();
    expect(venues.venues, FakeData.venues, reason: 'the cache is not read');

    venues.addMenuItem(
      'cafe-nile',
      const MenuItem(
        id: 'draft',
        name: 'Fiteer',
        price: Money.egp(150),
        section: MenuSection.mains,
      ),
    );
    await venues.pendingWrites;
    expect(cache.loadVenues()!.venues.map((v) => v.id), [
      FakeData.strikeAlley.id,
    ], reason: 'the cache is not written');
  });

  group('editing', () {
    const draft = MenuItem(
      id: 'draft',
      name: 'Fiteer',
      price: Money.egp(150),
      section: MenuSection.mains,
    );

    test('the cached copy cannot be changed until a fetch works', () async {
      await cache.saveVenues([FakeData.cafeNile]);
      offline = true;
      final venues = provider();
      await venues.load();
      expect(venues.canEdit, isFalse);

      final before = gets;
      venues
        ..addMenuItem('cafe-nile', draft)
        ..setDeposit('cafe-nile', const Money.egp(500))
        ..setNeedsPreorder('cafe-nile', false);
      await venues.pendingWrites;
      expect(gets, before, reason: 'nothing is sent');
      final shown = venues.byId('cafe-nile');
      expect(shown.menu, hasLength(FakeData.cafeNile.menu.length));
      expect(shown.deposit, FakeData.cafeNile.deposit);
      expect(shown.needsPreorder, FakeData.cafeNile.needsPreorder);

      offline = false;
      await venues.load();
      expect(venues.canEdit, isTrue);
    });

    test('a successful save updates the cached copy', () async {
      final venues = provider();
      await venues.load();
      final savedAt = cache.loadVenues()!.savedAt;

      venues.addMenuItem('cafe-nile', draft);
      await venues.pendingWrites;
      final cached = cache.loadVenues()!;
      expect(
        cached.venues.firstWhere((v) => v.id == 'cafe-nile').menu.last.name,
        'Fiteer',
      );
      expect(cached.savedAt, savedAt, reason: 'still when it was loaded');
    });

    test('a failed save leaves the cached copy as it was', () async {
      final venues = provider();
      await venues.load();
      offline = true;
      venues.addMenuItem('cafe-nile', draft);
      await venues.pendingWrites;
      expect(venues.lastError, startsWith("Couldn't save the menu"));
      final cached = cache.loadVenues()!;
      expect(
        cached.venues.firstWhere((v) => v.id == 'cafe-nile').menu,
        hasLength(FakeData.cafeNile.menu.length),
      );
    });
  });
}

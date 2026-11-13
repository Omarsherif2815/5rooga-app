import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/local_cache.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rooga_cache_test');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('nothing saved yet reads as null', () async {
    final cache = await LocalCache.openBox();
    expect(cache.loadVenues(), isNull);
  });

  test('venues with their menus and coordinates round trip', () async {
    final savedAt = DateTime(2026, 11, 12, 12, 40);
    var cache = await LocalCache.openBox();
    await cache.saveVenues(FakeData.venues, now: savedAt);

    // Read back after closing, as on the next app start.
    await Hive.close();
    Hive.init(dir.path);
    cache = await LocalCache.openBox();
    final loaded = cache.loadVenues()!;

    expect(loaded.savedAt, savedAt);
    expect(loaded.venues.map((v) => v.id), FakeData.venues.map((v) => v.id));
    final nile = loaded.venues.firstWhere((v) => v.id == 'cafe-nile');
    expect(nile.toFullJson(), FakeData.cafeNile.toFullJson());
    expect(nile.lat, FakeData.cafeNile.lat);
    expect(nile.menu.map((m) => m.id), FakeData.cafeNile.menu.map((m) => m.id));
  });

  test('saving again replaces the venues', () async {
    final cache = await LocalCache.openBox();
    await cache.saveVenues(FakeData.venues);
    await cache.saveVenues([FakeData.cafeNile]);
    expect(cache.loadVenues()!.venues.map((v) => v.id), ['cafe-nile']);
  });

  test('a damaged value reads as null instead of throwing', () async {
    final box = await Hive.openBox<String>(LocalCache.boxName);
    await box.put('venues', '{not json');
    expect(LocalCache(box).loadVenues(), isNull);

    await box.put('venues', '{"savedAt":"yesterday","venues":[]}');
    expect(LocalCache(box).loadVenues(), isNull);
  });

  group('cart drafts', () {
    test('round trip per user and outing, and clear', () async {
      final cache = await LocalCache.openBox();
      expect(cache.loadDraft('youssef', 'o1'), isNull);

      await cache.saveDraft('youssef', 'o1', {'grill': 2}, {'mezze': 1});
      final draft = cache.loadDraft('youssef', 'o1')!;
      expect(draft.own, {'grill': 2});
      expect(draft.shared, {'mezze': 1});
      // Another user or outing has its own draft.
      expect(cache.loadDraft('sara', 'o1'), isNull);
      expect(cache.loadDraft('youssef', 'o2'), isNull);

      await cache.clearDraft('youssef', 'o1');
      expect(cache.loadDraft('youssef', 'o1'), isNull);
    });

    test('a damaged draft reads as null', () async {
      final box = await Hive.openBox<String>(LocalCache.boxName);
      await box.put('draft/youssef/o1', '{"own":{"grill":"two"}}');
      expect(LocalCache(box).loadDraft('youssef', 'o1'), isNull);
    });
  });

  test('an empty list is kept as empty, not as nothing', () async {
    final cache = await LocalCache.openBox();
    await cache.saveVenues(const <Venue>[]);
    expect(cache.loadVenues()!.venues, isEmpty);
  });
}

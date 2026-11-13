import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/local_cache.dart';

import '../helpers.dart';
import '../providers/outings_live_test.dart'
    show orderJson, phone, seeded, settle;

/// Friday dinner, booked: Youssef has ordered a grill and a lemon mint.
final booked = FakeData.fridayDinner.copyWith(status: OutingStatus.confirmed);

Future<void> tapText(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rooga_drafts');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  group('cart drafts in OutingsProvider', () {
    test(
      'saved, read back without unknown dishes, cleared on confirm',
      () async {
        final cache = await LocalCache.openBox();
        final outings = OutingsProvider([booked], null, cache);

        outings.saveDraft(
          booked.id,
          own: {'grill': 1, 'kunafa': 2, 'gone-dish': 1},
          shared: {'mezze': 1},
        );
        final draft = outings.loadDraft(booked.id)!;
        expect(draft.own, {'grill': 1, 'kunafa': 2});
        expect(draft.shared, {'mezze': 1});

        outings.confirmMyOrder(booked.id, own: draft.own, shared: draft.shared);
        expect(outings.loadDraft(booked.id), isNull);
      },
    );

    test('the demo keeps no drafts', () {
      final outings = OutingsProvider([booked]);
      outings.saveDraft(booked.id, own: {'grill': 3}, shared: const {});
      expect(outings.loadDraft(booked.id), isNull);
    });
  });

  test('live: ordering while confirmed adds bill items', () async {
    final db = seeded('-N5', {
      ...orderJson(),
      'status': 'confirmed',
      'orders': {
        'youssef': {'grill': 1},
        'sara': {'shawarma': 1},
      },
      'ordersConfirmed': {'youssef': true, 'sara': true},
    });
    final sara = await phone(db, 'sara');
    expect(
      sara.byId('-N5').items.map((i) => i.name),
      isNot(contains('Kunafa')),
    );

    sara.confirmMyOrder(
      '-N5',
      own: {'shawarma': 1, 'kunafa': 1},
      shared: const {},
    );
    await sara.pendingWrites;
    await settle();

    expect(db.at('outings/-N5/orders/sara'), {'shawarma': 1, 'kunafa': 1});
    expect(db.at('outings/-N5/status'), 'confirmed');
    final outing = sara.byId('-N5');
    expect(outing.status, OutingStatus.confirmed);
    expect(outing.items.map((i) => i.name), contains('Kunafa'));
    expect(sara.lastError, isNull);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'a draft survives leaving the menu; confirming adds it to the bill '
      '(${mode.name})',
      (tester) async {
        // In memory: real file writes never finish inside a widget test's
        // fake clock.
        final box = (await tester.runAsync(
          () => Hive.openBox<String>(LocalCache.boxName, bytes: Uint8List(0)),
        ))!;
        final cache = LocalCache(box);
        final outings = OutingsProvider([booked], null, cache);
        await pumpRoute(
          tester,
          Routes.outing,
          arguments: booked.id,
          outings: outings,
          mode: mode,
        );

        // Booked: the outing offers ordering at the table.
        await tapText(tester, 'Add to the bill');
        expect(find.text('Friday dinner · add to the bill'), findsOneWidget);
        expect(find.textContaining('2 items'), findsOneWidget);
        await tapText(tester, 'Fries');
        await tapText(tester, 'Add for me');
        expect(find.textContaining('3 items'), findsOneWidget);

        // Leave without confirming, then come back: the fries are still
        // there, but not on the bill yet.
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(outings.byId(booked.id).orders['youssef'], {
          'grill': 1,
          'lemon': 1,
        });
        await tapText(tester, 'Add to the bill');
        expect(find.textContaining('3 items'), findsOneWidget);
        expect(
          find.text("Your order from last time isn't confirmed yet."),
          findsOneWidget,
        );

        // Confirm: the dish joins the bill and the draft is gone.
        await tapText(tester, 'Review order');
        await tester.tap(find.widgetWithText(FilledButton, 'Add to the bill'));
        await tester.pumpAndSettle();
        expect(find.text('Added to the bill.'), findsOneWidget);
        final outing = outings.byId(booked.id);
        expect(outing.status, OutingStatus.confirmed);
        expect(outing.orders['youssef'], {'grill': 1, 'lemon': 1, 'fries': 1});
        expect(
          outing.items.where(
            (i) => i.name == 'Fries' && i.ownerId == 'youssef',
          ),
          hasLength(1),
        );
        expect(outings.loadDraft(booked.id), isNull);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('no "Add to the bill" before the booking', (tester) async {
    // Friday dinner is still collecting deposits.
    await pumpRoute(tester, Routes.outing, arguments: 'friday-dinner');
    expect(find.text('Add to the bill'), findsNothing);
  });

  testWidgets('no "Add to the bill" at a place without a menu', (tester) async {
    // Padel doubles is booked, but the court has no menu.
    await pumpRoute(tester, Routes.outing, arguments: 'padel-doubles');
    expect(find.text('Add to the bill'), findsNothing);
    expect(find.text('You are all set. See you there!'), findsOneWidget);
  });
}

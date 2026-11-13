import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/services/cloudinary_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/venues_api.dart';

const base = 'https://rooga-test.firebaseio.com';
const photoUrl =
    'https://res.cloudinary.com/demo-cloud/image/upload/v1/rooga/dishes/f.jpg';

const draft = MenuItem(
  id: 'draft',
  name: 'Fiteer',
  price: Money.egp(150),
  section: MenuSection.mains,
);

/// Loads, saves and photo uploads that overlap.
void main() {
  late List<http.Request> requests;
  late int writeStatus;

  /// While set, the database holds `GET /venues.json` until it completes.
  Completer<void>? holdFetch;

  /// What `GET /venues/cafe-nile.json` (read back after a failed save)
  /// answers.
  late Object? readBack;

  setUp(() {
    requests = [];
    writeStatus = 200;
    holdFetch = null;
    readBack = FakeData.cafeNile.toJson();
  });

  /// A live provider holding Café Nile (as loaded). The database has Café
  /// Nile as in the fake data, so a fetch never has the manager's edits.
  VenuesProvider live({CloudinaryApi? cloudinary}) {
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method != 'GET') {
        return writeStatus == 200
            ? http.Response(request.body, 200)
            : http.Response('{"error":"boom"}', writeStatus);
      }
      Object? value;
      switch (request.url.path) {
        case '/venues.json':
          await holdFetch?.future;
          value = {'cafe-nile': FakeData.cafeNile.toJson()};
        case '/menus.json':
          value = {'cafe-nile': FakeData.cafeNile.menuToJson()};
        case '/venues/cafe-nile.json':
          value = readBack;
        case '/menus/cafe-nile.json':
          value = FakeData.cafeNile.menuToJson();
      }
      return http.Response(jsonEncode(value), 200);
    });
    final api = VenuesApi(DbApi(baseUrl: base, token: 'tok', client: client));
    return VenuesProvider([FakeData.cafeNile], api, cloudinary);
  }

  int fetches() => requests.where((r) => r.url.path == '/venues.json').length;

  Map<String, dynamic> lastPut() =>
      jsonDecode(requests.lastWhere((r) => r.method == 'PUT').body)
          as Map<String, dynamic>;

  group('a load that lands while the manager edits', () {
    test('keeps the new dish on screen and in the next save', () async {
      final venues = live();
      holdFetch = Completer();
      final loading = venues.load();
      await pumpEventQueue();

      venues.addMenuItem('cafe-nile', draft);
      holdFetch!.complete();
      await loading;
      await venues.pendingWrites;

      final dish = venues.byId('cafe-nile').menu.last;
      expect(dish.name, 'Fiteer');
      // The next edit saves a menu that still has it.
      venues.setAvailable('cafe-nile', FakeData.cafeNile.menu.first.id, false);
      await venues.pendingWrites;
      expect(lastPut(), contains(dish.id));
      expect(venues.lastError, isNull);
    });

    test('during a photo upload: the dish and its photo are saved', () async {
      final dir = await Directory.systemTemp.createTemp('rooga_race_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}${Platform.pathSeparator}fiteer.jpg');
      await file.writeAsString('fake-jpeg-bytes');

      final upload = Completer<void>();
      final venues = live(
        cloudinary: CloudinaryApi(
          cloudName: 'demo-cloud',
          uploadPreset: 'rooga_unsigned',
          client: MockClient((_) async {
            await upload.future;
            return http.Response(jsonEncode({'secure_url': photoUrl}), 200);
          }),
        ),
      );

      venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: file.path));
      await pumpEventQueue();
      // The fetch (without the new dish) finishes during the upload.
      await venues.load();
      expect(venues.byId('cafe-nile').menu.last.name, 'Fiteer');

      upload.complete();
      await venues.pendingWrites;
      final dish = venues.byId('cafe-nile').menu.last;
      expect(dish.name, 'Fiteer');
      expect(dish.photoPath, photoUrl);
      expect(lastPut()[dish.id]['photoUrl'], photoUrl);
      expect(venues.lastError, isNull);
    });

    test('a venue without edits still takes the fetched copy', () async {
      final venues = live();
      venues.setAvailable('cafe-nile', FakeData.cafeNile.menu.first.id, false);
      await venues.pendingWrites;
      // The edit was saved before this load started, so the fetch has the
      // database's copy (here: the fake data, available again).
      await venues.load();
      expect(venues.byId('cafe-nile').menu.first.available, isTrue);
    });
  });

  test('an Error reading the venue back does not stop later saves', () async {
    final venues = live();
    writeStatus = 500;
    // A value of the wrong type (e.g. imported in the console): reading it
    // throws a TypeError, which is not an Exception.
    readBack = {...FakeData.cafeNile.toJson(), 'lat': '30.06'};

    venues.addMenuItem('cafe-nile', draft);
    await venues.pendingWrites;
    expect(venues.lastError, "Couldn't save the menu. Check your connection.");

    writeStatus = 200;
    venues.clearLastError();
    venues.setDeposit('cafe-nile', const Money.egp(300));
    await venues.pendingWrites;
    expect(requests.last.method, 'PATCH');
    expect(venues.lastError, isNull);
  });

  group('overlapping loads', () {
    test('a second load while one runs waits for it (one fetch)', () async {
      final venues = live();
      holdFetch = Completer();
      final first = venues.load();
      final second = venues.load();
      expect(identical(first, second), isTrue);
      await pumpEventQueue();
      expect(venues.loading, isTrue);

      holdFetch!.complete();
      await second;
      expect(fetches(), 1);
      expect(venues.loading, isFalse);
      expect(venues.loadError, isNull);

      // Once done, the next load fetches again.
      await venues.load();
      expect(fetches(), 2);
    });

    test('a pull during a failing startup load shares its result; the next '
        'load fetches again', () async {
      var offline = true;
      final gate = Completer<void>();
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/venues.json') {
          await gate.future;
          if (offline) throw http.ClientException('No internet');
        }
        final key = request.url.path.replaceAll(RegExp(r'^/|\.json$'), '');
        return http.Response(
          jsonEncode(
            key == 'venues'
                ? {'cafe-nile': FakeData.cafeNile.toJson()}
                : {'cafe-nile': FakeData.cafeNile.menuToJson()},
          ),
          200,
        );
      });
      final venues = VenuesProvider(
        null,
        VenuesApi(DbApi(baseUrl: base, client: client)),
      );
      // The startup load fails late; a pull to refresh meanwhile joins it,
      // so an older result can never land over a newer one.
      final startup = venues.load();
      final pull = venues.load();
      expect(identical(startup, pull), isTrue);
      gate.complete();
      await Future.wait([startup, pull]);
      expect(fetches(), 1, reason: 'no second fetch to race the first');
      expect(venues.loadError, contains('No internet'));
      expect(venues.loading, isFalse);

      offline = false;
      await venues.load();
      expect(venues.loadError, isNull);
      expect(venues.venues.map((v) => v.id), ['cafe-nile']);
    });
  });

  test('"Saved without photo" only shows once the menu is saved', () async {
    final venues = live(
      cloudinary: CloudinaryApi(
        cloudName: 'demo-cloud',
        uploadPreset: 'rooga_unsigned',
        client: MockClient((_) async => throw http.ClientException('off')),
      ),
    );
    final errors = <String>[];
    venues.addListener(() {
      final error = venues.lastError;
      if (error != null && (errors.isEmpty || errors.last != error)) {
        errors.add(error);
      }
    });

    // Offline: the upload and the save both fail.
    writeStatus = 500;
    venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: '/tmp/a.jpg'));
    await venues.pendingWrites;
    expect(errors, ["Couldn't save the menu. Check your connection."]);

    // Online again, upload still failing: the dish is saved, then it says
    // the photo was left out.
    errors.clear();
    venues.clearLastError();
    writeStatus = 200;
    venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: '/tmp/b.jpg'));
    await venues.pendingWrites;
    expect(errors, [
      "Saved without photo: couldn't upload it. Try adding it again.",
    ]);
    expect(requests.last.method, 'PUT');
  });
}

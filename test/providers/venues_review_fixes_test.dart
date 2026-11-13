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

import '../helpers.dart';

const base = 'https://rooga-test.firebaseio.com';
const photoUrl =
    'https://res.cloudinary.com/demo-cloud/image/upload/v1/rooga/x.jpg';

const draft = MenuItem(
  id: 'draft',
  name: 'Fiteer',
  price: Money.egp(150),
  section: MenuSection.mains,
);

void main() {
  late List<http.Request> requests;
  late List<http.BaseRequest> uploads;

  /// No connection while true: every request throws a ClientException.
  late bool offline;

  /// What writes answer while online.
  late int writeStatus;

  setUp(() {
    requests = [];
    uploads = [];
    offline = false;
    writeStatus = 200;
  });

  http.Client database() => MockClient((request) async {
    if (offline) throw http.ClientException('No internet');
    requests.add(request);
    if (request.method != 'GET') {
      return writeStatus == 200
          ? http.Response(request.body, 200)
          : http.Response('{"error":"Permission denied"}', writeStatus);
    }
    final value = switch (request.url.path) {
      '/venues/cafe-nile.json' => FakeData.cafeNile.toJson(),
      '/menus/cafe-nile.json' => FakeData.cafeNile.menuToJson(),
      _ => null,
    };
    return http.Response(jsonEncode(value), 200);
  });

  CloudinaryApi cloudinary({int status = 200}) => CloudinaryApi(
    cloudName: 'demo-cloud',
    uploadPreset: 'rooga_unsigned',
    client: MockClient((request) async {
      if (offline) throw http.ClientException('No internet');
      uploads.add(request);
      return status == 200
          ? http.Response(jsonEncode({'secure_url': photoUrl}), 200)
          : http.Response('{"error":{"message":"Bad preset"}}', status);
    }),
  );

  /// A live provider holding Café Nile (as loaded).
  VenuesProvider live({CloudinaryApi? photos, FakeLocation? location}) =>
      VenuesProvider(
        [FakeData.cafeNile],
        VenuesApi(DbApi(baseUrl: base, token: 'tok', client: database())),
        photos,
        null,
        location,
      );

  Future<String> photoFile() async {
    final dir = await Directory.systemTemp.createTemp('rooga_fix_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}${Platform.pathSeparator}photo.jpg');
    await file.writeAsString('fake-jpeg-bytes');
    return file.path;
  }

  group('a value of the wrong type in the database', () {
    test('ends the load with an error instead of spinning forever; Retry '
        'loads once it is fixed', () async {
      final menu = FakeData.cafeNile.menuToJson();
      final first = menu.keys.first;
      final good = menu[first];
      // e.g. set in the console: the rules don't check this field's type.
      menu[first] = {...menu[first] as Map, 'available': 'yes'};
      final client = MockClient((request) async {
        final value = switch (request.url.path) {
          '/venues.json' => {'cafe-nile': FakeData.cafeNile.toJson()},
          '/menus.json' => {'cafe-nile': menu},
          _ => null,
        };
        return http.Response(jsonEncode(value), 200);
      });
      final venues = VenuesProvider(
        null,
        VenuesApi(DbApi(baseUrl: base, client: client)),
      );

      // It completes normally: no unhandled error escapes.
      await venues.load();
      expect(venues.loading, isFalse);
      expect(venues.loaded, isFalse);
      expect(venues.loadError, "Couldn't read the places. Try again later.");
      expect(venues.venues, isEmpty);

      // The failed load is not left running: Retry fetches again.
      menu[first] = good;
      await venues.load();
      expect(venues.loadError, isNull);
      expect(venues.loaded, isTrue);
      expect(venues.venues.single.id, 'cafe-nile');
    });
  });

  group('dish photo while offline', () {
    test(
      'a failed save keeps the local photo; the next save uploads it',
      () async {
        final venues = live(photos: cloudinary());
        final path = await photoFile();
        offline = true;

        venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: path));
        await venues.pendingWrites;

        // Nothing was saved and the read-back failed too: the dish stays on
        // screen with its photo, and only the failed save is reported.
        final dish = venues.byId('cafe-nile').menu.last;
        expect(dish.name, 'Fiteer');
        expect(dish.photoPath, path);
        expect(
          venues.lastError,
          "Couldn't save the menu. Check your connection.",
        );

        // Back online: the next edit uploads the photo and saves it.
        offline = false;
        venues.clearLastError();
        venues.setAvailable('cafe-nile', dish.id, false);
        await venues.pendingWrites;
        expect(uploads, hasLength(1));
        final menu = jsonDecode(requests.last.body) as Map<String, dynamic>;
        expect(menu[dish.id]['photoUrl'], photoUrl);
        expect(venues.byId('cafe-nile').menu.last.photoPath, photoUrl);
        expect(venues.lastError, isNull);
      },
    );

    test('a refused upload with a working save still drops the photo and '
        'says so', () async {
      final venues = live(photos: cloudinary(status: 400));
      venues.addMenuItem(
        'cafe-nile',
        draft.copyWith(photoPath: await photoFile()),
      );
      await venues.pendingWrites;
      expect(venues.byId('cafe-nile').menu.last.photoPath, isNull);
      expect(venues.lastError, startsWith('Saved without photo'));
    });
  });

  test('Undo after a refused removal does not add the dish twice', () async {
    final venues = live();
    writeStatus = 403;
    final dish = FakeData.cafeNile.menu[1];
    final index = venues.removeMenuItem('cafe-nile', dish.id);
    await venues.pendingWrites;
    // The database's copy, which still has the dish, is shown again.
    expect(
      venues.byId('cafe-nile').menu.where((m) => m.id == dish.id),
      hasLength(1),
    );
    final puts = requests.where((r) => r.method == 'PUT').length;

    venues.restoreMenuItem('cafe-nile', dish, index);
    await venues.pendingWrites;
    final menu = venues.byId('cafe-nile').menu;
    expect(menu.where((m) => m.id == dish.id), hasLength(1));
    expect(menu, hasLength(FakeData.cafeNile.menu.length));
    expect(requests.where((r) => r.method == 'PUT'), hasLength(puts));
  });

  group('venue location', () {
    const here = (lat: 30.05, lng: 31.25);

    test('"Use my location" saves where the phone is', () async {
      final venues = live(location: FakeLocation(here));
      expect(await venues.setLocationHere('cafe-nile'), isTrue);
      expect(venues.byId('cafe-nile').lat, here.lat);
      expect(venues.byId('cafe-nile').lng, here.lng);
      await venues.pendingWrites;
      final request = requests.single;
      expect(request.method, 'PATCH');
      expect(request.url.path, '/venues/cafe-nile.json');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['lat'], here.lat);
      expect(body['lng'], here.lng);
      expect(body['name'], 'Café Nile');
    });

    test('a new venue gets a distance once its location is set', () async {
      final venues = VenuesProvider(null, null, null, null, FakeLocation(here));
      venues.addVenue(
        const Venue(
          id: 'koshary-corner',
          name: 'Koshary Corner',
          area: 'Dokki',
          kind: VenueKind.restaurant,
        ),
      );
      venues.setHere(zamalek.lat, zamalek.lng);
      expect(venues.distanceKm(venues.byId('koshary-corner')), isNull);
      expect(await venues.setLocationHere('koshary-corner'), isTrue);
      expect(venues.distanceKm(venues.byId('koshary-corner')), isNotNull);
    });

    test('location off or denied changes nothing', () async {
      final venues = live(location: FakeLocation(null));
      expect(await venues.setLocationHere('cafe-nile'), isFalse);
      expect(venues.byId('cafe-nile').lat, FakeData.cafeNile.lat);
      await venues.pendingWrites;
      expect(requests, isEmpty);
      expect(venues.locating, isFalse);
    });

    test(
      'nothing changes while the venues are not the database copy',
      () async {
        final location = FakeLocation(here);
        final venues = VenuesProvider(
          null,
          VenuesApi(DbApi(baseUrl: base, client: database())),
          null,
          null,
          location,
        );
        expect(venues.canEdit, isFalse);
        expect(await venues.setLocationHere('cafe-nile'), isFalse);
        expect(location.asked, 0);
      },
    );
  });

  group('cover photo', () {
    test('is uploaded to rooga/venues and saved on the venue', () async {
      final venues = live(photos: cloudinary());
      expect(venues.canAddCoverPhoto, isTrue);
      await venues.setCoverPhoto('cafe-nile', await photoFile());
      expect(venues.uploadingCover, isFalse);
      expect(venues.byId('cafe-nile').photoUrl, photoUrl);
      final upload = latin1.decode((uploads.single as http.Request).bodyBytes);
      expect(upload, contains(CloudinaryApi.venuesFolder));
      await venues.pendingWrites;
      final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(requests.single.method, 'PATCH');
      expect(body['photoUrl'], photoUrl);
    });

    test('a failed upload throws and changes nothing', () async {
      final venues = live(photos: cloudinary());
      offline = true;
      await expectLater(
        venues.setCoverPhoto('cafe-nile', await photoFile()),
        throwsA(isA<http.ClientException>()),
      );
      expect(venues.uploadingCover, isFalse);
      expect(venues.byId('cafe-nile').photoUrl, isNull);
      await venues.pendingWrites;
      expect(requests, isEmpty);
    });

    test('is not offered in demo mode or without Cloudinary', () {
      expect(VenuesProvider().canAddCoverPhoto, isFalse);
      expect(live().canAddCoverPhoto, isFalse);
    });
  });
}

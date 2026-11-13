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

/// The database's copy of Café Nile, as a failed save shows it again.
final serverVenue = FakeData.cafeNile.toJson();
final serverMenu = FakeData.cafeNile.menuToJson();

void main() {
  late List<http.Request> requests;

  /// A live provider holding Café Nile, whose writes answer [writeStatus].
  /// With [cloudinary] it can upload dish photos.
  VenuesProvider live({int writeStatus = 200, CloudinaryApi? cloudinary}) {
    requests = [];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method != 'GET') {
        return writeStatus == 200
            ? http.Response(request.body, 200)
            : http.Response('{"error":"boom"}', writeStatus);
      }
      final value = switch (request.url.path) {
        '/venues/cafe-nile.json' => serverVenue,
        '/menus/cafe-nile.json' => serverMenu,
        _ => null,
      };
      return http.Response(jsonEncode(value), 200);
    });
    final api = VenuesApi(DbApi(baseUrl: base, token: 'tok', client: client));
    return VenuesProvider([FakeData.cafeNile], api, cloudinary);
  }

  const draft = MenuItem(
    id: 'draft',
    name: 'Fiteer',
    price: Money.egp(150),
    section: MenuSection.mains,
  );

  test('adding a dish PUTs menus/cafe-nile with the new dish', () async {
    final venues = live();
    venues.addMenuItem('cafe-nile', draft);
    // It shows at once, before the save.
    final added = venues.byId('cafe-nile').menu.last;
    expect(added.name, 'Fiteer');
    expect(added.id, hasLength(20), reason: 'a push id');

    await venues.pendingWrites;
    final request = requests.single;
    expect(request.method, 'PUT');
    expect(request.url.toString(), '$base/menus/cafe-nile.json?auth=tok');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body[added.id], {
      'name': 'Fiteer',
      'price': 15000,
      'section': 'mains',
      'available': true,
      'position': FakeData.cafeNile.menu.length,
    });
    expect(body, hasLength(FakeData.cafeNile.menu.length + 1));
    expect(venues.lastError, isNull);
  });

  test('a local photo path is not written', () async {
    final venues = live();
    venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: '/tmp/a.jpg'));
    await venues.pendingWrites;
    final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
    final id = venues.byId('cafe-nile').menu.last.id;
    expect((body[id] as Map).containsKey('photoUrl'), isFalse);
  });

  test('removing a dish still returns its index and PUTs the menu without '
      'it; Undo PUTs it back', () async {
    final venues = live();
    final dish = FakeData.cafeNile.menu[1];
    final index = venues.removeMenuItem('cafe-nile', dish.id);
    expect(index, 1);
    await venues.pendingWrites;
    expect(jsonDecode(requests.last.body), isNot(contains(dish.id)));

    venues.restoreMenuItem('cafe-nile', dish, index);
    await venues.pendingWrites;
    final body = jsonDecode(requests.last.body) as Map<String, dynamic>;
    expect(body[dish.id]['position'], 1);
    expect(requests, hasLength(2));
  });

  test(
    'settings are PATCHed to venues/cafe-nile, keeping the location',
    () async {
      final venues = live();
      venues.setDeposit('cafe-nile', const Money.egp(300));
      await venues.pendingWrites;
      final request = requests.single;
      expect(request.method, 'PATCH');
      expect(request.url.toString(), '$base/venues/cafe-nile.json?auth=tok');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['deposit'], 30000);
      expect(body['lat'], 30.0609);
      expect(body['lng'], 31.2234);
    },
  );

  test(
    'saves go one after the other and the last matches the screen',
    () async {
      final venues = live();
      final dish = FakeData.cafeNile.menu.first;
      venues
        ..setAvailable('cafe-nile', dish.id, false)
        ..setAvailable('cafe-nile', dish.id, true);
      await venues.pendingWrites;
      expect(requests, hasLength(2));
      final last = jsonDecode(requests.last.body) as Map<String, dynamic>;
      expect(last[dish.id]['available'], isTrue);
    },
  );

  test('a 500 shows the database copy again and sets lastError', () async {
    final venues = live(writeStatus: 500);
    var notified = 0;
    venues.addListener(() => notified++);

    venues.addMenuItem('cafe-nile', draft);
    expect(venues.byId('cafe-nile').menu, hasLength(serverMenu.length + 1));
    await venues.pendingWrites;

    expect(requests.map((r) => '${r.method} ${r.url.path}'), [
      'PUT /menus/cafe-nile.json',
      'GET /venues/cafe-nile.json',
      'GET /menus/cafe-nile.json',
    ]);
    // The server copy: the new dish is gone again.
    expect(venues.byId('cafe-nile').menu.map((m) => m.id), serverMenu.keys);
    expect(venues.lastError, "Couldn't save the menu. Check your connection.");
    expect(notified, 2);

    venues.clearLastError();
    expect(venues.lastError, isNull);
  });

  test('a failed settings save says so', () async {
    final venues = live(writeStatus: 401);
    venues.setNeedsPreorder('cafe-nile', false);
    await venues.pendingWrites;
    expect(venues.byId('cafe-nile').needsPreorder, isTrue);
    expect(
      venues.lastError,
      "Couldn't save the venue settings. Check your connection.",
    );
  });

  test('demo mode saves nothing and never sets lastError', () async {
    final venues = VenuesProvider();
    venues.addMenuItem('cafe-nile', draft);
    await venues.pendingWrites;
    expect(venues.byId('cafe-nile').menu.last.name, 'Fiteer');
    expect(venues.lastError, isNull);
  });

  group('dish photos', () {
    const photoUrl =
        'https://res.cloudinary.com/demo-cloud/image/upload/v1/rooga/dishes/f.jpg';

    /// A small file standing in for a photo picked on the phone.
    Future<String> photoFile() async {
      final dir = await Directory.systemTemp.createTemp('rooga_dish_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}${Platform.pathSeparator}fiteer.jpg');
      await file.writeAsString('fake-jpeg-bytes');
      return file.path;
    }

    /// Cloudinary answering [status]; every upload goes to [uploads].
    CloudinaryApi cloudinary(
      List<http.BaseRequest> uploads, {
      int status = 200,
    }) => CloudinaryApi(
      cloudName: 'demo-cloud',
      uploadPreset: 'rooga_unsigned',
      client: MockClient((request) async {
        uploads.add(request);
        return status == 200
            ? http.Response(jsonEncode({'secure_url': photoUrl}), 200)
            : http.Response(
                jsonEncode({
                  'error': {'message': 'Upload preset not found'},
                }),
                status,
              );
      }),
    );

    test('on save the photo is uploaded and its URL stored', () async {
      final uploads = <http.BaseRequest>[];
      final venues = live(cloudinary: cloudinary(uploads));
      final path = await photoFile();

      venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: path));
      // The local photo shows at once.
      expect(venues.byId('cafe-nile').menu.last.photoPath, path);
      await venues.pendingWrites;

      expect(uploads.single.url.path, '/v1_1/demo-cloud/image/upload');
      final body = latin1.decode((uploads.single as http.Request).bodyBytes);
      expect(body, contains('rooga/dishes'));
      // The screen and the database both have the https address.
      final dish = venues.byId('cafe-nile').menu.last;
      expect(dish.photoPath, photoUrl);
      final menu = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(menu[dish.id]['photoUrl'], photoUrl);
      expect(venues.lastError, isNull);
    });

    test(
      'a failed upload saves the dish without the photo and says so',
      () async {
        final uploads = <http.BaseRequest>[];
        final venues = live(cloudinary: cloudinary(uploads, status: 400));
        final path = await photoFile();

        venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: path));
        await venues.pendingWrites;

        expect(uploads, hasLength(1));
        final dish = venues.byId('cafe-nile').menu.last;
        expect(dish.name, 'Fiteer');
        expect(dish.photoPath, isNull);
        final request = requests.single;
        expect(request.method, 'PUT');
        final menu = jsonDecode(request.body) as Map<String, dynamic>;
        expect(menu[dish.id], isNot(contains('photoUrl')));
        expect(venues.lastError, startsWith('Saved without photo'));
      },
    );

    test('no connection for the upload: saved without the photo', () async {
      final venues = live(
        cloudinary: CloudinaryApi(
          cloudName: 'demo-cloud',
          uploadPreset: 'rooga_unsigned',
          client: MockClient((_) async => throw http.ClientException('off')),
        ),
      );
      venues.addMenuItem(
        'cafe-nile',
        draft.copyWith(photoPath: await photoFile()),
      );
      await venues.pendingWrites;
      expect(venues.byId('cafe-nile').menu.last.photoPath, isNull);
      expect(requests.single.method, 'PUT');
      expect(venues.lastError, startsWith('Saved without photo'));
    });

    test("without Cloudinary, live mode saves without the photo and can't "
        'add photos', () async {
      final venues = live();
      expect(venues.canAddPhotos, isFalse);
      venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: '/tmp/a.jpg'));
      await venues.pendingWrites;
      expect(venues.byId('cafe-nile').menu.last.photoPath, isNull);
      expect(requests.single.method, 'PUT');
      expect(
        venues.lastError,
        "Saved without photo: photo uploads aren't set up.",
      );
    });

    test('an https photo is not uploaded again', () async {
      final uploads = <http.BaseRequest>[];
      final venues = live(cloudinary: cloudinary(uploads));
      expect(venues.canAddPhotos, isTrue);
      venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: photoUrl));
      await venues.pendingWrites;
      expect(uploads, isEmpty);
      expect(venues.byId('cafe-nile').menu.last.photoPath, photoUrl);
    });

    test('demo mode keeps the local path and uploads nothing', () async {
      final venues = VenuesProvider();
      expect(venues.canAddPhotos, isTrue);
      venues.addMenuItem('cafe-nile', draft.copyWith(photoPath: '/tmp/a.jpg'));
      await venues.pendingWrites;
      expect(venues.byId('cafe-nile').menu.last.photoPath, '/tmp/a.jpg');
      expect(venues.lastError, isNull);
    });
  });
}

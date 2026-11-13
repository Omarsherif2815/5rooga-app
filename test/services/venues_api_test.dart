import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/venues_api.dart';

const base = 'https://rooga-test.firebaseio.com';

void main() {
  late List<http.Request> requests;
  late Object? answer;

  VenuesApi api() {
    requests = [];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response(jsonEncode(answer), 200);
    });
    return VenuesApi(DbApi(baseUrl: base, token: 'tok', client: client));
  }

  setUp(() => answer = null);

  test('saveVenue PATCHes venues/{id} without the menu', () async {
    await api().saveVenue(FakeData.cafeNile);
    final request = requests.single;
    expect(request.method, 'PATCH');
    expect(request.url.toString(), '$base/venues/cafe-nile.json?auth=tok');
    final body = jsonDecode(request.body) as Map;
    expect(body['deposit'], FakeData.cafeNile.deposit.piastres);
    expect(body['lat'], 30.0609);
    expect(body.containsKey('menu'), isFalse);
  });

  test('saveMenu PUTs the whole menu with positions', () async {
    await api().saveMenu(FakeData.cafeNile);
    final request = requests.single;
    expect(request.method, 'PUT');
    expect(request.url.toString(), '$base/menus/cafe-nile.json?auth=tok');
    final body = jsonDecode(request.body) as Map;
    expect(body.keys, [for (final m in FakeData.cafeNile.menu) m.id]);
    final first = FakeData.cafeNile.menu.first;
    expect(body[first.id]['position'], 0);
    expect(body[first.id]['price'], first.price.piastres);
  });

  group('fetchVenue', () {
    test('reads the venue and its menu', () async {
      final db = DbApi(
        baseUrl: base,
        client: MockClient((request) async {
          final path = request.url.path;
          final value = path == '/venues/cafe-nile.json'
              ? FakeData.cafeNile.toJson()
              : FakeData.cafeNile.menuToJson();
          return http.Response(jsonEncode(value), 200);
        }),
      );
      final venue = await VenuesApi(db).fetchVenue('cafe-nile');
      expect(venue!.name, 'Café Nile');
      expect(venue.menu.map((m) => m.id), [
        for (final m in FakeData.cafeNile.menu) m.id,
      ]);
    });

    test('a missing venue is null', () async {
      expect(await api().fetchVenue('nowhere'), isNull);
      expect(requests.single.url.path, '/venues/nowhere.json');
    });
  });
}

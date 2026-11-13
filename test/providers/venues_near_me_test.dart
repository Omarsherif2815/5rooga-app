import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/venues_api.dart';

import '../helpers.dart';

List<String> names(List<Venue> venues) => [for (final v in venues) v.name];

/// The usual order: A-Z from the database, FakeData's order in the demo.
List<String> usual() => names(FakeData.venues);

void main() {
  test('without a LocationService there is no Near me', () async {
    final venues = VenuesProvider();
    expect(venues.canLocate, isFalse);
    expect(await venues.locate(), isFalse);
    expect(venues.nearMeFirst, isFalse);
    expect(venues.distanceKm(FakeData.cafeNile), isNull);
    expect(names(venues.listed), usual());
  });

  test('setHere sorts by distance and gives each distance in km', () {
    final venues = VenuesProvider();
    var notified = 0;
    venues.addListener(() => notified++);

    venues.setHere(zamalek.lat, zamalek.lng);
    expect(notified, 1);
    expect(venues.nearMeFirst, isTrue);
    expect(names(venues.listed), nearestFirst);
    expect(venues.distanceKm(FakeData.cafeNile), 0);
    expect(venues.distanceKm(FakeData.smashPadel), closeTo(0.95, 0.01));
    expect(venues.distanceKm(FakeData.puzzleBox), closeTo(26.5, 0.1));
    // `venues` itself keeps its order: other pages don't change.
    expect(names(venues.venues), usual());
  });

  test('venues without coordinates come last, A-Z', () {
    const noMap1 = Venue(
      id: 'x1',
      name: 'Aardvark Café',
      area: 'Dokki',
      kind: VenueKind.cafe,
    );
    const noMap2 = Venue(
      id: 'x2',
      name: 'Zebra Lounge',
      area: 'Dokki',
      kind: VenueKind.cafe,
    );
    final venues = VenuesProvider([noMap2, FakeData.puzzleBox, noMap1]);
    venues.setHere(zamalek.lat, zamalek.lng);

    expect(venues.distanceKm(noMap1), isNull);
    expect(names(venues.listed), [
      'Puzzle Box',
      'Aardvark Café',
      'Zebra Lounge',
    ]);
  });

  test('locate: allowed turns on Near me', () async {
    final location = FakeLocation(zamalek);
    final venues = VenuesProvider(null, null, null, null, location);
    expect(venues.canLocate, isTrue);

    expect(await venues.locate(), isTrue);
    expect(location.asked, 1);
    expect(venues.nearMeFirst, isTrue);
    expect(names(venues.listed), nearestFirst);
  });

  test('locate: denied keeps the usual order', () async {
    final venues = VenuesProvider(null, null, null, null, FakeLocation(null));

    expect(await venues.locate(), isFalse);
    expect(venues.nearMeFirst, isFalse);
    expect(venues.locating, isFalse);
    expect(venues.distanceKm(FakeData.cafeNile), isNull);
    expect(names(venues.listed), usual());
  });

  test('locating shows while it waits for the position', () async {
    final location = FakeLocation(zamalek)..hold = Completer();
    final venues = VenuesProvider(null, null, null, null, location);

    final first = venues.locate();
    expect(venues.locating, isTrue);
    expect(await venues.locate(), isFalse, reason: 'already asking');
    expect(location.asked, 1);

    location.hold!.complete();
    expect(await first, isTrue);
    expect(venues.locating, isFalse);
  });

  test('sortByName goes back to the usual order but keeps the distances', () {
    final venues = VenuesProvider()..setHere(zamalek.lat, zamalek.lng);
    venues.sortByName();

    expect(venues.nearMeFirst, isFalse);
    expect(names(venues.listed), usual());
    expect(venues.distanceKm(FakeData.smashPadel), closeTo(0.95, 0.01));
  });

  test('a failed later locate keeps the earlier position', () async {
    final location = FakeLocation(zamalek);
    final venues = VenuesProvider(null, null, null, null, location);
    await venues.locate();
    venues.sortByName();

    location.position = null;
    expect(await venues.locate(), isFalse);
    expect(venues.nearMeFirst, isFalse);
    expect(venues.distanceKm(FakeData.cafeNile), 0);
  });

  test('sign-out forgets the position (live mode)', () async {
    final client = MockClient(
      (_) async => http.Response(jsonEncode(null), 200),
    );
    final api = VenuesApi(
      DbApi(baseUrl: 'https://rooga-test.firebaseio.com', client: client),
    );
    final venues = VenuesProvider(
      [FakeData.cafeNile],
      api,
      null,
      null,
      FakeLocation(zamalek),
    );
    venues.useSession(
      Session(
        uid: 'youssef',
        email: 'youssef@5rooga.test',
        idToken: 't',
        refreshToken: 'r',
        expiresAt: DateTime(2030),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    await venues.locate();
    expect(venues.nearMeFirst, isTrue);

    venues.useSession(null);
    await Future<void>.delayed(Duration.zero);
    expect(venues.nearMeFirst, isFalse);
    expect(venues.distanceKm(FakeData.cafeNile), isNull);
  });
}

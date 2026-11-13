import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/cloudinary_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/venues_api.dart';

import '../helpers.dart';

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('a manager sets the venue location (${mode.name})', (
      tester,
    ) async {
      const here = (lat: 30.05, lng: 31.25);
      final venues = VenuesProvider(null, null, null, null, FakeLocation(here));
      await pumpRoute(
        tester,
        Routes.manageSettings,
        venues: venues,
        mode: mode,
      );

      expect(find.text('Your page'), findsOneWidget);
      expect(find.text('Location'), findsOneWidget);
      // Café Nile already has one; the demo has no cover photos.
      expect(
        find.text('Set. Guests see how far away you are.'),
        findsOneWidget,
      );
      expect(find.text('Cover photo'), findsNothing);

      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(
        find.text('Location saved. Guests now see how far away you are.'),
        findsOneWidget,
      );
      expect(venues.byId(managedVenueId).lat, here.lat);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('location off: says to turn it on and changes nothing', (
    tester,
  ) async {
    final venues = VenuesProvider(null, null, null, null, FakeLocation(null));
    await pumpRoute(tester, Routes.manageSettings, venues: venues);
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(
      find.text('Turn on location to set where your venue is.'),
      findsOneWidget,
    );
    expect(venues.byId(managedVenueId).lat, FakeData.cafeNile.lat);
  });

  testWidgets('with Cloudinary, the cover photo can be added', (tester) async {
    final venues = VenuesProvider(
      [FakeData.cafeNile],
      VenuesApi(
        DbApi(
          baseUrl: 'https://rooga-test.firebaseio.com',
          // The demo session loads the venues: answer with Cafe Nile.
          client: MockClient((request) async {
            final value = switch (request.url.path) {
              '/venues.json' => {'cafe-nile': FakeData.cafeNile.toJson()},
              '/menus.json' => {'cafe-nile': FakeData.cafeNile.menuToJson()},
              _ => null,
            };
            return http.Response(jsonEncode(value), 200);
          }),
        ),
      ),
      CloudinaryApi(
        cloudName: 'demo-cloud',
        uploadPreset: 'rooga_unsigned',
        client: MockClient((_) async => http.Response('{}', 500)),
      ),
    );
    await pumpRoute(tester, Routes.manageSettings, venues: venues);
    expect(find.text('Cover photo'), findsOneWidget);
    expect(find.text('No cover photo yet.'), findsOneWidget);
    expect(find.text('Add photo'), findsOneWidget);
    // Without a LocationService there is no location row.
    expect(find.text('Location'), findsNothing);
  });
}

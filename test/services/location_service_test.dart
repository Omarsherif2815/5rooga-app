import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:rooga/services/location_service.dart';

Position at(double lat, double lng) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime(2026, 11, 12),
  accuracy: 1000,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

/// The location plugin, answering from fields instead of the phone.
class FakeGeolocator extends GeolocatorPlatform {
  var serviceOn = true;
  var permission = LocationPermission.whileInUse;
  var afterRequest = LocationPermission.whileInUse;
  Object? currentError;
  Position? current = at(30.0609, 31.2234);
  Position? last;
  var requested = 0;
  LocationSettings? settings;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceOn;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requested++;
    return permission = afterRequest;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    settings = locationSettings;
    final error = currentError;
    if (error != null) throw error;
    return current!;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => last;
}

void main() {
  late FakeGeolocator plugin;
  late GeolocatorPlatform original;

  setUp(() {
    original = GeolocatorPlatform.instance;
    plugin = FakeGeolocator();
    GeolocatorPlatform.instance = plugin;
  });

  tearDown(() => GeolocatorPlatform.instance = original);

  const location = LocationService();

  test(
    'allowed: the current position, high accuracy, 10 seconds at most',
    () async {
      expect(await location.here(), (lat: 30.0609, lng: 31.2234));
      expect(plugin.requested, 0, reason: 'already allowed');
      expect(plugin.settings?.accuracy, LocationAccuracy.high);
      expect(plugin.settings?.timeLimit, const Duration(seconds: 10));
    },
  );

  test('not asked yet: asks once, then uses the position', () async {
    plugin.permission = LocationPermission.denied;
    expect(await location.here(), isNotNull);
    expect(plugin.requested, 1);
  });

  test('denied when asked: null', () async {
    plugin
      ..permission = LocationPermission.denied
      ..afterRequest = LocationPermission.denied;
    expect(await location.here(), isNull);
  });

  test('denied forever: null without asking', () async {
    plugin.permission = LocationPermission.deniedForever;
    expect(await location.here(), isNull);
    expect(plugin.requested, 0);
  });

  test('location turned off: null', () async {
    plugin.serviceOn = false;
    expect(await location.here(), isNull);
  });

  test('too slow: the last known position instead', () async {
    plugin
      ..currentError = TimeoutException('no fix')
      ..last = at(30.0366, 31.2317);
    expect(await location.here(), (lat: 30.0366, lng: 31.2317));
  });

  test('too slow and no last position: null, never throws', () async {
    plugin.currentError = TimeoutException('no fix');
    expect(await location.here(), isNull);
  });

  test('a plugin error is null, never thrown', () async {
    plugin.currentError = const LocationServiceDisabledException();
    expect(await location.here(), isNull);
  });
}

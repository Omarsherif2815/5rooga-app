import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// A point on the map, in degrees.
typedef LatLng = ({double lat, double lng});

/// Where the phone is, for "Near me" on Explore and for a manager setting
/// where their venue is.
///
/// It asks for permission only when [here] is called (the user tapped
/// "Near me" or "Set location here"), never at app start. It asks for a
/// precise position: Android's approximate location is blurred to about
/// 2 km, which puts a venue in the wrong place and makes distances wrong.
/// If the user only allows approximate location, that is used.
class LocationService {
  const LocationService();

  /// The phone's position, or null when location is off, permission is
  /// denied, or no position could be found. Never throws.
  ///
  /// Follows the geolocator docs: is location on → may we use it (ask if
  /// not yet) → the current position, waiting at most 10 seconds. If that
  /// fails, the last position the phone knew.
  Future<LatLng?> here() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return null;
      }
      try {
        final now = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        return (lat: now.latitude, lng: now.longitude);
      } on Exception catch (e) {
        // Too slow (TimeoutException) or no fix: the last known position
        // is better than nothing.
        debugPrint('No current position ($e); trying the last known one');
        final last = await Geolocator.getLastKnownPosition();
        return last == null ? null : (lat: last.latitude, lng: last.longitude);
      }
    } on Exception catch (e) {
      debugPrint('Could not get the location: $e');
      return null;
    }
  }
}

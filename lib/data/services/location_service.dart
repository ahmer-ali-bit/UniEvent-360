import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/errors/app_exception.dart';

/// Where location stands right now.
enum LocationAccess { granted, serviceOff, denied, deniedForever }

/// Device GPS with friendly errors (free — no paid Maps API). Used by
/// Live Chat "Share location" and the maps module (M04). Works on
/// Android, iOS and web (the browser asks).
class LocationService {
  const LocationService();

  /// Current state. [request] = show the system permission dialog if
  /// it was never answered (never call with true in the background).
  Future<LocationAccess> access({bool request = false}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocationAccess.serviceOff;
      }
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied && request) {
        p = await Geolocator.requestPermission();
      }
      return switch (p) {
        LocationPermission.always ||
        LocationPermission.whileInUse => LocationAccess.granted,
        LocationPermission.deniedForever => LocationAccess.deniedForever,
        _ => LocationAccess.denied,
      };
    } catch (_) {
      return LocationAccess.denied;
    }
  }

  /// Quiet fix (null on failure). Call only after [access] is granted.
  Future<LatLng?> position() async {
    final p = await _fix();
    return p == null ? null : LatLng(p.latitude, p.longitude);
  }

  /// Live position while navigating (every ~5 m). Errors are skipped.
  Stream<LatLng> watch() => Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 5,
    ),
  ).map((p) => LatLng(p.latitude, p.longitude)).handleError((Object _) {});

  /// Asks for permission if needed, then returns (latitude, longitude).
  Future<(double, double)> currentLatLng() async {
    switch (await access(request: true)) {
      case LocationAccess.serviceOff:
        throw const AppException(
          'location-off',
          'Location is turned off. Please turn it on and try again.',
        );
      case LocationAccess.denied:
        throw const AppException(
          'location-denied',
          'Location permission is needed to share where you are.',
        );
      case LocationAccess.deniedForever:
        throw const AppException(
          'location-denied-forever',
          'Location is blocked for UniEvent 360. Allow it in Settings.',
        );
      case LocationAccess.granted:
        break;
    }
    final pos = await _fix();
    if (pos == null) {
      throw const AppException(
        'location-timeout',
        'Could not get your location. Move near a window and try again.',
      );
    }
    return (pos.latitude, pos.longitude);
  }

  /// High accuracy (15 s), else the last known position (indoors).
  Future<Position?> _fix() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      try {
        return await Geolocator.getLastKnownPosition(); // not on web
      } catch (_) {
        return null;
      }
    }
  }

  /// Opens the phone's app settings (after "denied forever").
  Future<bool> openSettings() => Geolocator.openAppSettings();

  /// Opens the system Location (GPS) switch.
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

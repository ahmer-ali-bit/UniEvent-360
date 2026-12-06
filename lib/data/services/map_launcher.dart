import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/maps/logic/map_logic.dart';

/// Opens directions in the Google Maps / Apple Maps app (browser
/// fallback) and phone calls. Free — no Directions API.
class MapLauncher {
  const MapLauncher();

  static bool get _ios =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> openDirections(LatLng to) async {
    for (final uri in MapLinks.directionCandidates(to, ios: _ios)) {
      try {
        // Custom schemes (comgooglemaps://) only if the app is installed.
        if (uri.scheme != 'https' && !await canLaunchUrl(uri)) continue;
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  Future<bool> call(String phone) => _open(MapLinks.tel(phone));

  Future<bool> openUrl(Uri uri) => _open(uri);

  Future<bool> _open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/pref_keys.dart';
import '../core/errors/app_exception.dart';
import '../core/utils/debouncer.dart';
import '../data/services/geocoding_service.dart';
import '../data/services/location_service.dart';
import '../features/maps/logic/map_logic.dart';

/// Result of the map picker (M27 "Add Venue", M18 "Other place").
class PickedLocation {
  const PickedLocation({
    required this.point,
    this.address = '',
    this.name = '',
  });

  final LatLng point;
  final String address;

  /// Place name of the chosen place ('' after moving the pin).
  final String name;
}

/// M04 — state of the Map Picker: pin, address, nearby places, search,
/// recent places.
class MapPickerProvider extends ChangeNotifier {
  MapPickerProvider({
    required GeocodingService geocoding,
    required SharedPreferences prefs,
    this._location = const LocationService(),
    PickedLocation? initial,
  }) : _geo = geocoding,
       _prefs = prefs,
       _center = initial?.point ?? MapDefaults.iubCampus,
       _address = (initial?.address.isEmpty ?? true) ? null : initial?.address,
       _name = initial?.name ?? '',
       _style = MapStyle.parse(prefs.getString(PrefKeys.mapStyle)),
       _recent = _readRecent(prefs);

  static const int maxRecent = 5;

  final GeocodingService _geo;
  final SharedPreferences _prefs;
  final LocationService _location;
  final Debouncer _idle = Debouncer(
    duration: const Duration(milliseconds: 500),
  );

  LatLng _center;
  String? _address;
  String _name;
  bool _resolving = false;
  bool _moving = false;
  bool _keepAddress = false;
  List<PlaceResult> _nearby = const [];
  bool _loadingNearby = false;
  String _query = '';
  List<PlaceResult> _results = const [];
  bool _searching = false;
  String? _searchError;
  MapStyle _style;
  List<PlaceResult> _recent;
  bool _disposed = false;

  LatLng get center => _center;
  String? get address => _address;
  String get name => _name;
  bool get resolving => _resolving;

  /// True while the map is being dragged (pin lifts up).
  bool get moving => _moving;
  List<PlaceResult> get nearby => _nearby;
  bool get loadingNearby => _loadingNearby;
  List<PlaceResult> get results => _results;
  bool get searching => _searching;
  String? get searchError => _searchError;
  String get query => _query;
  MapStyle get style => _style;
  List<PlaceResult> get recent => _recent;

  PickedLocation get result =>
      PickedLocation(point: _center, address: _address ?? '', name: _name);

  /// Starting address (if none was given) + places around the pin.
  void start() {
    if (_address == null) _resolve(_center);
    _loadNearby(_center);
  }

  /// Map is moving (every frame). 500 ms after it stops → address.
  void onMove(LatLng c) {
    _center = c;
    if (!_moving) {
      _moving = true;
      _notify();
    }
    _idle.run(() {
      _moving = false;
      _notify();
      if (_keepAddress) {
        _keepAddress = false; // flew to a chosen place: keep its name
      } else {
        _name = '';
        _resolve(_center);
      }
      _loadNearby(_center);
    });
  }

  Future<void> _resolve(LatLng p) async {
    _resolving = true;
    _notify();
    final a = await _geo.reverse(p);
    if (_disposed || p != _center) return; // moved again meanwhile
    _address = a;
    _resolving = false;
    _notify();
  }

  Future<void> _loadNearby(LatLng p) async {
    _loadingNearby = true;
    _notify();
    final list = await _geo.nearby(p);
    if (_disposed || p != _center) return;
    _nearby = list;
    _loadingNearby = false;
    _notify();
  }

  Future<void> search(String q) async {
    _query = q;
    if (q.trim().length < GeocodingService.minQueryLength) {
      _results = const [];
      _searchError = null;
      _searching = false;
      _notify();
      return;
    }
    if (GeoParse.coordinates(q) case final point?) {
      _results = [
        PlaceResult(
          name: 'Dropped pin',
          address: GeoParse.format(point),
          point: point,
          kind: PlaceKind.coordinates,
        ),
      ];
      _searchError = null;
      _searching = false;
      _notify();
      return;
    }
    _searching = true;
    _notify();
    try {
      final r = await _geo.search(q, near: _center);
      if (q != _query) return;
      _results = r;
      _searchError = null;
    } on AppException catch (e) {
      if (q != _query) return;
      _results = const [];
      _searchError = e.message;
    }
    _searching = false;
    _notify();
  }

  /// A place was tapped (search, nearby, recent) → pin moves there.
  void select(PlaceResult r) {
    _idle.cancel();
    _moving = false;
    _keepAddress = true;
    _center = r.point;
    final coords = r.kind == PlaceKind.coordinates;
    _name = coords ? '' : r.name;
    _address = r.address.isEmpty ? r.name : r.address;
    _resolving = false;
    clearSearch();
    if (coords) _resolve(r.point);
  }

  void clearSearch() {
    _query = '';
    _results = const [];
    _searchError = null;
    _searching = false;
    _notify();
  }

  /// Final result; also saved to the recent places list.
  PickedLocation confirm() {
    final place = PlaceResult(
      name: _name.isNotEmpty
          ? _name
          : (_address?.split(',').first.trim() ?? 'Pinned location'),
      address: _address ?? GeoParse.format(_center),
      point: _center,
      kind: _name.isNotEmpty ? _kindOf(_name) : PlaceKind.other,
    );
    _recent = [
      place,
      ..._recent.where((r) => !r.sameAs(place)),
    ].take(maxRecent).toList();
    _prefs.setString(
      PrefKeys.mapRecentPlaces,
      jsonEncode([for (final r in _recent) r.toJson()]),
    );
    return result;
  }

  PlaceKind _kindOf(String name) =>
      [
        ..._nearby,
        ...CampusPlaces.all,
      ].where((r) => r.name == name).firstOrNull?.kind ??
      PlaceKind.other;

  Future<void> clearRecent() async {
    _recent = const [];
    _notify();
    await _prefs.remove(PrefKeys.mapRecentPlaces);
  }

  static List<PlaceResult> _readRecent(SharedPreferences prefs) {
    try {
      final raw = jsonDecode(prefs.getString(PrefKeys.mapRecentPlaces) ?? '[]');
      if (raw is! List) return const [];
      return [for (final j in raw) ?PlaceResult.fromJson(j)];
    } catch (_) {
      return const [];
    }
  }

  /// My location (asks permission) or the reason it failed.
  Future<(LatLng?, LocationAccess)> myLocation() async {
    final a = await _location.access(request: true);
    if (a != LocationAccess.granted) return (null, a);
    return (await _location.position(), a);
  }

  Future<bool> openSettingsFor(LocationAccess a) =>
      a == LocationAccess.serviceOff
      ? _location.openLocationSettings()
      : _location.openSettings();

  Future<void> toggleStyle() async {
    _style = _style.toggled;
    _notify();
    await _prefs.setString(PrefKeys.mapStyle, _style.name);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _idle.dispose();
    super.dispose();
  }
}

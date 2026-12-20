import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/pref_keys.dart';
import '../data/models/venue_model.dart';
import '../data/repositories/venue_repository.dart';
import '../data/services/location_service.dart';
import '../data/services/nav_assist.dart';
import '../data/services/route_service.dart';
import '../features/maps/logic/map_logic.dart';
import '../features/maps/logic/route_logic.dart';

/// M04 — one Venue Map screen: venue, my location, routes for every
/// travel mode and the live turn-by-turn navigation session (spoken
/// guidance + screen kept on via [NavAssist]).
class VenueMapProvider extends ChangeNotifier {
  VenueMapProvider({
    required this.venueId,
    required VenueRepository repository,
    required this._routes,
    required SharedPreferences prefs,
    this._location = const LocationService(),
    this._assist,
    this._source,
    DateTime Function()? clock,
  }) : _repo = repository,
       _prefs = prefs,
       _now = clock ?? DateTime.now,
       _style = MapStyle.parse(prefs.getString(PrefKeys.mapStyle)),
       _voiceOn = prefs.getBool(PrefKeys.navVoice) ?? true;

  /// Cycle / walk routes are only offered below this distance.
  static const double activeModesMaxKm = 30;

  final String venueId;
  final VenueRepository _repo;
  final RouteService _routes;
  final SharedPreferences _prefs;
  final LocationService _location;
  final NavAssist? _assist;

  /// Loads the place instead of `venues/{venueId}` (an event's own pin).
  final Future<VenueModel?> Function()? _source;
  final DateTime Function() _now;

  VenueModel? _venue;
  bool _loading = true;
  Object? _error;
  LocationAccess? _access;
  LatLng? _me;
  bool _locating = false;
  MapStyle _style;
  bool _disposed = false;

  TravelMode _mode = TravelMode.car;
  final Map<TravelMode, RoutePlan> _plans = {};
  final Set<TravelMode> _routing = {};

  bool _navigating = false;
  NavProgress? _progress;
  bool _rerouting = false;
  DateTime? _lastReroute;
  StreamSubscription<LatLng>? _watch;
  Timer? _sim;
  bool _voiceOn;
  int _spokenStep = -1;
  CueStage _spokenStage = CueStage.none;

  VenueModel? get venue => _venue;
  bool get loading => _loading;
  Object? get error => _error;
  bool get notFound => !_loading && _error == null && _venue == null;

  /// Null until checked.
  LocationAccess? get access => _access;
  LatLng? get me => _me;
  bool get locating => _locating;
  MapStyle get style => _style;

  /// Null when the venue has no coordinates (address only).
  LatLng? get venuePoint {
    final v = _venue;
    return v == null || !v.hasLocation ? null : LatLng(v.lat, v.lng);
  }

  TravelMode get mode => _mode;
  RoutePlan? get route => _plans[_mode];
  RoutePlan? planFor(TravelMode m) => _plans[m];
  bool isRouting(TravelMode m) => _routing.contains(m);

  /// Cycle/walk make no sense for far venues.
  bool modeAvailable(TravelMode m) {
    final me = _me, to = venuePoint;
    if (m == TravelMode.car || me == null || to == null) return true;
    return GeoMath.haversineKm(me, to) <= activeModesMaxKm;
  }

  /// Distance + time for [mode] (offline estimate until the route loads).
  TravelEstimate? estimateFor(TravelMode m) {
    final plan = _plans[m];
    if (plan != null) return plan.estimate;
    final me = _me, to = venuePoint;
    if (me == null || to == null) return null;
    return TravelEstimate.fallback(me, to, kmh: m.fallbackKmh);
  }

  TravelEstimate? get estimate => estimateFor(_mode);

  /// Driving time for the Leave Now banner.
  Duration? get driveEta => estimateFor(TravelMode.car)?.duration;

  bool get navigating => _navigating;
  NavProgress? get progress => _progress;
  bool get rerouting => _rerouting;
  bool get arrived => _navigating && (_progress?.arrived ?? false);
  bool get simulating => _sim != null;
  bool get voiceOn => _voiceOn;
  bool get canNavigate => !_navigating && _me != null && route != null;

  /// Next maneuver while navigating.
  RouteStep? get currentStep {
    final plan = route, p = _progress;
    if (plan == null || p == null || plan.steps.isEmpty) return null;
    return plan.steps[math.min(p.stepIndex, plan.steps.length - 1)];
  }

  /// The maneuver after [currentStep] (for "Then …").
  RouteStep? get thenStep {
    final plan = route, p = _progress;
    if (plan == null || p == null) return null;
    final i = p.stepIndex + 1;
    return i < plan.steps.length ? plan.steps[i] : null;
  }

  /// Clock time of arrival.
  DateTime? get arrivalAt {
    final p = _progress;
    final left = p?.remaining ?? route?.duration;
    return left == null ? null : _now().add(left);
  }

  Future<void> load() async {
    _loading = true;
    _error = null;
    _notify();
    try {
      _venue = await (_source?.call() ?? _repo.fetch(venueId));
    } catch (e) {
      _error = e;
    }
    _loading = false;
    _notify();
    if (venuePoint != null) await locate(request: true);
  }

  /// Location → routes. [request] shows the permission dialog.
  Future<void> locate({bool request = false}) async {
    final to = venuePoint;
    if (to == null || _locating) return;
    _locating = true;
    _notify();
    LatLng? fix;
    try {
      _access = await _location.access(request: request);
      if (_access == LocationAccess.granted) fix = await _location.position();
      if (fix != null && !_navigating) _me = fix;
    } finally {
      _locating = false;
      _notify();
    }
    if (fix != null && !_navigating) await _loadRoutes(fix, to);
  }

  /// Selected mode first, then the others in the background.
  Future<void> _loadRoutes(LatLng from, LatLng to) async {
    final order = [_mode, ...TravelMode.values.where((m) => m != _mode)];
    for (final m in order) {
      if (!modeAvailable(m)) continue;
      await _fetch(m, from, to);
    }
  }

  Future<void> _fetch(TravelMode m, LatLng from, LatLng to) async {
    if (_routing.contains(m)) return;
    _routing.add(m);
    _notify();
    final plan = await _routes.route(from, to, m);
    _routing.remove(m);
    if (plan != null && !(_navigating && m == _mode)) _plans[m] = plan;
    _notify();
  }

  void setMode(TravelMode m) {
    if (_navigating || m == _mode || !modeAvailable(m)) return;
    _mode = m;
    _notify();
    final me = _me, to = venuePoint;
    if (me != null && to != null && !_plans.containsKey(m)) {
      unawaited(_fetch(m, me, to));
    }
  }

  // ───────────────────────── Navigation ─────────────────────────

  void startNavigation() {
    final me = _me;
    if (!canNavigate || me == null) return;
    _navigating = true;
    _progress = null;
    _lastReroute = null;
    unawaited(_assist?.begin());
    _update(me);
    final step = currentStep, p = _progress;
    if (step != null && p != null && !p.arrived) {
      _spokenStep = p.stepIndex;
      _spokenStage = NavVoiceLogic.stageFor(p.toStepM, _mode);
      _say(NavVoiceLogic.start(step, p.toStepM));
    }
    _watch = _location.watch().listen(_update);
    _notify();
  }

  void stopNavigation() {
    _stopTracking();
    unawaited(_assist?.end());
    _navigating = false;
    _progress = null;
    _rerouting = false;
    _spokenStep = -1;
    _spokenStage = CueStage.none;
    _notify();
  }

  Future<void> toggleVoice() async {
    _voiceOn = !_voiceOn;
    if (!_voiceOn) unawaited(_assist?.silence());
    _notify();
    await _prefs.setBool(PrefKeys.navVoice, _voiceOn);
  }

  void _say(String text) {
    if (_voiceOn) unawaited(_assist?.say(text));
  }

  /// "In 400 meters, turn left…" then "Turn left…" — once each per step.
  void _speakFor(NavProgress p) {
    final step = currentStep;
    if (step == null) return;
    if (p.stepIndex != _spokenStep) {
      _spokenStep = p.stepIndex;
      _spokenStage = CueStage.none;
    }
    final stage = NavVoiceLogic.stageFor(p.toStepM, _mode);
    if (stage.index <= _spokenStage.index) return;
    _spokenStage = stage;
    _say(
      stage == CueStage.now
          ? NavVoiceLogic.now(step)
          : NavVoiceLogic.ahead(step, p.toStepM),
    );
  }

  void _update(LatLng me) {
    final plan = route;
    if (!_navigating || plan == null) return;
    _me = me;
    final p = NavLogic.progress(plan, me, fromSegment: _progress?.segment ?? 0);
    final wasArrived = _progress?.arrived ?? false;
    _progress = p;
    if (p.arrived) {
      _stopTracking();
      if (!wasArrived) _say(NavVoiceLogic.arrived(_venue?.name ?? 'the venue'));
    } else if (p.offRoute) {
      unawaited(_reroute(me));
    } else if (_spokenStep >= 0) {
      // (-1 = the start announcement has not been made yet)
      _speakFor(p);
    }
    _notify();
  }

  /// Wrong turn → new route from here (rate-limited).
  Future<void> _reroute(LatLng me) async {
    final to = venuePoint;
    final last = _lastReroute;
    if (to == null ||
        _rerouting ||
        (last != null && _now().difference(last) < NavLogic.rerouteCooldown)) {
      return;
    }
    _rerouting = true;
    _lastReroute = _now();
    _say(NavVoiceLogic.rerouting);
    _notify();
    final plan = await _routes.route(me, to, _mode);
    _rerouting = false;
    if (plan != null && _navigating) {
      _plans[_mode] = plan;
      final p = NavLogic.progress(plan, _me ?? me);
      _progress = p;
      _spokenStep = -1; // new route → fresh cues
      _speakFor(p);
    }
    _notify();
  }

  void _stopTracking() {
    unawaited(_watch?.cancel());
    _watch = null;
    _sim?.cancel();
    _sim = null;
  }

  /// DEBUG: drives along the route at 10× speed (simulators can't move).
  void debugSimulate() {
    final plan = route;
    if (!kDebugMode || !_navigating || plan == null || _sim != null) return;
    unawaited(_watch?.cancel());
    _watch = null;
    var at = _progress?.travelledM ?? 0;
    final perTick =
        plan.lengthM / math.max(1, plan.duration.inSeconds) * 10 * 0.5;
    _sim = Timer.periodic(const Duration(milliseconds: 500), (_) {
      at += perTick;
      _update((route ?? plan).pointAt(at));
    });
    _notify();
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
    _stopTracking();
    if (_navigating) unawaited(_assist?.end());
    super.dispose();
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/pref_keys.dart';
import '../core/utils/logger.dart';
import '../data/models/upcoming_trip.dart';
import '../data/repositories/venue_repository.dart';
import '../data/services/eta_service.dart';
import '../data/services/local_notification_service.dart';
import '../data/services/location_service.dart';
import '../data/services/reminder_log.dart';
import '../features/maps/logic/map_logic.dart';
import '../features/notifications/logic/notification_logic.dart';
import 'auth_provider.dart';

/// M04 — Leave Now (FR040), free and without background services:
/// whenever the app opens or comes back, the ETA from the current
/// location to each event of the next 24 h is recalculated and a
/// local "Leave now!" notification is (re)scheduled at
/// `start − ETA − 10 min`. Already late → it pops up once right away.
/// Upcoming tickets are cached on the device by M07/M08.
class LeaveNowProvider extends ChangeNotifier {
  LeaveNowProvider({
    required this._auth,
    required this._prefs,
    required this._eta,
    this._location = const LocationService(),
    LocalNotificationService? local,
    DateTime Function()? clock,
  }) : _local = local ?? LocalNotificationService.instance,
       _now = clock ?? DateTime.now,
       _log = ReminderLog(_prefs) {
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(reschedule()));
    _auth.addListener(_syncUser);
    _syncUser();
  }

  static const int maxTrips = 20;

  /// A trip "is at" a venue when its pin is this close.
  static const double sameVenueKm = 0.15;

  final AuthProvider _auth;
  final SharedPreferences _prefs;
  final EtaService _eta;
  final LocationService _location;
  final LocalNotificationService _local;
  final DateTime Function() _now;
  final ReminderLog _log;
  late final AppLifecycleListener _lifecycle;

  String? _uid;
  bool? _enabled;
  Future<void> _queue = Future.value();
  bool _disposed = false;

  /// Upcoming trips (future only, soonest first).
  List<UpcomingTrip> get trips {
    final raw = _prefs.getString(PrefKeys.leaveNowTrips);
    if (raw == null) return const [];
    try {
      final now = _now();
      return (jsonDecode(raw) as List)
          .whereType<Map<String, dynamic>>()
          .map(UpcomingTrip.fromJson)
          .where((t) => t.startAt.isAfter(now))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  /// The soonest trip for [eventId], else one at [venue].
  UpcomingTrip? tripFor({String? eventId, LatLng? venue}) {
    for (final t in trips) {
      if (eventId != null && t.eventId == eventId) return t;
    }
    if (venue == null) return null;
    for (final t in trips) {
      if (t.hasLocation && GeoMath.haversineKm(t.venue, venue) <= sameVenueKm) {
        return t;
      }
    }
    return null;
  }

  bool get _leaveNowOn => _auth.user?.notificationPrefs.leaveNow ?? true;

  void _syncUser() {
    final uid = _auth.isAuthenticated ? _auth.user?.uid : null;
    if (uid != _uid) {
      final signedOut = _uid != null && uid == null;
      _uid = uid;
      _enabled = _leaveNowOn;
      if (signedOut) {
        unawaited(_prefs.remove(PrefKeys.leaveNowTrips));
        unawaited(_prefs.remove(PrefKeys.leaveNowAlerted));
      }
      if (uid != null) unawaited(reschedule());
      _notify();
      return;
    }
    if (uid != null && _enabled != _leaveNowOn) {
      _enabled = _leaveNowOn;
      unawaited(reschedule()); // Settings switch changed
    }
  }

  /// Saves the user's upcoming confirmed tickets (called by M07/M08).
  Future<void> cacheUpcomingTickets(List<UpcomingTrip> list) async {
    final now = _now();
    final keep = list.where((t) => t.startAt.isAfter(now)).toList()
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
    await _prefs.setString(
      PrefKeys.leaveNowTrips,
      jsonEncode([for (final t in keep.take(maxTrips)) t.toJson()]),
    );
    _notify();
    await reschedule();
  }

  /// M22 — a postponed event moves its trip ([patch] = new time / venue);
  /// a cancelled one (null) drops it.
  Future<void> moveTrip(String eventId, Map<String, Object?>? patch) async {
    final list = trips;
    if (!list.any((t) => t.eventId == eventId)) return;
    await cacheUpcomingTickets([
      for (final t in list)
        if (t.eventId != eventId)
          t
        else if (patch != null)
          UpcomingTrip.fromJson({...t.toJson(), ...patch}),
    ]);
  }

  /// Recomputes every alert. Runs one after another (never overlap).
  Future<void> reschedule() => _queue = _queue
      .then((_) => _reschedule())
      .catchError((Object e) => AppLogger.w('Leave-now plan failed: $e'));

  Future<void> _reschedule() async {
    if (_uid == null) return;
    final now = _now();
    final soon = trips
        .where(
          (t) =>
              t.hasLocation &&
              t.startAt.difference(now) <= LeaveNowLogic.planningHorizon,
        )
        .toList();
    if (!_leaveNowOn) {
      for (final t in trips) {
        await _cancel(t.eventId);
      }
      return;
    }
    if (soon.isEmpty) return;
    // Never asks for permission here (may run right after app start).
    if (await _location.access() != LocationAccess.granted) return;
    final origin = await _location.position();
    if (origin == null) return;
    final alerted = _alerted();
    for (final t in soon) {
      final est = await _eta.estimate(origin, t.venue);
      await _plan(t, est, now, alerted);
    }
    await _saveAlerted(alerted, soon);
  }

  static int idFor(String eventId) =>
      NotificationLogic.stableId('$eventId|leave');

  Future<void> _plan(
    UpcomingTrip t,
    TravelEstimate est,
    DateTime now,
    Set<String> alerted,
  ) async {
    final id = idFor(t.eventId);
    // A scheduled alert that already fired counts as shown.
    if (_log.delivered(now).any((e) => e.id == id)) alerted.add(t.eventId);
    if (alerted.contains(t.eventId)) return;
    if (est.duration > LeaveNowLogic.maxTravel) {
      await _cancel(t.eventId); // out of town
      return;
    }
    final draft = NotificationFactory.leaveNow(
      eventTitle: t.title,
      eventId: t.eventId,
      travelMinutes: est.minutes,
    );
    final at = LeaveNowLogic.leaveAt(t.startAt, est.duration);
    ReminderEntry entry(DateTime when) => ReminderEntry(
      id: id,
      eventId: t.eventId,
      type: draft.type,
      title: draft.title,
      body: draft.body,
      route: draft.route,
      at: when,
    );
    if (at.isAfter(now)) {
      final ok = await _local.schedule(
        id: id,
        title: draft.title,
        body: draft.body,
        at: at,
        channel: NotificationChannelKind.leaveNow,
        payload: draft.route,
      );
      if (ok) await _log.put(entry(at));
      return;
    }
    if (!LeaveNowLogic.shouldAlert(
      now: now,
      startAt: t.startAt,
      eta: est.duration,
      alreadyAlerted: false,
    )) {
      return;
    }
    await _local.show(
      id: id,
      title: draft.title,
      body: draft.body,
      channel: NotificationChannelKind.leaveNow,
      payload: draft.route,
    );
    await _log.put(entry(now));
    alerted.add(t.eventId);
  }

  Future<void> _cancel(String eventId) async {
    final id = idFor(eventId);
    final now = _now();
    await _local.cancel(id);
    if (_log.all().any((e) => e.id == id && e.at.isAfter(now))) {
      await _log.remove(id);
    }
  }

  Set<String> _alerted() =>
      (_prefs.getStringList(PrefKeys.leaveNowAlerted) ?? const []).toSet();

  /// Keeps only ids of trips that still matter.
  Future<void> _saveAlerted(Set<String> ids, List<UpcomingTrip> soon) {
    final live = {for (final t in soon) t.eventId};
    return _prefs.setStringList(
      PrefKeys.leaveNowAlerted,
      ids.where(live.contains).toList(),
    );
  }

  // ───────────────────────── Debug tools ─────────────────────────

  static const String debugEventId = 'demo-event';

  UpcomingTrip _debugTrip(DateTime startAt) => UpcomingTrip(
    eventId: debugEventId,
    title: 'AI Workshop',
    startAt: startAt,
    venueLat: DemoVenues.auditorium.lat,
    venueLng: DemoVenues.auditorium.lng,
    venueName: DemoVenues.auditorium.name,
  );

  Future<void> _replaceDebugTrip(UpcomingTrip trip) async {
    final alerted = _alerted()..remove(debugEventId);
    await _prefs.setStringList(PrefKeys.leaveNowAlerted, alerted.toList());
    await cacheUpcomingTickets([
      ...trips.where((t) => t.eventId != debugEventId),
      trip,
    ]);
  }

  /// Debug: a ticket at the demo venue starting in 1 hour (banner).
  Future<void> debugAddTestTrip() =>
      _replaceDebugTrip(_debugTrip(_now().add(const Duration(hours: 1))));

  /// Debug: a ticket timed so the leave-now alert fires in ~1 minute.
  /// Returns a message for a toast.
  Future<String> debugLeaveNowIn1Min() async {
    final access = await _location.access(request: true);
    if (access != LocationAccess.granted) {
      return 'Allow location first (Settings → UniEvent 360 → Location).';
    }
    final origin = await _location.position();
    if (origin == null) return 'Could not get your location.';
    final est = await _eta.estimate(origin, _debugTrip(_now()).venue);
    if (est.duration > LeaveNowLogic.maxTravel) {
      return 'You are ${MapFormat.duration(est.duration)} away — set a '
          'Bahawalpur location (Simulator: Features → Location).';
    }
    final start = _now().add(
      est.duration + LeaveNowLogic.buffer + const Duration(minutes: 1),
    );
    await _replaceDebugTrip(_debugTrip(start));
    return 'Leave-now alert in ~1 min (travel ~${est.minutes} min). '
        'Close the app to test.';
  }

  // ───────────────────────── Lifecycle ─────────────────────────

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_syncUser);
    _lifecycle.dispose();
    super.dispose();
  }
}

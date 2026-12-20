import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../core/utils/date_utils.dart';
import '../data/models/event_model.dart';
import '../data/models/venue_model.dart';
import '../data/models/venue_slot.dart';
import '../data/repositories/event_repository.dart';
import '../data/repositories/lifecycle_repository.dart';
import '../data/repositories/venue_repository.dart';
import '../features/lifecycle/logic/lifecycle_logic.dart';
import 'auth_provider.dart';
import 'event_form_provider.dart' show ClashStatus;

/// M22 — Postpone Event (`/o/event/:id/postpone`): new date, time slot
/// and venue with the live anti-clash check, then a re-approval request.
class PostponeProvider extends ChangeNotifier {
  PostponeProvider({
    required this._auth,
    required this._events,
    required this._venues,
    required this._repository,
    required this.eventId,
    EventModel? initial,
    DateTime Function()? clock,
    this.clashDelay = const Duration(milliseconds: 500),
  }) : _event = initial,
       _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final EventRepository _events;
  final VenueRepository _venues;
  final LifecycleRepository? _repository;
  final String eventId;
  final DateTime Function() _clock;
  final Duration clashDelay;

  EventModel? _event;
  List<VenueModel> _venueList = const [];
  bool _loaded = false;
  AppException? _error;
  DateTime _day = DateTime(2000);
  int _startMin = 0;
  int _endMin = 0;
  int _extraDays = 0;
  String _venueId = '';
  String _reason = '';
  bool _touched = false;
  bool _saving = false;
  ClashStatus _clash = ClashStatus.idle;
  VenueSlot? _clashSlot;
  Timer? _clashTimer;
  int _clashToken = 0;
  bool _disposed = false;

  EventModel? get event => _event;
  List<VenueModel> get venues => _venueList;
  bool get loaded => _loaded;
  AppException? get error => _error;
  bool get saving => _saving;
  bool get touched => _touched;
  ClashStatus get clash => _clash;
  VenueSlot? get clashSlot => _clashSlot;
  String get reason => _reason;
  String get venueId => _venueId;
  DateTime get now => _clock();

  /// The chosen PKT calendar day (date part only).
  DateTime get day => _day;
  int get startMinutes => _startMin;
  int get endMinutes => _endMin;

  (DateTime, DateTime) get _slot =>
      LifecycleLogic.slot(_day, _startMin, _endMin, extraDays: _extraDays);
  DateTime get start => _slot.$1;
  DateTime get end => _slot.$2;

  /// The chosen campus venue (null = the event's own custom place).
  VenueModel? get venue {
    for (final v in _venueList) {
      if (v.id == _venueId) return v;
    }
    return null;
  }

  String get venueName => venue?.name ?? _event?.venueName ?? '';

  /// Why the event can't be changed now (null = it can).
  String? get block {
    final e = _event;
    return e == null ? null : LifecycleLogic.requestBlock(e, _clock());
  }

  bool get changed {
    final e = _event;
    return e != null &&
        !LifecycleLogic.isSame(
          event: e,
          start: start,
          end: end,
          venueId: _venueId,
        );
  }

  String? get scheduleError {
    final e = _event;
    if (e == null) return null;
    return LifecycleLogic.scheduleError(
      event: e,
      start: start,
      end: end,
      venueId: _venueId,
      now: _clock(),
    );
  }

  String? get capacityError {
    final e = _event;
    final v = venue;
    if (e == null || v == null) return null;
    return LifecycleLogic.capacityError(
      capacity: v.capacity,
      venueName: v.name,
      seats: e.totalCapacity,
    );
  }

  String? get reasonError => LifecycleLogic.reasonError(_reason);

  bool get canSubmit =>
      _event != null &&
      _repository != null &&
      block == null &&
      scheduleError == null &&
      capacityError == null &&
      reasonError == null &&
      _clash != ClashStatus.clash &&
      _clash != ClashStatus.checking &&
      !_saving;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// The event (own events only) + bookable venues, then the form starts
  /// from the current schedule.
  Future<void> load() async {
    _loaded = false;
    _error = null;
    _notify();
    try {
      final r = await Future.wait<Object?>([
        _events.fetch(eventId),
        _venues.fetchAll(),
      ]);
      final e = r[0] as EventModel?;
      _event = e != null && e.organizerId == _auth.user?.uid ? e : null;
      _venueList = [
        for (final v in r[1] as List<VenueModel>)
          if (v.isBookable || v.id == e?.venueId) v,
      ];
      if (_event case final ev?) _fill(ev);
    } catch (err, st) {
      _error = ErrorMapper.map(err, st);
    } finally {
      _loaded = true;
      _notify();
    }
  }

  void _fill(EventModel e) {
    final p = DateUtilsX.toPkt(e.startAt);
    _day = DateTime(p.year, p.month, p.day);
    _startMin = LifecycleLogic.minutesOf(e.startAt);
    _endMin = LifecycleLogic.minutesOf(e.endAt);
    final span = LifecycleLogic.daySpan(e.startAt, e.endAt);
    _extraDays = span > 0 && _endMin <= _startMin ? span - 1 : span;
    _venueId = e.venueId;
    _checkClash();
  }

  void setDay(DateTime day) {
    _day = DateTime(day.year, day.month, day.day);
    _changed();
  }

  void setTimes(int startMinutes, int endMinutes) {
    _startMin = startMinutes;
    _endMin = endMinutes;
    _changed();
  }

  void setVenue(String id) {
    if (id == _venueId) return;
    _venueId = id;
    _changed();
  }

  void setReason(String v) {
    _reason = v;
    _notify();
  }

  void _changed() {
    _touched = true;
    _checkClash();
    _notify();
  }

  /// Live check against the venue's day docs (the real lock happens when
  /// the admin approves). Custom places have no schedule.
  void _checkClash() {
    _clashTimer?.cancel();
    final token = ++_clashToken;
    final e = _event;
    if (e == null || _venueId.isEmpty || scheduleError != null) {
      _clash = ClashStatus.idle;
      _clashSlot = null;
      return;
    }
    _clash = ClashStatus.checking;
    final id = _venueId, s = start, en = end;
    _clashTimer = Timer(clashDelay, () async {
      VenueSlot? slot;
      var status = ClashStatus.free;
      try {
        slot = await _events.findClash(
          venueId: id,
          start: s,
          end: en,
          eventId: e.id,
        );
        if (slot != null) status = ClashStatus.clash;
      } catch (_) {
        status = ClashStatus.failed;
      }
      if (token != _clashToken || _disposed) return;
      _clash = status;
      _clashSlot = slot;
      _notify();
    });
  }

  /// Sends the request. True when sent.
  Future<bool> submit() async {
    _touched = true;
    final e = _event;
    final repo = _repository;
    final user = _auth.user;
    if (!canSubmit || e == null || repo == null || user == null) {
      _notify();
      return false;
    }
    _saving = true;
    _notify();
    try {
      _event = await repo.requestPostpone(
        actor: user,
        event: e,
        start: start,
        end: end,
        venueId: _venueId,
        venueName: venueName,
        reason: _reason,
      );
      return true;
    } catch (err, st) {
      throw ErrorMapper.map(err, st);
    } finally {
      _saving = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _clashTimer?.cancel();
    super.dispose();
  }
}

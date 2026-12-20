import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/models/event_sub_models.dart';
import '../data/models/user_model.dart';
import '../data/repositories/booking_repository.dart';
import '../data/repositories/event_details_repository.dart';
import '../data/repositories/waitlist_repository.dart';
import '../data/services/eta_service.dart';
import '../data/services/location_service.dart';
import '../features/event_details/logic/event_details_logic.dart';
import '../features/maps/logic/map_logic.dart';
import '../features/waitlist/logic/waitlist_logic.dart';
import 'auth_provider.dart';

/// M12 — what the Q&A card shows.
typedef QaPreview = ({int count, List<QuestionModel> latest});

/// M06 — Event Details: live event doc + live seats + "my booking".
/// M09 — plus "my waitlist place" (join / leave / Book Now on an offer).
/// M11 — "Rate this Event" after it ends (confirmed booking).
/// M12 — the Q&A card (newest 2 questions + total, live).
/// The bottom button updates by itself at start / end / hold or offer
/// expiry.
class EventDetailsProvider extends ChangeNotifier {
  EventDetailsProvider({
    required this._eventId,
    required this._auth,
    required EventDetailsRepository? repository,
    EventModel? initial,
    this._extras = true,
    this._eta,
    this._location = const LocationService(),
    this._waitlistRepo,
    this._bookings,
    this._feedbackDays,
    DateTime Function()? clock,
  }) : _repo = repository,
       _event = initial,
       _clock = clock ?? DateTime.now;

  final String _eventId;
  final AuthProvider _auth;
  final EventDetailsRepository? _repo;
  final WaitlistRepository? _waitlistRepo;
  final BookingRepository? _bookings;

  /// M11 — rating window (settings); null = no "Rate this Event" button.
  final int? _feedbackDays;

  /// False = event doc only (gallery / speaker pages).
  final bool _extras;
  final EtaService? _eta;
  final LocationService _location;
  final DateTime Function() _clock;

  StreamSubscription<EventModel?>? _eventSub;
  StreamSubscription<Map<String, InventoryModel>>? _invSub;
  StreamSubscription<BookingModel?>? _bookingSub;
  StreamSubscription<WaitlistEntry?>? _waitSub;
  StreamSubscription<List<QuestionModel>>? _qaSub;
  Timer? _tick;

  EventModel? _event;
  bool _streamed = false;
  bool _missing = false;
  AppException? _error;
  Map<String, InventoryModel> _inventory = const {};
  bool _inventoryReady = false;
  BookingModel? _booking;
  Duration? _travel;
  bool _etaAsked = false;
  bool _started = false;
  bool _disposed = false;
  WaitlistEntry? _entry;
  int? _position;
  bool _waitBusy = false;
  DateTime? _lastSync;
  QaPreview? _qa;

  String get eventId => _eventId;
  UserModel? get user => _auth.user;
  DateTime get now => _clock();

  /// Null while loading, deleted or not public.
  EventModel? get event {
    final e = _event;
    return e != null && EventDetailsLogic.isPublic(e) ? e : null;
  }

  bool get loading => !_streamed && _event == null && _error == null;

  /// Deleted, never existed, or not published (pending / draft / rejected).
  bool get unavailable =>
      _missing ||
      (_event != null && !EventDetailsLogic.isPublic(_event!)) ||
      (_error?.code == 'permission-denied');

  AppException? get error => unavailable ? null : _error;
  bool get inventoryReady => _inventoryReady;
  BookingModel? get booking => _booking;

  /// My open (waiting / offered) waitlist place, else null.
  WaitlistEntry? get waitlist => WaitlistLogic.isOpen(_entry) ? _entry : null;

  /// 1-based queue place while waiting (null until counted).
  int? get position => waitlist?.isWaiting == true ? _position : null;
  bool get waitBusy => _waitBusy;

  /// Null until the first Q&A snapshot (or when it failed).
  QaPreview? get qa => _qa;

  /// Driving time to the venue (only near the start, when the user has a
  /// ticket and location is already allowed).
  Duration? get travel => _travel;

  List<TierStock> get stocks {
    final e = event;
    return e == null ? const [] : EventDetailsLogic.stocks(e, _inventory, user);
  }

  PriceSummary? get price {
    final e = event;
    return e == null ? null : EventDetailsLogic.price(user, e);
  }

  DetailsCta? get cta {
    final e = event;
    if (e == null) return null;
    return EventDetailsLogic.cta(
      event: e,
      user: user,
      booking: _booking,
      // Before seats load, tiers fall back to full capacity.
      stocks: stocks,
      now: _clock(),
      waitlist: waitlist,
      position: position,
      feedbackDays: _feedbackDays,
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Opens the listeners (safe to call again, e.g. Retry).
  void start() {
    final repo = _repo;
    if (repo == null || _disposed) return;
    _started = true;
    _cancel();
    _error = null;
    _eventSub = repo
        .watchEvent(_eventId)
        .listen(_onEvent, onError: _onError, cancelOnError: true);
    if (!_extras) {
      _notify();
      return;
    }
    _invSub = repo
        .watchInventory(_eventId)
        .listen(
          (m) {
            _inventory = m;
            _inventoryReady = true;
            _maybeSync();
            _notify();
          },
          // Seats are optional: the page still works without them.
          onError: (Object _) {
            _inventoryReady = false;
            _notify();
          },
          cancelOnError: true,
        );
    _qaSub = repo
        .watchLatestQuestions(_eventId)
        .listen(
          (list) => unawaited(_onQuestions(repo, list)),
          onError: (Object _) {},
          cancelOnError: true,
        );
    final uid = user?.uid;
    if (uid != null) {
      _bookingSub = repo
          .watchMyBooking(uid: uid, eventId: _eventId)
          .listen(
            (b) {
              _booking = b;
              _schedule();
              unawaited(_loadEta());
              _notify();
            },
            onError: (Object _) {},
            cancelOnError: true,
          );
      _waitSub = _waitlistRepo
          ?.watchEntry(_eventId, uid)
          .listen(_onEntry, onError: (Object _) {}, cancelOnError: true);
    }
    _notify();
  }

  /// The total is counted only when there may be more than 2.
  Future<void> _onQuestions(
    EventDetailsRepository repo,
    List<QuestionModel> latest,
  ) async {
    var count = latest.length;
    if (latest.length >= 2) {
      try {
        count = await repo.questionCount(_eventId);
      } catch (_) {
        count = _qa?.count ?? latest.length;
      }
    }
    _qa = (
      count: count < latest.length ? latest.length : count,
      latest: latest,
    );
    _notify();
  }

  void _onEntry(WaitlistEntry? e) {
    _entry = e;
    _schedule();
    _maybeSync();
    unawaited(_countPosition());
    _notify();
  }

  Future<void> _countPosition() async {
    final e = _entry, repo = _waitlistRepo;
    if (repo == null || e == null || !e.isWaiting) return;
    try {
      _position = await repo.position(e);
      _notify();
    } catch (_) {
      // The button falls back to "You're on the waitlist".
    }
  }

  /// Lazy queue upkeep while I wait (max once per 30 s): frees abandoned
  /// holds, passes time-outs on and offers free seats.
  void _maybeSync({bool force = false}) {
    final e = _entry, uid = user?.uid, repo = _bookings;
    if (e == null || uid == null || repo == null) return;
    if (!WaitlistLogic.isOpen(e)) return;
    final now = _clock();
    final last = _lastSync;
    if (!force && last != null && now.difference(last).inSeconds < 30) return;
    _lastSync = now;
    unawaited(repo.syncWaitlist(_eventId, tiers: [e.tierId], by: uid));
  }

  // ───────────────────────── Waitlist actions ─────────────────────────

  Future<T> _waitAction<T>(Future<T> Function() run) async {
    _waitBusy = true;
    _notify();
    try {
      return await run();
    } finally {
      _waitBusy = false;
      _notify();
    }
  }

  /// Joins the queue of [tierId]. Throws [AppException].
  Future<void> joinWaitlist(String tierId, int quantity) async {
    final e = event, u = user, repo = _waitlistRepo;
    if (_waitBusy || e == null || u == null || repo == null) return;
    await _waitAction(
      () => repo.join(event: e, user: u, tierId: tierId, quantity: quantity),
    );
  }

  Future<void> leaveWaitlist() async {
    final uid = user?.uid, repo = _waitlistRepo;
    if (_waitBusy || uid == null || repo == null) return;
    await _waitAction(() => repo.leave(_eventId, uid));
  }

  /// Book Now on my offer → `(bookingId, confirmed)`. Throws [AppException].
  Future<(String, bool)?> claimOffer() async {
    final e = event, u = user, w = waitlist, repo = _bookings;
    if (_waitBusy || e == null || u == null || w == null || repo == null) {
      return null;
    }
    return _waitAction(() => repo.claimOffer(event: e, user: u, entry: w));
  }

  Future<void> retry() async {
    if (!_started) return;
    _streamed = false;
    _missing = false;
    start();
  }

  void _onEvent(EventModel? e) {
    _event = e;
    _missing = e == null;
    _streamed = true;
    _error = null;
    _schedule();
    unawaited(_loadEta());
    _notify();
  }

  void _onError(Object e, StackTrace st) {
    _error = e is AppException ? e : ErrorMapper.map(e, st);
    _streamed = true;
    _notify();
  }

  /// Rebuilds exactly when the button can change on its own.
  void _schedule() {
    _tick?.cancel();
    final e = _event;
    if (e == null) return;
    final at = EventDetailsLogic.nextChange(
      e,
      _booking,
      _clock(),
      waitlist: waitlist,
    );
    if (at == null) return;
    final wait = at.difference(_clock()) + const Duration(seconds: 1);
    // Timers past ~24 days overflow; the page is never open that long.
    if (wait > const Duration(days: 20)) return;
    _tick = Timer(wait, () {
      if (_entry?.isOfferOverAt(_clock()) ?? false) _maybeSync(force: true);
      _schedule();
      _notify();
    });
  }

  /// One ETA for the Leave Now pill (no permission prompt here).
  Future<void> _loadEta() async {
    final e = _event, eta = _eta;
    if (_etaAsked || eta == null || e == null) return;
    if (!(_booking?.isConfirmed ?? false)) return;
    if (e.venueLat == 0 && e.venueLng == 0) return;
    if (!LeaveNowLogic.inBannerWindow(_clock(), e.startAt)) return;
    _etaAsked = true;
    try {
      if (await _location.access() != LocationAccess.granted) return;
      final me = await _location.position();
      if (me == null) return;
      final est = await eta.estimate(me, LatLng(e.venueLat, e.venueLng));
      if (est.duration <= LeaveNowLogic.maxTravel) _travel = est.duration;
      _notify();
    } catch (_) {
      // Countdown only.
    }
  }

  void _cancel() {
    _eventSub?.cancel();
    _invSub?.cancel();
    _bookingSub?.cancel();
    _waitSub?.cancel();
    _qaSub?.cancel();
    _tick?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel();
    super.dispose();
  }
}

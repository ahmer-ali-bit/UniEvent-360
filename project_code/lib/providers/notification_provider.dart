import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/enums.dart';
import '../core/constants/pref_keys.dart';
import '../data/models/notification_model.dart';
import '../data/models/user_model.dart';
import '../data/repositories/notification_repository.dart';
import '../data/services/local_notification_service.dart';
import '../data/services/reminder_log.dart';
import '../features/notifications/logic/notification_logic.dart';
import 'auth_provider.dart';

/// M22 — an event the user holds a ticket for moved (postponed: [trip]
/// has the new `startAt` / venue in `UpcomingTrip` JSON keys) or was
/// cancelled ([trip] null).
typedef EventMove = ({String eventId, Map<String, Object?>? trip});

/// Module M03 — Notification Center state + the free notification engine.
///
/// * Signed in → listens to the newest 30 `notifications` of the user
///   (bounded = cheap). Each NEW unread one pops up as a local
///   notification (respecting Settings → Notifications).
/// * Fired local reminders (from [ReminderLog]) are listed too.
/// * Sign-out → listener stopped, scheduled reminders cancelled.
/// * Debug role preview / tests (uid `demo-…`, no Firebase) → in-memory
///   sample notifications, so the screen can be tried without data.
class NotificationProvider extends ChangeNotifier {
  NotificationProvider({
    required this._auth,
    required this._prefs,
    NotificationRepository? repository,
    LocalNotificationService? local,
    DateTime Function()? clock,
  }) : _repo = repository,
       _local = local ?? LocalNotificationService.instance,
       _now = clock ?? DateTime.now,
       _log = ReminderLog(_prefs) {
    _pendingRoute = _local.takeLaunchRoute();
    _tapSub = _local.taps.listen(_onTap);
    // Back from the background → fired reminders + permission may differ.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _notify();
        unawaited(refreshPermission());
      },
    );
    _auth.addListener(_syncUser);
    _syncUser();
  }

  /// Swiped-away items wait this long for "Undo" before they are deleted.
  static const Duration undoWindow = Duration(seconds: 4);

  final AuthProvider _auth;
  final SharedPreferences _prefs;
  final NotificationRepository? _repo;
  final LocalNotificationService _local;
  final DateTime Function() _now;
  final ReminderLog _log;

  final StreamController<String> _routes = StreamController.broadcast();
  final StreamController<EventMove> _moves = StreamController.broadcast();
  StreamSubscription<String>? _tapSub;
  StreamSubscription<List<NotificationModel>>? _sub;
  late final AppLifecycleListener _lifecycle;

  String? _uid;
  String? _pendingRoute;
  List<NotificationModel> _live = const [];
  List<NotificationModel> _older = const [];
  final Set<String> _hidden = {};
  final Map<String, Timer> _pendingDeletes = {};
  final Set<String> _shown = {};
  DateTime? _lastSeen;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool? _permission;
  Object? _error;
  bool _disposed = false;

  // ───────────────────────── Read state ─────────────────────────

  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  Object? get error => _error;

  /// Null = unknown / not a phone. False → Settings banner.
  bool? get permissionGranted => _permission;

  bool get isDemo {
    final uid = _uid;
    return _repo == null || uid == null || uid.startsWith('demo-');
  }

  /// App routes to open (notification taps). The app view pushes them.
  Stream<String> get routeRequests => _routes.stream;

  /// Postponed / cancelled events (the app view updates Leave Now).
  Stream<EventMove> get eventMoves => _moves.stream;

  /// Newest first: live + loaded pages + fired reminders.
  List<NotificationModel> get items {
    final uid = _uid;
    if (uid == null) return const [];
    final byId = <String, NotificationModel>{
      for (final n in _older) n.id: n,
      for (final n in _live) n.id: n,
      for (final e in _log.delivered(_now()))
        '${ReminderLog.idPrefix}${e.id}': e.toModel(uid),
    };
    return byId.values.where((n) => !_hidden.contains(n.id)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  int get unreadCount => NotificationLogic.unread(items);

  NotificationPrefs get _userPrefs =>
      _auth.user?.notificationPrefs ?? const NotificationPrefs();

  // ───────────────────────── Session ─────────────────────────

  void _syncUser() {
    final uid = _auth.isAuthenticated ? _auth.user?.uid : null;
    if (uid == _uid) return;
    final signedOut = _uid != null && uid == null;
    _stop();
    _uid = uid;
    if (signedOut) {
      unawaited(_local.cancelAll());
      unawaited(_log.clear());
    }
    if (uid != null) _start(uid);
    _notify();
  }

  void _start(String uid) {
    _error = null;
    unawaited(refreshPermission());
    final pending = _pendingRoute;
    if (pending != null) {
      _pendingRoute = null;
      scheduleMicrotask(() => _onTap(pending));
    }
    if (isDemo) {
      _live = _demoItems(uid, _now());
      return;
    }
    _loading = true;
    final saved = _prefs.getInt(PrefKeys.notifLastSeen(uid));
    _lastSeen = saved == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(saved);
    _sub = _repo!
        .watchLatest(uid, limit: NotificationLogic.liveLimit)
        .listen(
          (list) {
            _live = list;
            _loading = false;
            _error = null;
            if (_older.isEmpty) {
              _hasMore = list.length >= NotificationLogic.liveLimit;
            }
            _popUpNew(uid, list);
            _notify();
          },
          onError: (Object e) {
            _loading = false;
            _error = e;
            _notify();
          },
        );
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
    _flushDeletes();
    _live = const [];
    _older = const [];
    _hidden.clear();
    _shown.clear();
    _lastSeen = null;
    _loading = false;
    _loadingMore = false;
    _hasMore = false;
    _error = null;
  }

  /// First snapshot on this device only sets the mark (old items never
  /// pop up). Later snapshots pop up what is new since the mark.
  void _popUpNew(String uid, List<NotificationModel> list) {
    final newest = list.isEmpty ? null : list.first.createdAt;
    final mark = _lastSeen;
    if (mark == null) {
      _saveMark(uid, newest ?? DateTime(2000));
      return;
    }
    final prefs = _userPrefs;
    for (final n in NotificationLogic.fresh(list, mark, _shown)) {
      _shown.add(n.id);
      _syncEvent(n);
      if (!NotificationLogic.allowsPopup(n, prefs)) continue;
      unawaited(
        _local.show(
          id: NotificationLogic.stableId(n.id),
          title: n.title,
          body: n.body,
          channel: n.type == NotificationTypes.leaveNow
              ? NotificationChannelKind.leaveNow
              : NotificationChannelKind.of(n.category),
          payload: n.route,
        ),
      );
    }
    if (newest != null && newest.isAfter(mark)) _saveMark(uid, newest);
  }

  /// M22 — a postponed event moves this device's reminders to the new
  /// time; a cancelled one drops them. Leave Now follows via [eventMoves].
  void _syncEvent(NotificationModel n) {
    final id = n.data['eventId'];
    if (id is! String || id.isEmpty) return;
    if (n.type == NotificationTypes.eventCancelled) {
      unawaited(cancelEventReminders(id));
      _moves.add((eventId: id, trip: null));
      return;
    }
    final ms = n.data['startAt'];
    if (n.type != NotificationTypes.eventPostponed || ms is! int) return;
    final start = DateTime.fromMillisecondsSinceEpoch(ms);
    unawaited(_moveReminders(id, '${n.data['title'] ?? ''}', start));
    _moves.add((
      eventId: id,
      trip: {
        for (final k in const ['startAt', 'venueName', 'venueLat', 'venueLng'])
          if (n.data[k] != null) k: n.data[k],
      },
    ));
  }

  Future<void> _moveReminders(
    String eventId,
    String title,
    DateTime start,
  ) async {
    final now = _now();
    final saved = _savedId(eventId);
    final pending = [
      for (final e in _log.all())
        if (e.eventId == eventId && e.at.isAfter(now)) e.id,
    ];
    if (pending.isEmpty) return;
    final booked = pending.any((id) => id != saved);
    await cancelEventReminders(eventId);
    if (booked) {
      await scheduleEventReminders(
        eventId: eventId,
        eventTitle: title,
        start: start,
      );
    } else {
      await scheduleSavedReminder(
        eventId: eventId,
        eventTitle: title,
        start: start,
      );
    }
  }

  void _saveMark(String uid, DateTime t) {
    _lastSeen = t;
    unawaited(
      _prefs.setInt(PrefKeys.notifLastSeen(uid), t.millisecondsSinceEpoch),
    );
  }

  void _onTap(String route) {
    final safe = NotificationLogic.safeRoute(route);
    if (safe == null) return;
    if (_uid == null) {
      _pendingRoute = safe; // opened before sign-in → after sign-in
    } else {
      _routes.add(safe);
    }
  }

  // ───────────────────────── Actions ─────────────────────────

  /// Pull to refresh: newest page from the server, older pages reset.
  Future<void> refresh() async {
    final uid = _uid;
    if (uid == null) return;
    if (isDemo) {
      _notify();
      return;
    }
    final fresh = await _repo!.fetchOlder(
      uid,
      limit: NotificationLogic.liveLimit,
    );
    _live = fresh;
    _older = const [];
    _error = null;
    _hasMore = fresh.length >= NotificationLogic.liveLimit;
    _notify();
  }

  /// Next page of older notifications (20).
  Future<void> loadMore() async {
    final uid = _uid;
    if (uid == null || isDemo || !_hasMore || _loadingMore) return;
    final server = [..._live, ..._older];
    if (server.isEmpty) return;
    final oldest = server
        .map((n) => n.createdAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    _loadingMore = true;
    _notify();
    try {
      final page = await _repo!.fetchOlder(
        uid,
        limit: NotificationLogic.pageSize,
        before: oldest,
      );
      _older = [..._older, ...page];
      _hasMore = page.length >= NotificationLogic.pageSize;
    } finally {
      _loadingMore = false;
      _notify();
    }
  }

  void _replace(String id, NotificationModel Function(NotificationModel) f) {
    List<NotificationModel> map(List<NotificationModel> l) => [
      for (final n in l) n.id == id ? f(n) : n,
    ];
    _live = map(_live);
    _older = map(_older);
  }

  static int? _localId(String id) => id.startsWith(ReminderLog.idPrefix)
      ? int.tryParse(id.substring(ReminderLog.idPrefix.length))
      : null;

  Future<void> markRead(NotificationModel n) async {
    if (n.isRead) return;
    final localId = _localId(n.id);
    if (localId != null) {
      await _log.markRead(localId);
      _notify();
      return;
    }
    _replace(n.id, (x) => x.copyWith(isRead: true));
    _notify();
    if (isDemo) return;
    try {
      await _repo!.markRead(n.id);
    } catch (_) {
      _replace(n.id, (x) => x.copyWith(isRead: false));
      _notify();
      rethrow;
    }
  }

  Future<void> markAllRead() async {
    final uid = _uid;
    if (uid == null) return;
    final live = _live, older = _older;
    _live = [for (final n in _live) n.copyWith(isRead: true)];
    _older = [for (final n in _older) n.copyWith(isRead: true)];
    await _log.markAllRead(_now());
    _notify();
    if (isDemo) return;
    try {
      await _repo!.markAllRead(uid);
    } catch (_) {
      _live = live;
      _older = older;
      _notify();
      rethrow;
    }
  }

  /// Swipe to delete: hidden now, deleted after [undoWindow] unless
  /// [undoRemove] is called.
  void remove(NotificationModel n) {
    _hidden.add(n.id);
    _pendingDeletes[n.id]?.cancel();
    _pendingDeletes[n.id] = Timer(undoWindow, () => _commitDelete(n.id));
    _notify();
  }

  void undoRemove(String id) {
    _pendingDeletes.remove(id)?.cancel();
    if (_hidden.remove(id)) _notify();
  }

  Future<void> _commitDelete(String id) async {
    _pendingDeletes.remove(id);
    final localId = _localId(id);
    if (localId != null) {
      await _log.remove(localId);
      return;
    }
    _live = _live.where((n) => n.id != id).toList();
    _older = _older.where((n) => n.id != id).toList();
    if (isDemo) return;
    try {
      await _repo!.delete(id);
    } catch (_) {
      _hidden.remove(id); // couldn't delete → show it again
      _notify();
    }
  }

  void _flushDeletes() {
    for (final id in _pendingDeletes.keys.toList()) {
      _pendingDeletes.remove(id)?.cancel();
      unawaited(_commitDelete(id));
    }
  }

  Future<void> clearAll() async {
    final uid = _uid;
    if (uid == null) return;
    for (final t in _pendingDeletes.values) {
      t.cancel();
    }
    _pendingDeletes.clear();
    await _log.clearDelivered(_now());
    if (!isDemo) await _repo!.deleteAll(uid);
    _live = const [];
    _older = const [];
    _hidden.clear();
    _hasMore = false;
    _notify();
  }

  // ───────────────────────── Permission ─────────────────────────

  Future<void> refreshPermission() async {
    if (!_local.isReady) return;
    final granted = await _local.isPermissionGranted();
    if (granted == _permission) return;
    _permission = granted;
    _notify();
  }

  /// True once after sign-in, on a phone, when not yet allowed.
  Future<bool> shouldAskPermission() async {
    if (!_local.isReady || _uid == null) return false;
    if (_prefs.getBool(PrefKeys.notifPermissionAsked) ?? false) return false;
    return !(await _local.isPermissionGranted());
  }

  /// "Not now" in the friendly dialog → never asked again automatically.
  Future<void> markPermissionAsked() =>
      _prefs.setBool(PrefKeys.notifPermissionAsked, true);

  Future<bool> requestPermission() async {
    await markPermissionAsked();
    final granted = await _local.requestPermission();
    _permission = granted;
    _notify();
    return granted;
  }

  Future<void> openSystemSettings() => _local.openSettings();

  // ───────────────────────── Reminders (used by M07/M08) ─────────────

  /// 24 h + 1 h before [start] (past times skipped). Respects the
  /// "Event Reminders" switch and the iOS pending limit.
  Future<void> scheduleEventReminders({
    required String eventId,
    required String eventTitle,
    required DateTime start,
  }) async {
    if (!_userPrefs.eventReminders) return;
    await cancelSavedReminder(eventId); // the booking's reminders cover it
    for (final (before, at) in NotificationLogic.reminderSlots(start, _now())) {
      if (await _local.pendingCount() >= NotificationLogic.maxPending) return;
      final draft = NotificationFactory.eventReminder(
        eventTitle: eventTitle,
        eventId: eventId,
        before: before,
      );
      await _scheduleDraft(
        key: '$eventId|reminder|${before.inMinutes}',
        eventId: eventId,
        draft: draft,
        at: at,
      );
    }
  }

  /// M10 — device reminders are possible (phone app + switch on).
  bool get canRemind => _local.isReady && _userPrefs.eventReminders;

  static int _savedId(String eventId) =>
      NotificationLogic.stableId('$eventId|saved');

  /// M10 — one reminder 24 h before a SAVED event. A booked event is
  /// already reminded by [scheduleEventReminders] (no duplicate).
  /// Returns when it fires, or null when nothing was scheduled.
  Future<DateTime?> scheduleSavedReminder({
    required String eventId,
    required String eventTitle,
    required DateTime start,
  }) async {
    final at = NotificationLogic.savedReminderAt(start, _now());
    if (!canRemind || at == null) return null;
    final booked = NotificationLogic.stableId(
      '$eventId|reminder|${NotificationLogic.savedReminderBefore.inMinutes}',
    );
    if (_log.all().any((e) => e.id == booked)) return at;
    if (await _local.pendingCount() >= NotificationLogic.maxPending) {
      return null;
    }
    final ok = await _scheduleDraft(
      key: '$eventId|saved',
      eventId: eventId,
      draft: NotificationFactory.eventReminder(
        eventTitle: eventTitle,
        eventId: eventId,
        before: NotificationLogic.savedReminderBefore,
      ),
      at: at,
    );
    return ok ? at : null;
  }

  /// M10 — un-saved: only the saved reminder goes (booking ones stay).
  Future<void> cancelSavedReminder(String eventId) async {
    final id = _savedId(eventId);
    if (!_log.all().any((e) => e.id == id)) return;
    await _local.cancel(id);
    await _log.remove(id);
  }

  Future<void> cancelEventReminders(String eventId) async {
    for (final id in await _log.removeEvent(eventId)) {
      await _local.cancel(id);
    }
    _notify();
  }

  Future<bool> _scheduleDraft({
    required String key,
    required String eventId,
    required NotificationDraft draft,
    required DateTime at,
  }) async {
    final id = NotificationLogic.stableId(key);
    final ok = await _local.schedule(
      id: id,
      title: draft.title,
      body: draft.body,
      at: at,
      channel: NotificationChannelKind.of(draft.category),
      payload: draft.route,
    );
    if (!ok) return false;
    await _log.put(
      ReminderEntry(
        id: id,
        eventId: eventId,
        type: draft.type,
        title: draft.title,
        body: draft.body,
        route: draft.route,
        at: at,
      ),
    );
    return true;
  }

  // ───────────────────────── Debug tools ─────────────────────────

  /// Debug: a reminder 1 minute from now (close the app to test).
  Future<void> debugScheduleTestReminder() => _scheduleDraft(
    key: 'debug|reminder',
    eventId: 'debug',
    draft: const NotificationDraft(
      type: NotificationTypes.eventReminder,
      category: NotificationCategory.reminders,
      title: 'Test reminder',
      body:
          'Scheduled 1 minute ago — reminders work even when the app '
          'is closed.',
    ),
    at: _now().add(const Duration(minutes: 1)),
  );

  /// Debug: writes a notification doc for yourself → it pops up within
  /// seconds (the same path real notifications take).
  Future<void> debugSendTestNotification() async {
    final uid = _uid;
    if (uid == null) return;
    if (isDemo) {
      _live = [
        NotificationModel(
          id: 'demo-${_now().microsecondsSinceEpoch}',
          userId: uid,
          title: 'Test notification',
          body: 'Demo mode — this one stays on this device.',
          type: NotificationTypes.test,
          createdAt: _now(),
        ),
        ..._live,
      ];
      _notify();
      return;
    }
    await _repo!.create(
      userId: uid,
      title: 'Test notification',
      body:
          'Sent at ${_now().toLocal().toString().substring(11, 16)} — '
          'popups and the badge work.',
      type: NotificationTypes.test,
      category: NotificationCategory.system,
      createdBy: uid,
      route: '/notifications',
    );
  }

  // ───────────────────────── Demo data ─────────────────────────

  static List<NotificationModel> _demoItems(String uid, DateTime now) {
    NotificationModel n(
      String id,
      NotificationDraft d,
      Duration ago, {
      bool read = true,
    }) => NotificationModel(
      id: 'demo-$id',
      userId: uid,
      title: d.title,
      body: d.body,
      type: d.type,
      category: d.category,
      route: d.route,
      isRead: read,
      createdAt: now.subtract(ago),
    );
    return [
      n(
        'booking',
        NotificationFactory.bookingConfirmed(
          eventTitle: 'AI Workshop',
          ticketId: 'demo-ticket',
        ),
        const Duration(minutes: 2),
        read: false,
      ),
      n(
        'reminder',
        NotificationFactory.eventReminder(
          eventTitle: 'AI Workshop',
          eventId: 'demo-event',
          before: const Duration(hours: 1),
        ),
        const Duration(hours: 1),
        read: false,
      ),
      n(
        'leave',
        NotificationFactory.leaveNow(
          eventTitle: 'AI Workshop',
          eventId: 'demo-event',
          travelMinutes: 25,
        ),
        const Duration(seconds: 20),
        read: false,
      ),
      n(
        'approved',
        NotificationFactory.eventApproved(
          eventTitle: 'Code Fest',
          eventId: 'demo-event',
        ),
        const Duration(hours: 3),
      ),
      n(
        'cert',
        NotificationFactory.certificateReady(
          eventTitle: 'Tech Talk',
          ticketId: 'demo-ticket',
        ),
        const Duration(days: 2),
      ),
      n(
        'role',
        NotificationFactory.roleChanged(UserRole.volunteer),
        const Duration(days: 3),
      ),
    ];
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
    _tapSub?.cancel();
    _sub?.cancel();
    for (final t in _pendingDeletes.values) {
      t.cancel();
    }
    _routes.close();
    _moves.close();
    super.dispose();
  }
}

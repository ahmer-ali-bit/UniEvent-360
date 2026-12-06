import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/event_sub_models.dart';
import '../data/repositories/event_repository.dart';
import '../data/repositories/inventory_repository.dart';
import '../features/events/logic/event_form_logic.dart';
import '../features/inventory/logic/inventory_logic.dart';
import 'auth_provider.dart';

/// M20 — Inventory dashboard: the organizer's live events (Bookings tab)
/// or one event (`/o/event/:id/inventory`), live seats per tier, the
/// waitlist, payments to verify and the online-booking switch.
class InventoryProvider extends ChangeNotifier {
  InventoryProvider({
    required this._auth,
    required this._repository,
    this._events,
    String? eventId,
    DateTime Function()? clock,
  }) : _fixedId = eventId,
       _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final InventoryRepository? _repository;
  final EventRepository? _events;
  final String? _fixedId;
  final DateTime Function() _clock;

  List<EventModel> _list = const [];
  bool _listLoaded = false;
  String? _selectedId;
  EventModel? _event;
  bool _eventReady = false;
  List<InventoryModel> _inventory = const [];
  bool _inventoryReady = false;
  int? _waitlist;
  int? _toVerify;
  bool _switching = false;
  AppException? _error;
  StreamSubscription<EventModel?>? _eventSub;
  StreamSubscription<List<InventoryModel>>? _invSub;
  bool _disposed = false;

  /// Bookings tab = pick an event; the event route = fixed.
  bool get isTab => _fixedId == null;
  List<EventModel> get events => _list;
  String? get selectedId => _selectedId;
  EventModel? get event => _event;
  int? get waitlist => _waitlist;
  int? get toVerify => _toVerify;
  bool get switching => _switching;
  AppException? get error => _error;
  DateTime get now => _clock();
  bool get isAvailable => _repository != null && _uid != null;

  bool get loading =>
      _error == null &&
      ((isTab && !_listLoaded) ||
          (_selectedId != null && (!_eventReady || !_inventoryReady)));

  /// Tab mode with no live event.
  bool get isEmpty => isTab && _listLoaded && _list.isEmpty;

  String? get _uid {
    final uid = _auth.user?.uid;
    return uid == null || uid.startsWith('demo-') ? null : uid;
  }

  /// Seats in the event's tier order.
  List<InventoryModel> get tiers {
    final order = {
      for (final (i, t) in (_event?.sortedTiers ?? const []).indexed) t.id: i,
    };
    return [..._inventory]..sort((a, b) {
      final c = (order[a.tierId] ?? 99).compareTo(order[b.tierId] ?? 99);
      return c != 0 ? c : a.tierId.compareTo(b.tierId);
    });
  }

  int get capacity => InventoryLogic.capacity(_inventory);
  int get sold => InventoryLogic.sold(_inventory);
  int get available => InventoryLogic.available(_inventory);
  int get held => InventoryLogic.held(_inventory);
  double get ratio => InventoryLogic.ratio(_inventory);
  int get onlineSold => _inventory.fold(0, (s, i) => s + i.onlineSold);
  int get walkInSold => _inventory.fold(0, (s, i) => s + i.walkInSold);

  /// Walk-in sales possible right now.
  (bool, String?) get walkIn => switch (_event) {
    final e? => InventoryLogic.canIssue(e, now),
    null => (false, null),
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    if (!isAvailable) {
      _listLoaded = true;
      _notify();
      return;
    }
    final fixed = _fixedId;
    if (fixed != null) return select(fixed);
    await _loadEvents();
  }

  Future<void> _loadEvents() async {
    final repo = _events, uid = _uid;
    if (repo == null || uid == null) return;
    _error = null;
    try {
      final r = await Future.wait([
        repo.fetchMine(uid: uid, tab: OrganizerTab.active, now: now),
        repo.fetchMine(uid: uid, tab: OrganizerTab.postponed, now: now),
      ]);
      final all = [for (final p in r) ...p.items]
        ..sort((a, b) {
          final c = a.startAt.compareTo(b.startAt);
          return c != 0 ? c : a.id.compareTo(b.id);
        });
      _list = all;
      _listLoaded = true;
      final keep = all.any((e) => e.id == _selectedId);
      if (all.isNotEmpty) {
        await select(keep ? _selectedId! : all.first.id);
        return;
      }
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    }
    _listLoaded = true;
    _notify();
  }

  Future<void> select(String id) async {
    final repo = _repository;
    if (repo == null || _disposed) return;
    final changed = id != _selectedId;
    _selectedId = id;
    _error = null;
    if (changed) {
      _event = _list.where((e) => e.id == id).firstOrNull;
      _eventReady = _event != null;
      _inventory = const [];
      _inventoryReady = false;
      _waitlist = null;
      await _eventSub?.cancel();
      await _invSub?.cancel();
      _eventSub = repo.watchEvent(id).listen((e) {
        _event = e;
        _eventReady = true;
        _notify();
      }, onError: _onError);
      _invSub = repo.watchInventory(id).listen((list) {
        _inventory = list;
        _inventoryReady = true;
        _notify();
      }, onError: _onError);
    }
    _notify();
    await refreshCounts();
  }

  void _onError(Object e) {
    _error = ErrorMapper.map(e);
    _notify();
  }

  /// Waitlist + payments to verify (2 `count()` reads).
  Future<void> refreshCounts() async {
    final repo = _repository, id = _selectedId, uid = _uid;
    if (repo == null || id == null || uid == null) return;
    try {
      final r = await Future.wait([
        repo.waitlistCount(id),
        if (isTab) repo.toVerifyCount(uid),
      ]);
      _waitlist = r.first;
      if (isTab) _toVerify = r.last;
      _notify();
    } catch (_) {}
  }

  /// Pull-to-refresh / Retry.
  Future<void> refresh() async {
    if (isTab) {
      await _loadEvents();
    } else if (_selectedId case final id?) {
      _selectedId = null;
      await select(id);
    }
  }

  /// Online sales on / off (only events sold online AND at the venue).
  Future<void> setOnline(bool on) async {
    final repo = _repository, e = _event;
    if (repo == null || e == null || _switching) return;
    _switching = true;
    _notify();
    try {
      await repo.setOnlineBooking(e.id, on);
    } finally {
      _switching = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _eventSub?.cancel();
    _invSub?.cancel();
    super.dispose();
  }
}

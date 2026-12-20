import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/repositories/base_repository.dart';
import '../data/repositories/event_repository.dart';
import '../data/repositories/lifecycle_repository.dart';
import '../features/events/logic/event_form_logic.dart';
import 'auth_provider.dart';

/// M18 — Organizer Dashboard: overview counters + "My Events" tabs
/// (one paginated query per tab). Reloads by itself after any event
/// save / submit / delete ([EventRepository.revision]) and after M22
/// requests / completions ([LifecycleRepository.revision]). Events ended
/// 6+ hours ago are completed once per open.
class OrganizerDashboardProvider extends ChangeNotifier {
  OrganizerDashboardProvider({
    required this._auth,
    required this._repository,
    this._lifecycle,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _repository.revision.addListener(_onRevision);
    _lifecycle?.revision.addListener(_onRevision);
  }

  final AuthProvider _auth;
  final EventRepository _repository;
  final LifecycleRepository? _lifecycle;
  final DateTime Function() _clock;

  OrganizerTab _tab = OrganizerTab.active;
  List<EventModel> _items = const [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _hasMore = false;
  bool _loaded = false;
  bool _loadingMore = false;
  OrganizerCounts? _counts;
  AppException? _error;
  int _token = 0;
  bool _autoChecked = false;
  bool _disposed = false;

  OrganizerTab get tab => _tab;
  List<EventModel> get items => _items;
  bool get hasMore => _hasMore;
  bool get loaded => _loaded;
  bool get loadingMore => _loadingMore;
  OrganizerCounts? get counts => _counts;
  AppException? get error => _error;
  DateTime get now => _clock();

  String? get _uid {
    final uid = _auth.user?.uid;
    return uid == null || uid.startsWith('demo-') ? null : uid;
  }

  bool get isAvailable => _uid != null;

  /// Badge on a "My Events" tab (null while loading).
  int? countFor(OrganizerTab t) {
    final c = _counts;
    if (c == null) return null;
    return switch (t) {
      OrganizerTab.active => c.live - c.postponed,
      OrganizerTab.pending => c.pending,
      OrganizerTab.rejected => c.rejected,
      OrganizerTab.postponed => c.postponed,
      OrganizerTab.completed => c.completed,
    };
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onRevision() => load();

  /// Counters + the first page of the current tab.
  Future<void> load() async {
    final uid = _uid;
    if (uid == null) return;
    final token = ++_token;
    _error = null;
    _notify();
    try {
      final now = _clock();
      final r = await Future.wait<Object?>([
        _repository.counts(uid, now),
        _repository.fetchMine(uid: uid, tab: _tab, now: now),
      ]);
      if (token != _token) return;
      final page = r[1] as PageResult<EventModel>;
      _counts = r[0] as OrganizerCounts;
      _items = page.items;
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
      _autoComplete();
    } catch (e, st) {
      if (token == _token) _error = ErrorMapper.map(e, st);
    } finally {
      if (token == _token) {
        _loaded = true;
        _notify();
      }
    }
  }

  /// Completes long-ended events once (the revision bump reloads).
  void _autoComplete() {
    final repo = _lifecycle;
    final user = _auth.user;
    if (_autoChecked || repo == null || user == null) return;
    _autoChecked = true;
    unawaited(repo.autoComplete(user));
  }

  Future<void> setTab(OrganizerTab t) async {
    if (t == _tab) return;
    _tab = t;
    _items = const [];
    _loaded = false;
    _notify();
    await _reloadTab();
  }

  Future<void> _reloadTab() async {
    final uid = _uid;
    if (uid == null) return;
    final token = ++_token;
    _error = null;
    try {
      final page = await _repository.fetchMine(
        uid: uid,
        tab: _tab,
        now: _clock(),
      );
      if (token != _token) return;
      _items = page.items;
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
    } catch (e, st) {
      if (token == _token) _error = ErrorMapper.map(e, st);
    } finally {
      if (token == _token) {
        _loaded = true;
        _notify();
      }
    }
  }

  Future<void> loadMore() async {
    final uid = _uid;
    if (uid == null || !_hasMore || _loadingMore) return;
    final token = _token;
    _loadingMore = true;
    _notify();
    try {
      final page = await _repository.fetchMine(
        uid: uid,
        tab: _tab,
        now: _clock(),
        startAfter: _cursor,
      );
      if (token != _token) return;
      _items = [..._items, ...page.items];
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
    } catch (e, st) {
      if (token == _token) _error = ErrorMapper.map(e, st);
    } finally {
      _loadingMore = false;
      _notify();
    }
  }

  /// Approved, not-ended events (Walk-in / Volunteers pickers).
  Future<List<EventModel>> activeEvents() async {
    final uid = _uid;
    if (uid == null) return const [];
    final page = await _repository.fetchMine(
      uid: uid,
      tab: OrganizerTab.active,
      now: _clock(),
    );
    return page.items;
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.revision.removeListener(_onRevision);
    _lifecycle?.revision.removeListener(_onRevision);
    super.dispose();
  }
}

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/user_model.dart';
import '../data/models/venue_model.dart';
import '../data/repositories/venue_repository.dart';
import '../features/venues/logic/venue_logic.dart';
import 'auth_provider.dart';

/// M27 — Venues list: one read of every venue, device-side search,
/// campus / status filters and totals; (de)activate; debug seed.
class VenuesProvider extends ChangeNotifier {
  VenuesProvider({
    required this._auth,
    required this._repository,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final VenueRepository _repository;
  final DateTime Function() _clock;

  List<VenueModel> _all = const [];
  String _query = '';
  String? _campus;
  VenueStatus? _status;
  bool _loading = false;
  bool _loaded = false;
  bool _seeding = false;
  AppException? _error;
  final Set<String> _busy = {};
  bool _disposed = false;

  UserModel? get actor => _auth.user;
  String get query => _query;
  String? get campus => _campus;
  VenueStatus? get status => _status;
  bool get loaded => _loaded;
  bool get seeding => _seeding;
  AppException? get error => _error;
  bool get hasVenues => _all.isNotEmpty;
  bool isBusy(String id) => _busy.contains(id);

  /// Debug role preview (demo uid) has no backend.
  bool get isAvailable {
    final uid = actor?.uid;
    return uid != null && !uid.startsWith('demo-');
  }

  /// Search + campus + status, A–Z.
  List<VenueModel> get items => VenueLogic.sorted(
    _all.where(
      (v) => VenueLogic.matches(
        v,
        query: _query,
        campus: _campus,
        status: _status,
      ),
    ),
  );

  /// Totals for the chips (search + campus, every status).
  VenueSummary get summary => VenueLogic.summary(
    _all.where((v) => VenueLogic.matches(v, query: _query, campus: _campus)),
  );

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (!isAvailable || _loading) return;
    _loading = true;
    _error = null;
    _notify();
    try {
      _all = await _repository.fetchAll();
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    } finally {
      _loading = false;
      _loaded = true;
      _notify();
    }
  }

  void setQuery(String q) {
    if (q == _query) return;
    _query = q;
    _notify();
  }

  void setCampus(String? c) {
    if (c == _campus) return;
    _campus = c;
    _notify();
  }

  /// Tapping the selected chip again shows every status.
  void toggleStatus(VenueStatus s) {
    _status = _status == s ? null : s;
    _notify();
  }

  void clearFilters() {
    _query = '';
    _campus = null;
    _status = null;
    _notify();
  }

  /// Saved on the form → replace (or add) it in the list.
  void upsert(VenueModel v) {
    _all = [
      for (final x in _all)
        if (x.id != v.id) x,
      v,
    ];
    _notify();
  }

  /// Pending / approved events that still need [v]. Throws [AppException].
  Future<List<EventModel>> holdingEvents(VenueModel v) async {
    try {
      final now = _clock();
      return VenueLogic.holdingEvents(
        await _repository.eventsFrom(v.id, now),
        now,
      );
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    }
  }

  /// Card button. Returns the toast text. Throws [AppException].
  Future<String> setActive(VenueModel v, bool active) async {
    final a = actor;
    if (a == null || !isAvailable) throw AppException.permission();
    if (_busy.contains(v.id)) return '';
    _busy.add(v.id);
    _notify();
    try {
      await _repository.setActive(actor: a, venue: v, active: active);
      upsert(v.copyWith(isActive: active));
      return VenueLogic.activeToast(v, active);
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _busy.remove(v.id);
      _notify();
    }
  }

  /// Debug only: adds the sample IUB venues that are missing, then
  /// reloads. Returns how many were added.
  Future<int> seed() async {
    final a = actor;
    if (a == null || !isAvailable || _seeding) return 0;
    final fresh = [
      for (final s in VenueLogic.seed(a.uid))
        if (!VenueLogic.isDuplicate(
          _all.where((x) => x.searchName == s.searchName),
          campus: s.campus,
        ))
          s,
    ];
    if (fresh.isEmpty) return 0;
    _seeding = true;
    _notify();
    try {
      await _repository.createAll(actor: a, venues: fresh);
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _seeding = false;
      _notify();
    }
    await load();
    return fresh.length;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

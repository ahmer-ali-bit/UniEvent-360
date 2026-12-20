import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/user_model.dart';
import '../data/repositories/scan_repository.dart';
import '../features/scanner/logic/scan_logic.dart';
import 'auth_provider.dart';

/// M15 — Scan History (`/v/history`): my last 50 scans, filtered and
/// grouped by hour.
class ScanHistoryProvider extends ChangeNotifier {
  ScanHistoryProvider({
    required this._auth,
    required this._scans,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final ScanRepository? _scans;
  final DateTime Function() _clock;

  List<ScanModel> _all = const [];
  ScanFilter _filter = ScanFilter.all;
  ScanRange _range = ScanRange.today;
  bool _loading = true;
  AppException? _error;
  bool _disposed = false;

  ScanFilter get filter => _filter;
  ScanRange get range => _range;
  bool get loading => _loading;
  AppException? get error => _error;
  DateTime get now => _clock();

  UserModel? get _me {
    final u = _auth.user;
    return u == null || u.uid.startsWith('demo-') ? null : u;
  }

  bool get isAvailable => _scans != null && _me != null;

  /// Range only (the totals card ignores the chip).
  List<ScanModel> get _inRange =>
      ScanLogic.filter(_all, ScanFilter.all, _range, now);

  ScanTotals get totals => ScanLogic.totals(_inRange);

  List<ScanModel> get visible => ScanLogic.filter(_all, _filter, _range, now);

  List<ScanGroup> get groups => ScanLogic.groupByHour(visible, now);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    final repo = _scans, me = _me;
    if (repo == null || me == null) {
      _loading = false;
      _notify();
      return;
    }
    _loading = true;
    _error = null;
    _notify();
    try {
      _all = await repo.recent(me.uid, limit: ScanLogic.historyLimit);
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    }
    _loading = false;
    _notify();
  }

  Future<void> refresh() => start();

  void setFilter(ScanFilter f) {
    if (f == _filter) return;
    _filter = f;
    _notify();
  }

  void setRange(ScanRange r) {
    if (r == _range) return;
    _range = r;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

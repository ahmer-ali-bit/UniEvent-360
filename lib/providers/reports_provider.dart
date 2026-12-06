import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/event_model.dart';
import '../data/models/report_models.dart';
import '../data/repositories/report_repository.dart';
import '../data/services/report_pdf_service.dart';
import '../features/reports/logic/report_logic.dart';
import 'auth_provider.dart';

/// M24 — Reports tab (`/o/reports`): range, KPIs, daily revenue and the
/// period's events. The repository caches each range for 10 minutes.
class ReportsProvider extends ChangeNotifier {
  ReportsProvider({
    required this._auth,
    required this._repo,
    this._pdf = const ReportPdfService(),
  }) {
    _period = ReportPeriod.of(ReportRange.thisMonth, now);
  }

  final AuthProvider _auth;
  final ReportRepository? _repo;
  final ReportPdfService _pdf;

  late ReportPeriod _period;
  OverviewData? _data;
  AppException? _error;
  bool _loading = true;
  bool _showAll = false;
  bool _rowsLoading = false;
  bool _exporting = false;
  bool _disposed = false;
  int _ticket = 0;

  ReportPeriod get period => _period;
  OverviewData? get data => _data;
  AppException? get error => _error;
  bool get loading => _loading;
  bool get showAll => _showAll;
  bool get rowsLoading => _rowsLoading;
  bool get exporting => _exporting;

  /// The repository's clock (fixed in tests).
  DateTime get now => _repo?.now() ?? DateTime.now();

  List<EventModel> get rows {
    final events = _data?.events ?? const <EventModel>[];
    return _showAll ? events : events.take(ReportRepository.firstRows).toList();
  }

  bool get canShowAll =>
      (_data?.events.length ?? 0) > ReportRepository.firstRows;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load({bool force = false}) async {
    final repo = _repo;
    final uid = _auth.user?.uid;
    final ticket = ++_ticket;
    _loading = true;
    _error = null;
    _notify();
    if (repo == null || uid == null) {
      _error = AppException.permission();
      _loading = false;
      _notify();
      return;
    }
    try {
      final d = await repo.overview(uid, _period, force: force);
      if (ticket != _ticket) return;
      _data = d;
      if (_showAll) await _loadRows();
    } catch (e, st) {
      if (ticket != _ticket) return;
      _error = ErrorMapper.map(e, st);
    }
    _loading = false;
    _notify();
  }

  Future<void> refresh() => load(force: true);

  Future<void> setRange(ReportRange range, {DateTime? from, DateTime? to}) {
    final next = ReportPeriod.of(range, now, from: from, to: to);
    if (next == _period && _data != null) return Future.value();
    _period = next;
    _showAll = false;
    return load();
  }

  Future<void> toggleAll() async {
    _showAll = !_showAll;
    _notify();
    if (_showAll) await _loadRows();
  }

  Future<void> _loadRows() async {
    final d = _data;
    final repo = _repo;
    final uid = _auth.user?.uid;
    if (d == null || repo == null || uid == null) return;
    final missing = d.events.where((e) => !d.revenue.containsKey(e.id));
    if (missing.isEmpty) return;
    _rowsLoading = true;
    _notify();
    try {
      _data = d.withRevenue(await repo.eventRevenue(uid, missing));
    } catch (_) {
      // Rows without revenue show "—"; the KPIs stay valid.
    }
    _rowsLoading = false;
    _notify();
  }

  /// Builds the PDF and opens the share / save sheet.
  Future<void> export() async {
    final d = _data;
    if (d == null || _exporting) return;
    _exporting = true;
    _notify();
    try {
      if (_showAll) await _loadRows();
      final bytes = await _pdf.overview(
        _data ?? d,
        organizer: _auth.user?.name ?? '',
      );
      await _pdf.share(bytes, 'reports-${d.period.key}.pdf');
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _exporting = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

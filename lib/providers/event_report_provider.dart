import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/report_models.dart';
import '../data/repositories/report_repository.dart';
import '../data/services/report_pdf_service.dart';
import '../features/reports/logic/report_logic.dart';
import 'auth_provider.dart';

/// M24 — one event's full report (`/o/event/:id/report`).
class EventReportProvider extends ChangeNotifier {
  EventReportProvider({
    required this._auth,
    required this._repo,
    required this.eventId,
    this._pdf = const ReportPdfService(),
  });

  final AuthProvider _auth;
  final ReportRepository? _repo;
  final ReportPdfService _pdf;
  final String eventId;

  EventReport? _report;
  AppException? _error;
  bool _loading = true;
  bool _exporting = false;
  bool _disposed = false;

  EventReport? get report => _report;
  AppException? get error => _error;
  bool get loading => _loading;
  bool get exporting => _exporting;

  /// Not mine / missing → no retry button.
  bool get blocked =>
      const {'permission-denied', 'not-found'}.contains(_error?.code);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load({bool force = false}) async {
    final repo = _repo;
    final uid = _auth.user?.uid;
    _loading = true;
    _error = null;
    _notify();
    if (repo == null || uid == null) {
      _error = AppException.permission();
    } else {
      try {
        _report = await repo.eventReport(uid, eventId, force: force);
      } catch (e, st) {
        _error = ErrorMapper.map(e, st);
      }
    }
    _loading = false;
    _notify();
  }

  Future<void> refresh() => load(force: true);

  Future<void> export() async {
    final r = _report;
    if (r == null || _exporting) return;
    _exporting = true;
    _notify();
    try {
      final bytes = await _pdf.event(r);
      await _pdf.share(bytes, ReportLogic.fileName(r.event.title));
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

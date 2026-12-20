import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/analytics_models.dart';
import '../data/repositories/analytics_repository.dart';
import '../data/services/report_pdf_service.dart';
import '../features/analytics/logic/analytics_logic.dart';

/// M28 — Report Detail (`/a/report/:metric`): one load holds every metric,
/// so switching tabs reads nothing.
class AdminReportProvider extends ChangeNotifier {
  AdminReportProvider({
    required this._repo,
    required this._metric,
    this._pdf = const ReportPdfService(),
  }) {
    _window = AnalyticsWindow.of(AnalyticsSpan.last6, now);
    _granularity = _window.preferred;
  }

  final AnalyticsRepository? _repo;
  final ReportPdfService _pdf;

  ReportMetric _metric;
  late AnalyticsWindow _window;
  late Granularity _granularity;
  AnalyticsReport? _report;
  AppException? _error;
  bool _loading = true;
  bool _exporting = false;
  bool _disposed = false;
  int _ticket = 0;

  ReportMetric get metric => _metric;
  AnalyticsWindow get window => _window;
  Granularity get granularity => _granularity;
  AnalyticsReport? get report => _report;
  AppException? get error => _error;
  bool get loading => _loading;
  bool get exporting => _exporting;

  DateTime get now => _repo?.now() ?? DateTime.now();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load({bool force = false}) async {
    final repo = _repo;
    final ticket = ++_ticket;
    _loading = true;
    _error = null;
    _notify();
    if (repo == null) {
      _error = AppException.permission();
      _loading = false;
      _notify();
      return;
    }
    try {
      final r = await repo.report(_window, _granularity, force: force);
      if (ticket != _ticket) return;
      _report = r;
    } catch (e, st) {
      if (ticket != _ticket) return;
      _error = ErrorMapper.map(e, st);
    }
    _loading = false;
    _notify();
  }

  Future<void> refresh() => load(force: true);

  void setMetric(ReportMetric m) {
    if (m == _metric) return;
    _metric = m;
    _notify();
  }

  Future<void> setSpan(AnalyticsSpan span, {DateTime? from, DateTime? to}) {
    final next = AnalyticsWindow.of(span, now, from: from, to: to);
    if (next == _window && _report != null) return Future.value();
    _window = next;
    _granularity = next.preferred;
    return load();
  }

  Future<void> setGranularity(Granularity g) {
    if (g == _granularity || !_window.allowed.contains(g)) {
      return Future.value();
    }
    _granularity = g;
    return load();
  }

  Future<void> _run(Future<void> Function(AnalyticsReport r) job) async {
    final r = _report;
    if (r == null || _exporting) return;
    _exporting = true;
    _notify();
    try {
      await job(r);
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _exporting = false;
      _notify();
    }
  }

  Future<void> exportPdf() => _run((r) async {
    final bytes = await _pdf.adminReport(r, _metric);
    await _pdf.share(bytes, AnalyticsLogic.fileName(_metric, r.window, 'pdf'));
  });

  /// [origin] anchors the iPad share popover.
  Future<void> exportCsv({Rect? origin}) => _run(
    (r) => _pdf.shareCsv(
      r.csv(),
      AnalyticsLogic.fileName(_metric, r.window, 'csv'),
      origin: origin,
    ),
  );

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

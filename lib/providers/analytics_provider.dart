import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/analytics_models.dart';
import '../data/repositories/analytics_repository.dart';
import '../data/repositories/approval_repository.dart';
import '../data/services/report_pdf_service.dart';
import '../features/reports/logic/report_logic.dart';
import 'auth_provider.dart';

/// M28 — Admin Analytics (`/a/analytics`): KPIs, user growth, events by
/// department, live events and pending items. KPIs are cached 10 minutes
/// in the repository; live + pending are read fresh on every load.
class AnalyticsProvider extends ChangeNotifier {
  AnalyticsProvider({
    required this._auth,
    required this._repo,
    required this._approvals,
    this._pdf = const ReportPdfService(),
  }) {
    _period = ReportPeriod.of(ReportRange.thisMonth, now);
  }

  final AuthProvider _auth;
  final AnalyticsRepository? _repo;
  final ApprovalRepository _approvals;
  final ReportPdfService _pdf;

  static const liveLimit = 6;

  late ReportPeriod _period;
  AnalyticsOverview? _data;
  List<LiveEvent> _live = const [];
  int _approvalsPending = 0;
  int _refundsToday = 0;
  int _reported = 0;
  AppException? _error;
  bool _loading = true;
  bool _exporting = false;
  bool _disposed = false;
  int _ticket = 0;

  ReportPeriod get period => _period;
  AnalyticsOverview? get data => _data;
  List<LiveEvent> get live => _live;
  int get approvalsPending => _approvalsPending;
  int get refundsToday => _refundsToday;
  int get reported => _reported;
  AppException? get error => _error;
  bool get loading => _loading;
  bool get exporting => _exporting;

  /// The repository's clock (fixed in tests).
  DateTime get now => _repo?.now() ?? DateTime.now();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load({bool force = false}) async {
    final repo = _repo;
    final me = _auth.user?.uid;
    final ticket = ++_ticket;
    _loading = true;
    _error = null;
    _notify();
    if (repo == null || me == null) {
      _error = AppException.permission();
      _loading = false;
      _notify();
      return;
    }
    try {
      final r = await Future.wait<Object>([
        repo.overview(_period, force: force),
        _approvals.liveEvents(now, limit: liveLimit),
        _approvals.pendingCount(approver: me),
        _approvals.reapprovalCount(approver: me),
        repo.refundsToday(me),
        repo.reportedCount(),
      ]);
      if (ticket != _ticket) return;
      _data = r[0] as AnalyticsOverview;
      _live = r[1] as List<LiveEvent>;
      _approvalsPending = (r[2] as int) + (r[3] as int);
      _refundsToday = r[4] as int;
      _reported = r[5] as int;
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
    return load();
  }

  Future<List<ReportedQuestion>> reportedQuestions() async {
    final repo = _repo;
    if (repo == null) throw AppException.permission();
    return repo.reportedQuestions();
  }

  /// Builds the PDF and opens the share / save sheet.
  Future<void> export() async {
    final d = _data;
    if (d == null || _exporting) return;
    _exporting = true;
    _notify();
    try {
      final bytes = await _pdf.analytics(d);
      await _pdf.share(bytes, 'analytics-${d.period.key}.pdf');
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

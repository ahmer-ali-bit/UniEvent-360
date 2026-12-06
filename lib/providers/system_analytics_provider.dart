import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/constants/event_categories.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/analytics_models.dart';
import '../data/models/stats_models.dart';
import '../data/models/system_analytics_models.dart';
import '../data/repositories/admin_user_repository.dart';
import '../data/repositories/analytics_repository.dart';
import '../data/repositories/stats_repository.dart';
import '../data/repositories/system_analytics_repository.dart';
import '../data/services/report_pdf_service.dart';
import '../data/services/system_analytics_pdf_service.dart';
import '../features/analytics/logic/system_analytics_logic.dart';
import '../features/reports/logic/report_logic.dart';

/// M31 — System Analytics (`/system/analytics`). The Overview loads once
/// (KPIs, 12 months, departments, categories, leaders, quota); each other
/// tab loads its few extra counts the first time it opens.
class SystemAnalyticsProvider extends ChangeNotifier {
  SystemAnalyticsProvider({
    required this._repo,
    required this._analytics,
    required this._users,
    required this._stats,
    required this._viewer,
    this._tab = SystemTab.overview,
    this._pdf = const SystemAnalyticsPdfService(),
    this._share = const ReportPdfService(),
  }) {
    _period = ReportPeriod.of(ReportRange.thisMonth, now);
  }

  final SystemAnalyticsRepository? _repo;
  final AnalyticsRepository? _analytics;
  final AdminUserRepository? _users;
  final StatsRepository _stats;

  /// Signed-in admin (top money = only its own organizers, #11).
  final String _viewer;
  final SystemAnalyticsPdfService _pdf;
  final ReportPdfService _share;

  SystemTab _tab;
  late ReportPeriod _period;

  AnalyticsOverview? _overview;
  List<MonthStats> _months = const [];
  int _activeDay = 0;
  Map<String, int> _departments = const {};
  List<(String, int)> _categories = const [];
  TopPerformers _top = TopPerformers.empty;
  QuotaSnapshot? _quota;

  Map<UserRole, int>? _roles;
  int _activeWeek = 0;
  Map<EventStatus, int>? _statuses;
  Map<EventLevel, int>? _levels;
  GlobalStats? _global;

  bool _loading = true;
  AppException? _error;
  final Set<SystemTab> _extrasLoading = {};
  AppException? _extrasError;
  bool _exporting = false;
  bool _disposed = false;
  int _ticket = 0;

  SystemTab get tab => _tab;
  ReportPeriod get period => _period;
  AnalyticsOverview? get overview => _overview;
  List<MonthStats> get months => _months;
  int get activeDay => _activeDay;
  Map<String, int> get departments => _departments;

  /// Busiest first, empty categories dropped.
  List<(String, int)> get categories => SystemLogic.nonZero(_categories);
  TopPerformers get top => _top;
  QuotaSnapshot? get quota => _quota;
  Map<UserRole, int>? get roles => _roles;
  int get activeWeek => _activeWeek;
  Map<EventStatus, int>? get statuses => _statuses;
  Map<EventLevel, int>? get levels => _levels;
  GlobalStats? get global => _global;
  bool get loading => _loading;
  AppException? get error => _error;
  bool get extrasLoading => _extrasLoading.contains(_tab);
  AppException? get extrasError => _extrasError;
  bool get exporting => _exporting;

  bool get ready => _overview != null && _quota != null;
  int get totalUsers => _quota?.users ?? 0;
  List<(String, int)> get departmentRows =>
      SystemLogic.departments(_departments, totalUsers);

  /// The repository's clock (fixed in tests).
  DateTime get now => _repo?.now() ?? DateTime.now();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load({bool force = false}) async {
    final repo = _repo;
    final analytics = _analytics;
    final users = _users;
    final ticket = ++_ticket;
    _loading = true;
    _error = null;
    _notify();
    if (repo == null || analytics == null || users == null) {
      _error = AppException.permission();
      _loading = false;
      _notify();
      return;
    }
    try {
      final period = _period;
      final r = await Future.wait<Object>([
        analytics.overview(period, force: force),
        repo.months(force: force),
        users.countSignedInSince(now.subtract(const Duration(hours: 24))),
        repo.departments(force: force),
        Future.wait([
          for (final c in EventCategories.all)
            analytics.heldCount(period.start, period.end, category: c.id),
        ]),
        repo.top(viewer: _viewer, force: force),
        repo.quota(force: force),
      ]);
      if (ticket != _ticket) return;
      _overview = r[0] as AnalyticsOverview;
      _months = r[1] as List<MonthStats>;
      _activeDay = r[2] as int;
      _departments = r[3] as Map<String, int>;
      final cats = r[4] as List<int>;
      _categories = [
        for (final (i, c) in EventCategories.all.indexed) (c.label, cats[i]),
      ];
      _top = r[5] as TopPerformers;
      _quota = r[6] as QuotaSnapshot;
    } catch (e, st) {
      if (ticket != _ticket) return;
      _error = ErrorMapper.map(e, st);
    }
    _loading = false;
    _notify();
    if (_error == null) await _loadExtras(_tab, force: force);
  }

  Future<void> refresh() => load(force: true);

  Future<void> setTab(SystemTab t) async {
    if (t == _tab) return;
    _tab = t;
    _extrasError = null;
    _notify();
    if (ready) await _loadExtras(t);
  }

  Future<void> setRange(ReportRange range, {DateTime? from, DateTime? to}) {
    final next = ReportPeriod.of(range, now, from: from, to: to);
    if (next == _period && _overview != null) return Future.value();
    _period = next;
    _levels = null;
    return load();
  }

  /// Users: roles + weekly actives. Events: statuses + levels (period).
  /// Revenue: all-time totals. Overview / Firebase: nothing extra.
  Future<void> _loadExtras(SystemTab t, {bool force = false}) async {
    final repo = _repo;
    final analytics = _analytics;
    final users = _users;
    if (repo == null || analytics == null || users == null) return;
    final needed = switch (t) {
      SystemTab.users => force || _roles == null,
      SystemTab.events => force || _statuses == null || _levels == null,
      SystemTab.revenue => force || _global == null,
      SystemTab.overview || SystemTab.firebase => false,
    };
    if (!needed || _extrasLoading.contains(t)) return;
    _extrasLoading.add(t);
    _extrasError = null;
    _notify();
    try {
      switch (t) {
        case SystemTab.users:
          final r = await Future.wait<Object>([
            users.roleCounts(force: force),
            users.countSignedInSince(now.subtract(const Duration(days: 7))),
          ]);
          _roles = r[0] as Map<UserRole, int>;
          _activeWeek = r[1] as int;
        case SystemTab.events:
          final period = _period;
          final r = await Future.wait<Object>([
            repo.statuses(force: force),
            Future.wait([
              for (final l in EventLevel.values)
                analytics.heldCount(period.start, period.end, level: l),
            ]),
          ]);
          _statuses = r[0] as Map<EventStatus, int>;
          final n = r[1] as List<int>;
          _levels = {for (final (i, l) in EventLevel.values.indexed) l: n[i]};
        case SystemTab.revenue:
          _global = await _stats.fetchGlobal();
        case SystemTab.overview:
        case SystemTab.firebase:
          break;
      }
    } catch (e, st) {
      _extrasError = ErrorMapper.map(e, st);
    }
    _extrasLoading.remove(t);
    _notify();
  }

  Future<void> retryExtras() => _loadExtras(_tab, force: true);

  Future<void> _run(Future<void> Function() job) async {
    if (!ready || _exporting) return;
    _exporting = true;
    _notify();
    try {
      await job();
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _exporting = false;
      _notify();
    }
  }

  /// One-page summary PDF → share / save sheet.
  Future<void> exportPdf() => _run(() async {
    final at = now;
    final bytes = await _pdf.build(
      period: _period.label,
      overview: _overview!,
      activeUsers: _activeDay,
      months: _months,
      departments: departmentRows,
      categories: categories,
      top: _top,
      quota: _quota!,
      at: at,
    );
    await _share.share(bytes, SystemLogic.fileName(at, 'pdf'));
  });

  /// The 12-month table. [origin] anchors the iPad share popover.
  Future<void> exportCsv({Rect? origin}) => _run(
    () => _share.shareCsv(
      SystemLogic.csv(_months),
      SystemLogic.fileName(now, 'csv'),
      origin: origin,
    ),
  );

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

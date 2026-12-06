import 'dart:ui' show Rect;

import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/audit_log_model.dart';
import '../data/models/user_model.dart';
import '../data/repositories/audit_repository.dart';
import '../data/services/audit_pdf_service.dart';
import '../data/services/report_pdf_service.dart';
import '../features/audit/logic/audit_logic.dart';

/// M30 — Audit Logs: filters, monthly count, paginated timeline (20),
/// details look-ups and CSV / PDF export of the filtered range.
class AuditLogProvider extends ChangeNotifier {
  AuditLogProvider({
    required this._repo,
    DateTime Function()? clock,
    this._pdf = const AuditPdfService(),
    this._share = const ReportPdfService(),
  }) : _clock = clock ?? DateTime.now;

  final AuditRepository? _repo;
  final DateTime Function() _clock;
  final AuditPdfService _pdf;
  final ReportPdfService _share;

  AuditFilter _filter = const AuditFilter();
  List<AuditLogModel> _items = const [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _exporting = false;
  AppException? _error;
  int? _total;
  bool _disposed = false;
  int _ticket = 0;
  final Map<String, UserModel?> _users = {};
  final Set<String> _asked = {};

  AuditFilter get filter => _filter;
  List<AuditLogModel> get items => _items;
  bool get hasMore => _hasMore;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get exporting => _exporting;
  AppException? get error => _error;

  /// Logs matching the filter (null while counting / when it failed).
  int? get total => _total;
  DateTime get now => _clock();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    final repo = _repo;
    final ticket = ++_ticket;
    _loading = true;
    _error = null;
    _total = null;
    _notify();
    if (repo == null) {
      _error = AppException.permission();
      _loading = false;
      _notify();
      return;
    }
    final f = _filter;
    final at = now;
    repo
        .countLogs(f, now: at)
        .then((n) {
          if (ticket != _ticket) return;
          _total = n;
          _notify();
        })
        .catchError((Object _) {});
    try {
      final page = await repo.logs(f, now: at);
      if (ticket != _ticket) return;
      _items = page.items;
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
    } catch (e, st) {
      if (ticket != _ticket) return;
      _error = ErrorMapper.map(e, st);
      _items = const [];
      _hasMore = false;
    }
    _loading = false;
    _notify();
  }

  Future<void> refresh() => load();

  /// Infinite scroll: next 20.
  Future<void> loadMore() async {
    final repo = _repo;
    if (repo == null || !_hasMore || _loading || _loadingMore) return;
    final ticket = _ticket;
    _loadingMore = true;
    _notify();
    try {
      final page = await repo.logs(_filter, now: now, startAfter: _cursor);
      if (ticket != _ticket) return;
      _items = [..._items, ...page.items];
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
    } catch (e, st) {
      if (ticket != _ticket) return;
      _error = ErrorMapper.map(e, st);
      _hasMore = false;
    } finally {
      if (ticket == _ticket) _loadingMore = false;
      _notify();
    }
  }

  Future<void> _apply(AuditFilter next) {
    if (next == _filter) return Future.value();
    _filter = next;
    return load();
  }

  Future<void> setAction(AuditAction? a) => _apply(_filter.withAction(a));

  Future<void> setActor(AuditActor? a) => _apply(_filter.withActor(a));

  Future<void> setSpan(AuditSpan s, {DateTime? from, DateTime? to}) =>
      _apply(_filter.withSpan(s, from: from, to: to));

  Future<void> setSearch(String raw) =>
      _apply(_filter.withSearch(AuditSearch.parse(raw)));

  /// Back to "All · All Actors · This month", no search.
  Future<void> clear() => _apply(const AuditFilter());

  // ───────────────────────── Details ─────────────────────────

  /// Cached user (null = unknown or still loading).
  UserModel? userOf(String uid) => _users[uid];

  /// Reads a user once (actor / target email). Failures stay silent.
  Future<void> loadUser(String uid) async {
    final repo = _repo;
    if (repo == null || uid.isEmpty || !_asked.add(uid)) return;
    try {
      _users[uid] = await repo.user(uid);
      _notify();
    } catch (_) {
      _asked.remove(uid);
    }
  }

  /// Actor picker search.
  Future<List<UserModel>> staff(String raw) =>
      _repo?.staff(raw) ?? Future.value(const []);

  // ───────────────────────── Export ─────────────────────────

  /// Filters in words for the PDF header.
  String scopeLabel() {
    final f = _filter;
    return [
      if (f.searching) f.search.label else f.rangeLabel(now),
      f.action?.label ?? 'All actions',
      if (f.actor case final a?) 'by ${a.name}' else 'All actors',
    ].join(' · ');
  }

  Future<void> _run(Future<void> Function(List<AuditLogModel> logs) job) async {
    final repo = _repo;
    if (repo == null || _exporting) return;
    _exporting = true;
    _notify();
    try {
      await job(await repo.exportLogs(_filter, now: now));
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _exporting = false;
      _notify();
    }
  }

  Future<void> exportPdf() => _run((logs) async {
    final at = now;
    final bytes = await _pdf.build(
      logs,
      scope: scopeLabel(),
      total: _total ?? logs.length,
      at: at,
    );
    await _share.share(bytes, AuditLogic.fileName(at, 'pdf'));
  });

  /// [origin] anchors the iPad share popover.
  Future<void> exportCsv({Rect? origin}) => _run(
    (logs) => _share.shareCsv(
      AuditLogic.csv(logs),
      AuditLogic.fileName(now, 'csv'),
      origin: origin,
    ),
  );

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

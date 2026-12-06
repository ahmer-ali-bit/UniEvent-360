import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/audit_log_model.dart';
import '../data/models/export_models.dart';
import '../data/models/user_model.dart';
import '../data/repositories/report_export_repository.dart';
import '../data/services/report_export_service.dart';
import '../features/reports/logic/export_logic.dart';
import '../features/reports/logic/report_builders.dart';
import 'auth_provider.dart';

/// Steps shown in the progress dialog.
enum ExportStage {
  fetching('Fetching data'),
  building('Building report'),
  pdf('Building PDF'),
  csv('Building CSV'),
  saving('Saving file'),
  done('Done');

  const ExportStage(this.label);
  final String label;
}

/// M33 — Export Reports: choices, live estimate (`count()`), and the
/// generate pipeline fetch → build → PDF / CSV → save → audit log.
class ReportExportProvider extends ChangeNotifier {
  ReportExportProvider({
    required this._auth,
    required this._repo,
    this._service = const ReportExportService(),
    DateTime Function()? clock,
    this._debounce = const Duration(milliseconds: 450),
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final ReportExportRepository? _repo;
  final ReportExportService _service;
  final DateTime Function() _clock;
  final Duration _debounce;

  ExportType _type = ExportType.financial;
  ExportRange _range = ExportRange.lastMonth;
  DateTime? _from;
  DateTime? _to;
  ExportFormat _format = ExportFormat.pdf;
  ExportFilters _filters = const ExportFilters();

  int? _count;
  bool _counting = false;
  AppException? _countError;
  Timer? _timer;
  int _ticket = 0;

  bool _busy = false;
  ExportStage _stage = ExportStage.fetching;
  double _progress = 0;
  ExportResult? _last;
  bool _disposed = false;

  ExportType get type => _type;
  ExportRange get range => _range;
  DateTime? get from => _from;
  DateTime? get to => _to;
  ExportFormat get format => _format;
  ExportFilters get filters => _filters;
  DateTime get now => _clock();

  /// Docs of the main source (null while counting / on error).
  int? get count => _count;
  bool get counting => _counting;
  AppException? get countError => _countError;

  bool get busy => _busy;
  ExportStage get stage => _stage;
  double get progress => _progress;
  ExportResult? get last => _last;

  String? get customError => _range == ExportRange.custom
      ? ExportLogic.customError(_from, _to, now)
      : null;

  ExportWindow get window =>
      ExportLogic.window(_range, now, from: _from, to: _to);

  ExportQuery get query => ExportQuery(
    type: _type,
    window: window,
    format: _format,
    filters: _filters.only(_type.filters),
    viewer: _auth.user?.uid ?? '',
  );

  ExportEstimate get estimate =>
      ExportLogic.estimate(_type, _format, window, _count ?? 0);

  /// The export will hit the 2,000-doc cap.
  bool get willTruncate => (_count ?? 0) > ExportLogic.cap;

  bool get canGenerate => !_busy && customError == null && _repo != null;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ───────────────────────── Choices ─────────────────────────

  void load() => _recount(immediate: true);

  void setType(ExportType t) {
    if (t == _type) return;
    _type = t;
    _last = null;
    _changed();
  }

  void setRange(ExportRange r) {
    if (r == _range) return;
    if (r == ExportRange.custom && _from == null) {
      final w = window;
      _from = w.start;
      _to = w.lastDay;
    }
    _range = r;
    _changed();
  }

  void setCustom({DateTime? from, DateTime? to}) {
    _from = from ?? _from;
    _to = to ?? _to;
    _range = ExportRange.custom;
    _changed();
  }

  void setFormat(ExportFormat f) {
    if (f == _format) return;
    _format = f;
    _notify();
  }

  void setDepartments(Set<String> codes) {
    _filters = _filters.copyWith(departments: codes);
    _changed();
  }

  void setCategories(Set<String> ids) {
    _filters = _filters.copyWith(categories: ids);
    _changed();
  }

  /// Keeps the first [ExportLogic.maxOrganizers].
  void setOrganizers(Map<String, String> picked) {
    _filters = _filters.copyWith(
      organizers: Map.fromEntries(
        picked.entries.take(ExportLogic.maxOrganizers),
      ),
    );
    _changed();
  }

  void removeDepartment(String code) =>
      setDepartments({..._filters.departments}..remove(code));

  void removeCategory(String id) =>
      setCategories({..._filters.categories}..remove(id));

  void removeOrganizer(String uid) =>
      setOrganizers({..._filters.organizers}..remove(uid));

  Future<List<UserModel>> organizers(String raw) =>
      _repo?.organizers(raw) ?? Future.value(const []);

  void _changed() {
    _notify();
    _recount();
  }

  /// Debounced `count()` for the estimate and the truncation hint.
  void _recount({bool immediate = false}) {
    _timer?.cancel();
    final repo = _repo;
    final ticket = ++_ticket;
    if (repo == null || customError != null) {
      _count = null;
      _counting = false;
      _notify();
      return;
    }
    _counting = true;
    _countError = null;
    _notify();
    Future<void> run() async {
      try {
        final n = await repo.estimate(query);
        if (ticket != _ticket) return;
        _count = n;
      } catch (e, st) {
        if (ticket != _ticket) return;
        _count = null;
        _countError = ErrorMapper.map(e, st);
      }
      _counting = false;
      _notify();
    }

    if (immediate) {
      run();
    } else {
      _timer = Timer(_debounce, run);
    }
  }

  // ───────────────────────── Generate ─────────────────────────

  void _step(ExportStage s, double p) {
    _stage = s;
    _progress = p;
    _notify();
  }

  /// Fetch → build → files → save → audit. Throws [AppException].
  Future<ExportResult> generate() async {
    final repo = _repo;
    final user = _auth.user;
    if (repo == null || user == null) throw AppException.permission();
    if (customError case final e?) throw AppException.validation(e);
    if (_busy) throw AppException.validation('An export is already running');
    final q = query;
    _busy = true;
    _step(ExportStage.fetching, 0);
    try {
      final data = await repo.fetch(
        q,
        onProgress: (p) => _step(ExportStage.fetching, 0.6 * p),
      );
      _step(ExportStage.building, 0.65);
      final doc = ReportBuilder.of(
        q.type,
      ).build(data, by: '${user.name} (${user.role.label})', at: now);
      final files = <ExportFile>[];
      if (q.format.hasPdf) {
        _step(ExportStage.pdf, 0.72);
        files.add(
          ExportFile(
            name: ExportLogic.fileName(q.type, q.window, 'pdf'),
            mime: 'application/pdf',
            bytes: await _service.pdf(doc),
          ),
        );
      }
      if (q.format.hasCsv) {
        _step(ExportStage.csv, 0.86);
        files.add(
          ExportFile(
            name: ExportLogic.fileName(q.type, q.window, 'csv'),
            mime: 'text/csv',
            bytes: utf8.encode(_service.csv(doc)),
          ),
        );
      }
      _step(ExportStage.saving, 0.93);
      final result = ExportResult(
        files: await _service.save(files),
        rows: doc.rows,
        warning: doc.warning,
      );
      await repo.logExport(
        actor: AuditActor(uid: user.uid, name: user.name, role: user.role),
        query: q,
        result: result,
      );
      _last = result;
      _step(ExportStage.done, 1);
      return result;
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Share sheet / download of the files ([origin] anchors the iPad popover).
  Future<void> share(ExportResult r, {Rect? origin}) async {
    try {
      await _service.share(r.files, origin: origin);
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

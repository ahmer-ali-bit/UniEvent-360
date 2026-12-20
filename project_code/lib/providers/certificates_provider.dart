import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide count;
import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/booking_models.dart';
import '../data/models/event_model.dart';
import '../data/repositories/certificate_repository.dart';
import '../data/services/certificate_pdf_service.dart';
import '../features/certificates/logic/certificate_logic.dart';
import 'auth_provider.dart';

/// M14 — My Certificates: used tickets (20 per page) → their events →
/// one certificate per completed event, search, PDF download and the
/// profile's certificate count.
class CertificatesProvider extends ChangeNotifier {
  CertificatesProvider({
    required this._auth,
    required this._repo,
    this._pdf = const CertificatePdfService(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final CertificateRepository? _repo;
  final CertificatePdfService _pdf;
  final DateTime Function() _clock;

  final List<TicketModel> _tickets = [];
  final Map<String, EventModel?> _events = {};
  final Map<String, Uint8List> _files = {};
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  List<CertificateModel> _all = const [];
  bool _hasMore = true;
  bool _loading = true;
  bool _loadingMore = false;
  AppException? _error;
  String _query = '';
  String? _busyCode;
  int? _synced;
  int _gen = 0;
  bool _disposed = false;

  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  AppException? get error => _all.isEmpty ? _error : null;
  String get query => _query;
  String? get busyCode => _busyCode;
  List<CertificateModel> get all => _all;
  List<CertificateModel> get shown => CertificateLogic.search(_all, _query);
  String get countLabel =>
      CertificateLogic.countLabel(_all.length, more: _hasMore);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void start() => unawaited(refresh());

  /// First page again (events re-read too).
  Future<void> refresh() async {
    final repo = _repo;
    final uid = _auth.user?.uid;
    final gen = ++_gen;
    _tickets.clear();
    _events.clear();
    _cursor = null;
    _hasMore = repo != null && uid != null;
    _error = null;
    _loading = true;
    _notify();
    repo?.clearCache();
    var pages = 0;
    while (_hasMore &&
        pages < CertificateLogic.autoPages &&
        (pages == 0 || _all.length < CertificateLogic.fillTarget)) {
      if (!await _page(gen)) break;
      pages++;
    }
    if (gen != _gen) return;
    _loading = false;
    _notify();
  }

  /// Next page (end of the grid).
  Future<void> loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    _loadingMore = true;
    _notify();
    await _page(_gen);
    _loadingMore = false;
    _notify();
  }

  /// Returns false on error / outdated.
  Future<bool> _page(int gen) async {
    final repo = _repo;
    final uid = _auth.user?.uid;
    if (repo == null || uid == null) return false;
    try {
      final page = await repo.fetchUsed(uid, startAfter: _cursor);
      final events = await repo.fetchEvents(page.items.map((t) => t.eventId));
      if (gen != _gen || _disposed) return false;
      _tickets.addAll(page.items);
      _events.addAll(events);
      _cursor = page.lastDoc;
      _hasMore = page.hasMore;
      _error = null;
      _rebuild();
      _syncCount();
      return true;
    } catch (e) {
      if (gen != _gen) return false;
      _error = e is AppException ? e : ErrorMapper.map(e);
      return false;
    }
  }

  void _rebuild() {
    _all = CertificateLogic.build(
      tickets: _tickets,
      events: _events,
      holderName: _auth.user?.name ?? '',
      now: _clock(),
    );
  }

  /// Everything loaded → keep the Profile stat in step (1 write, only
  /// when it changed).
  void _syncCount() {
    final u = _auth.user, repo = _repo;
    final n = _all.length;
    if (u == null || repo == null || _hasMore) return;
    if (u.certificatesCount == n || _synced == n) return;
    _synced = n;
    unawaited(repo.syncCount(u.uid, n).catchError((Object _) {}));
  }

  void search(String q) {
    if (q == _query) return;
    _query = q;
    _notify();
  }

  /// PDF bytes (made once per certificate). Null while another is busy.
  Future<Uint8List?> pdf(CertificateModel c) async {
    final ready = _files[c.code];
    if (ready != null) return ready;
    if (_busyCode != null) return null;
    _busyCode = c.code;
    _notify();
    try {
      return _files[c.code] = await _pdf.build(c);
    } catch (_) {
      throw const AppException(
        'pdf',
        'Could not create the PDF. Please try again.',
      );
    } finally {
      _busyCode = null;
      _notify();
    }
  }

  Future<void> save(Uint8List bytes, CertificateModel c) => _pdf.save(bytes, c);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

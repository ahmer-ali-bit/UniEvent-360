import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/repositories/certificate_repository.dart';
import '../data/services/certificate_pdf_service.dart';
import '../features/certificates/logic/certificate_logic.dart';
import 'auth_provider.dart';

enum CertificateAction { download, share }

/// M14 — Certificate Preview (`/certificate/:ticketId`): checks the ticket
/// is mine, used and its event completed, then makes the PDF once (so
/// Share / Download keep working offline after the page loaded).
class CertificateProvider extends ChangeNotifier {
  CertificateProvider({
    required this._auth,
    required this._repo,
    required this.ticketId,
    this._pdf = const CertificatePdfService(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AuthProvider _auth;
  final CertificateRepository? _repo;
  final CertificatePdfService _pdf;
  final DateTime Function() _clock;
  final String ticketId;

  CertificateModel? _certificate;
  CertificateBlock? _block;
  AppException? _error;
  bool _loading = true;
  Future<Uint8List>? _file;
  CertificateAction? _busy;
  bool _disposed = false;

  CertificateModel? get certificate => _certificate;
  CertificateBlock? get block => _block;
  AppException? get error => _error;
  bool get loading => _loading;
  CertificateAction? get busy => _busy;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    final repo = _repo;
    final uid = _auth.user?.uid;
    _loading = true;
    _error = null;
    _block = null;
    _notify();
    if (repo == null || uid == null) {
      _block = CertificateBlock.notFound;
      _loading = false;
      _notify();
      return;
    }
    try {
      final t = await repo.ticket(ticketId);
      final e = t == null
          ? null
          : (await repo.fetchEvents([t.eventId]))[t.eventId];
      final why = CertificateLogic.block(
        ticket: t,
        event: e,
        uid: uid,
        now: _clock(),
      );
      if (why != null || t == null || e == null) {
        _block = why ?? CertificateBlock.notFound;
      } else {
        var pick = t;
        try {
          pick = CertificateLogic.pick(await repo.usedOf(uid, e.id)) ?? t;
        } catch (_) {
          // Offline: the opened ticket still names a valid certificate.
        }
        _certificate = CertificateLogic.of(pick, e, _auth.user?.name ?? '');
        _file = null;
        unawaited(file().then((_) {}, onError: (Object _) {}));
      }
    } catch (err) {
      _error = err is AppException ? err : ErrorMapper.map(err);
    }
    _loading = false;
    _notify();
  }

  /// The PDF (built once, then reused).
  Future<Uint8List> file() {
    final c = _certificate;
    if (c == null) {
      return Future.error(const AppException('pdf', 'Nothing to download.'));
    }
    final f = _file ??= _pdf.build(c);
    return f.catchError((Object _) {
      _file = null;
      throw const AppException(
        'pdf',
        'Could not create the PDF. Please try again.',
      );
    });
  }

  /// Runs [action] with the PDF; one action at a time.
  Future<bool> run(
    CertificateAction action,
    Future<void> Function(Uint8List bytes, CertificateModel c) use,
  ) async {
    final c = _certificate;
    if (c == null || _busy != null) return false;
    _busy = action;
    _notify();
    try {
      await use(await file(), c);
      return true;
    } finally {
      _busy = null;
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

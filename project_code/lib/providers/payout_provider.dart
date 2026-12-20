import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/payment_models.dart';
import '../data/repositories/payout_repository.dart';
import 'auth_provider.dart';

/// M07 — organizer edits where students send live payments.
class PayoutProvider extends ChangeNotifier {
  PayoutProvider({required this._auth, required PayoutRepository? repository})
    : _repo = repository;

  final AuthProvider _auth;
  final PayoutRepository? _repo;

  PayoutAccounts? _accounts;
  bool _loaded = false;
  bool _saving = false;
  AppException? _error;
  bool _disposed = false;

  PayoutAccounts? get accounts => _accounts;
  bool get loaded => _loaded;
  bool get saving => _saving;
  AppException? get error => _error;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    final uid = _auth.user?.uid;
    final repo = _repo;
    if (uid == null || repo == null) {
      _loaded = true;
      _notify();
      return;
    }
    _error = null;
    _notify();
    try {
      _accounts = await repo.fetch(uid);
      _loaded = true;
    } catch (e) {
      _error = ErrorMapper.map(e);
    }
    _notify();
  }

  /// Throws [AppException] on failure.
  Future<void> save({
    WalletAccount? jazzcash,
    WalletAccount? easypaisa,
    BankAccount? bank,
  }) async {
    final u = _auth.user;
    final repo = _repo;
    if (_saving || u == null || repo == null) return;
    _saving = true;
    _notify();
    try {
      final next = PayoutAccounts(
        organizerId: u.uid,
        organizerName: u.name.length > 60 ? u.name.substring(0, 60) : u.name,
        jazzcash: jazzcash,
        easypaisa: easypaisa,
        bank: bank,
      );
      await repo.save(next);
      _accounts = next;
    } finally {
      _saving = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

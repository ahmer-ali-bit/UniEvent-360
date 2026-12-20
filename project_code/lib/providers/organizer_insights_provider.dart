import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/audit_log_model.dart';
import '../data/models/user_model.dart';
import '../data/repositories/organizer_repository.dart';
import '../features/users/logic/organizer_logic.dart';
import 'auth_provider.dart';

/// M26 — "Suggested Users" + "Recent Promotions" of the Admin Users tab.
/// 2 small queries (5 users + 1 audit log); reloaded after a promotion.
class OrganizerInsightsProvider extends ChangeNotifier {
  OrganizerInsightsProvider({
    required this._auth,
    required OrganizerRepository? repository,
  }) : _repo = repository;

  final AuthProvider _auth;
  final OrganizerRepository? _repo;

  List<UserModel> _suggestions = const [];
  List<AuditLogModel> _latest = const [];
  bool _loaded = false;
  AppException? _error;
  int _generation = 0;
  bool _disposed = false;

  List<UserModel> get suggestions => _suggestions;

  /// Newest promotion by this admin (null = none yet).
  AuditLogModel? get latestPromotion => _latest.firstOrNull;
  bool get loaded => _loaded;
  AppException? get error => _error;

  bool get isAvailable {
    final uid = _auth.user?.uid;
    return _repo != null && uid != null && !uid.startsWith('demo-');
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    final repo = _repo;
    final uid = _auth.user?.uid;
    if (!isAvailable || repo == null || uid == null) return;
    final gen = ++_generation;
    try {
      final r = await Future.wait<Object>([
        repo.fetchSuggestions(),
        repo.fetchPromotions(uid),
      ]);
      final users = r[0] as List<UserModel>;
      final logs = r[1] as List<AuditLogModel>;
      if (gen != _generation) return;
      _suggestions = users;
      _latest = logs;
      _error = null;
    } catch (e, st) {
      if (gen != _generation) return;
      _error = ErrorMapper.map(e, st);
    } finally {
      if (gen == _generation) {
        _loaded = true;
        _notify();
      }
    }
  }

  /// "View All": this admin's latest promotions. Throws [AppException].
  Future<List<AuditLogModel>> allPromotions() async {
    final repo = _repo;
    final uid = _auth.user?.uid;
    if (repo == null || uid == null) return const [];
    try {
      return await repo.fetchPromotions(
        uid,
        limit: OrganizerLogic.promotionsLimit,
      );
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

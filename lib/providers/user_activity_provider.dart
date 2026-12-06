import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/user_model.dart';
import '../data/repositories/admin_user_repository.dart';
import '../features/users/logic/user_admin_logic.dart';

/// M29 — one user's profile + activity timeline (side panel / page).
class UserActivityProvider extends ChangeNotifier {
  UserActivityProvider({
    required AdminUserRepository? repository,
    required this.uid,
    UserModel? initial,
  }) : _repo = repository,
       _user = initial;

  final AdminUserRepository? _repo;
  final String uid;

  UserModel? _user;
  List<ActivityItem> _items = const [];
  bool _loading = false;
  bool _notFound = false;
  AppException? _error;
  bool _disposed = false;

  UserModel? get user => _user;
  List<ActivityItem> get items => _items;
  bool get loading => _loading;
  bool get notFound => _notFound;
  AppException? get error => _error;

  Future<void> load() async {
    final repo = _repo;
    if (repo == null) {
      _error = const AppException(
        'unavailable',
        'Sign in with a real Admin account to view activity.',
      );
      notifyListeners();
      return;
    }
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final user = await repo.fetchUser(uid);
      if (user == null) {
        _notFound = true;
      } else {
        _user = user;
        _items = UserAdminLogic.timeline(user, await repo.auditFor(user));
      }
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

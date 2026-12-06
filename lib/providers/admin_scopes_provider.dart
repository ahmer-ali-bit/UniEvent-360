import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/user_model.dart';
import '../data/repositories/admin_user_repository.dart';
import '../data/repositories/organizer_repository.dart';
import '../features/users/logic/scope_logic.dart';
import 'auth_provider.dart';

/// Filter chips of Admin Scopes.
enum ScopeFilter {
  all('All'),
  notSet('Not set'),
  department('Department'),
  faculty('Faculty');

  const ScopeFilter(this.label);
  final String label;
}

/// Super Admin — every Admin with its department / faculty and how many
/// organizers it manages. 2 queries per load (admins + organizers).
class AdminScopesProvider extends ChangeNotifier {
  AdminScopesProvider({
    required this._auth,
    required this._users,
    required this._organizers,
  });

  final AuthProvider _auth;
  final AdminUserRepository? _users;
  final OrganizerRepository? _organizers;

  List<UserModel> _admins = const [];
  Map<String, int> _managed = const {};
  ScopeFilter _filter = ScopeFilter.all;
  String _query = '';
  bool _loaded = false;
  bool _busy = false;
  AppException? _error;
  bool _disposed = false;

  bool get loaded => _loaded;
  bool get busy => _busy;
  AppException? get error => _error;
  ScopeFilter get filter => _filter;
  List<UserModel> get admins => _admins;

  bool get isAvailable {
    final uid = _auth.user?.uid;
    return _users != null && uid != null && !uid.startsWith('demo-');
  }

  int managedBy(String uid) => _managed[uid] ?? 0;

  int countOf(ScopeFilter f) => _admins.where((a) => _matches(a, f)).length;

  /// Filter + name / email search, "Not set" first.
  List<UserModel> get visible {
    final q = _query.toLowerCase();
    final list = [
      for (final a in _admins)
        if (_matches(a, _filter) &&
            (q.isEmpty ||
                a.name.toLowerCase().contains(q) ||
                a.email.contains(q)))
          a,
    ];
    int rank(UserModel a) => ScopeLogic.adminScope(a) == null ? 0 : 1;
    return list..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  static bool _matches(UserModel a, ScopeFilter f) {
    final s = ScopeLogic.adminScope(a);
    return switch (f) {
      ScopeFilter.all => true,
      ScopeFilter.notSet => s == null,
      ScopeFilter.department => s?.level == EventLevel.department,
      ScopeFilter.faculty => s?.level == EventLevel.faculty,
    };
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void setFilter(ScopeFilter f) {
    if (f == _filter) return;
    _filter = f;
    _notify();
  }

  void search(String q) {
    _query = q.trim();
    _notify();
  }

  Future<void> load() async {
    final users = _users;
    if (users == null || !isAvailable) return;
    _error = null;
    _notify();
    try {
      final r = await Future.wait<List<UserModel>>([
        users.fetchAdmins(),
        _organizers?.fetchOrganizers() ?? Future.value(const []),
      ]);
      _admins = r[0];
      final counts = <String, int>{};
      for (final o in r[1]) {
        if (o.managerId case final m?) counts[m] = (counts[m] ?? 0) + 1;
      }
      _managed = counts;
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    } finally {
      _loaded = true;
      _notify();
    }
  }

  /// Saves [scope] for [admin]. Throws [AppException].
  Future<void> setScope(UserModel admin, StaffScope scope) async {
    final users = _users;
    final actor = _auth.user;
    if (users == null || actor == null) throw AppException.permission();
    if (_busy) throw AppException.validation('Please wait…');
    _busy = true;
    _notify();
    try {
      await users.setScope(actor: actor, admin: admin, scope: scope);
      _admins = [
        for (final a in _admins)
          a.uid != admin.uid
              ? a
              : UserModel.fromMap({
                  ...a.toMap(),
                  'scopeLevel': scope.level.value,
                  'scopeCode': scope.code,
                }, a.uid),
      ];
    } catch (e, st) {
      throw ErrorMapper.map(e, st);
    } finally {
      _busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

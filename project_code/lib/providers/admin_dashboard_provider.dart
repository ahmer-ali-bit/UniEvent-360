import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../data/models/audit_log_model.dart';
import '../data/repositories/admin_user_repository.dart';
import '../data/repositories/approval_repository.dart';
import '../data/repositories/stats_repository.dart';
import '../features/users/logic/scope_logic.dart';
import '../features/users/logic/user_admin_logic.dart';
import 'auth_provider.dart';

/// M25 — Admin Dashboard: total users and this month's revenue
/// (university), plus the admin's OWN active + pending events, its 3
/// latest actions and up to 3 of its live events. About 25 reads per
/// refresh (counts are aggregations).
class AdminDashboardProvider extends ChangeNotifier {
  AdminDashboardProvider({
    required this._auth,
    required this._approvals,
    required this._stats,
    required this._users,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _approvals.revision.addListener(load);
  }

  final AuthProvider _auth;
  final ApprovalRepository _approvals;
  final StatsRepository _stats;
  final AdminUserRepository? _users;
  final DateTime Function() _clock;

  int? _totalUsers;
  int? _activeEvents;
  int? _pending;
  int? _revenue;
  List<AuditLogModel> _recent = const [];
  List<LiveEvent> _live = const [];
  bool _loaded = false;
  bool _loading = false;
  AppException? _error;
  bool _disposed = false;

  int? get totalUsers => _totalUsers;
  int? get activeEvents => _activeEvents;
  int? get pending => _pending;
  int? get revenue => _revenue;
  List<AuditLogModel> get recent => _recent;
  List<LiveEvent> get live => _live;
  bool get loaded => _loaded;
  AppException? get error => _error;

  /// Department / faculty this admin approves for (null = not set yet).
  StaffScope? get scope => switch (_auth.user) {
    final u? => ScopeLogic.adminScope(u),
    null => null,
  };

  /// Null repository = Firebase not connected (preview mode).
  bool get isAvailable => _users != null;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load({bool force = false}) async {
    final users = _users;
    final me = _auth.user?.uid;
    if (users == null || me == null || _loading) return;
    _loading = true;
    _error = null;
    _notify();
    try {
      final now = _clock();
      final r = await Future.wait<Object>([
        users.roleCounts(force: force),
        _approvals.activeCount(now, approver: me),
        _approvals.pendingCount(approver: me),
        _stats.monthRevenue(now),
        users.recentAudit(actorId: me),
        _approvals.liveEvents(now, approver: me),
      ]);
      _totalUsers = OverviewLogic.total(r[0] as Map<UserRole, int>);
      _activeEvents = r[1] as int;
      _pending = r[2] as int;
      _revenue = r[3] as int;
      _recent = r[4] as List<AuditLogModel>;
      _live = r[5] as List<LiveEvent>;
      _loaded = true;
    } catch (e, st) {
      _error = ErrorMapper.map(e, st);
    } finally {
      _loading = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _approvals.revision.removeListener(load);
    super.dispose();
  }
}

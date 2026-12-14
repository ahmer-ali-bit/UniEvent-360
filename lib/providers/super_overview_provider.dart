import 'package:flutter/foundation.dart';

import '../core/constants/enums.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../core/utils/date_utils.dart';
import '../data/models/audit_log_model.dart';
import '../data/models/stats_models.dart';
import '../data/repositories/admin_user_repository.dart';
import '../data/repositories/approval_repository.dart';
import '../data/repositories/stats_repository.dart';
import '../features/analytics/logic/system_analytics_logic.dart';
import '../features/users/logic/user_admin_logic.dart';

/// M29 — Super Admin Overview numbers. Everything is `count()` queries,
/// two stats docs and 5 audit logs → about 18 reads per refresh.
class SuperOverviewProvider extends ChangeNotifier {
  SuperOverviewProvider({
    required AdminUserRepository? users,
    required StatsRepository stats,
    ApprovalRepository? approvals,
    DateTime Function()? clock,
  }) : _users = users,
       _stats = stats,
       _approvals = approvals,
       _clock = clock ?? DateTime.now;

  final AdminUserRepository? _users;
  final StatsRepository _stats;

  /// Null in the preview / test wiring: the workflow strip then shows zeros
  /// instead of hiding, so the layout never jumps between environments.
  final ApprovalRepository? _approvals;
  final DateTime Function() _clock;

  Map<UserRole, int> _roleCounts = const {};
  int _activeToday = 0;
  int _supportWaiting = 0;
  int _pendingEvents = 0;
  int _changeRequests = 0;
  int _liveEvents = 0;
  GlobalStats? _global;
  DailyStats? _today;
  List<AuditLogModel> _recent = const [];
  bool _loading = false;
  bool _loaded = false;
  DateTime? _snapshotAt;
  AppException? _error;
  bool _disposed = false;

  Map<UserRole, int> get roleCounts => _roleCounts;
  int get totalUsers => OverviewLogic.total(_roleCounts);
  int get activeToday => _activeToday;
  int get supportWaiting => _supportWaiting;

  /// Events waiting for an approval decision.
  int get pendingEvents => _pendingEvents;

  /// Approved events with a postpone / cancel request pending a decision.
  int get changeRequests => _changeRequests;

  /// Approved / postponed events that have not ended yet.
  int get liveEvents => _liveEvents;

  int get totalEvents => _global?.totalEvents ?? 0;

  /// True when the approval repository is wired (Firebase is up), so the
  /// workflow strip can tell "0 waiting" from "not measured".
  bool get hasWorkflow => _approvals != null;

  /// Real money only (online + cash). Sandbox payments are excluded.
  int get revenue => (_global?.revenueLive ?? 0) + (_global?.revenueCash ?? 0);
  List<AuditLogModel> get recent => _recent;
  bool get loading => _loading;
  bool get loaded => _loaded;

  /// When the current numbers were read — the health hero shows it, so a
  /// stale page never looks live.
  DateTime get snapshotAt => _snapshotAt ?? _clock();
  AppException? get error => _error;
  bool get isAvailable => _users != null;

  double get storageMb => OverviewLogic.estimatedStorageMb(
    users: totalUsers,
    events: totalEvents,
    bookings: _global?.totalBookings ?? 0,
  );

  /// Today's estimated Firestore writes (M31 formula).
  int get writesToday => _today == null ? 0 : QuotaLogic.writes(_today!);

  /// Worst of writes / storage / auth against the Spark limits.
  QuotaLevel get quotaLevel => QuotaLogic.overall([
    writesToday / QuotaLogic.writesPerDay,
    storageMb / QuotaLogic.storageMb,
    totalUsers / QuotaLogic.authMau,
  ]);

  Future<void> load({bool force = false}) async {
    final repo = _users;
    if (repo == null || _loading) return;
    _loading = true;
    _error = null;
    if (!_disposed) notifyListeners();
    try {
      final approvals = _approvals;
      final r = await Future.wait<Object>([
        repo.roleCounts(force: force),
        repo.countSignedInSince(DateUtilsX.startOfDayPkt(_clock())),
        repo.countSupportWaiting(),
        _stats.fetchGlobal(),
        repo.recentAudit(limit: 5),
        _stats.fetchDay(_clock()),
        // The workflow strip is part of the same snapshot: if these are
        // fetched separately the hero and the pipeline can disagree.
        if (approvals != null) ...[
          approvals.pendingCount(),
          approvals.reapprovalCount(),
          approvals.activeCount(_clock()),
        ],
      ]);
      _roleCounts = r[0] as Map<UserRole, int>;
      _activeToday = r[1] as int;
      _supportWaiting = r[2] as int;
      _global = r[3] as GlobalStats;
      _recent = r[4] as List<AuditLogModel>;
      _today = r[5] as DailyStats;
      _snapshotAt = _clock();
      if (approvals != null) {
        _pendingEvents = r[6] as int;
        _changeRequests = r[7] as int;
        _liveEvents = r[8] as int;
      }
      _loaded = true;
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

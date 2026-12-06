import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/app_constants.dart';
import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/router/route_names.dart';
import '../../core/utils/roll_number_parser.dart';
import '../../features/notifications/logic/notification_logic.dart';
import '../../features/users/logic/scope_logic.dart';
import '../../features/users/logic/user_admin_logic.dart';
import '../models/audit_log_model.dart';
import '../models/user_model.dart';
import '../services/staff_account_service.dart';
import 'audit_repository.dart';
import 'base_repository.dart';
import 'notification_repository.dart';

/// Form data of a new staff account (M29).
class NewStaffAccount {
  const NewStaffAccount({
    required this.name,
    required this.email,
    required this.role,
    required this.password,
    this.phone = '',
    this.department = '',
    this.scope,
  });

  final String name;
  final String email;
  final String phone;
  final UserRole role;
  final String password;

  /// Typed department ('' = none). A roll-number email's own department
  /// always wins; a known IUB name / code fills the codes.
  final String department;

  /// Approval scope of a new Admin (null = set later in Admin Scopes).
  final StaffScope? scope;
}

/// M29 — User Management for Admin + Super Admin.
///
/// Every change is ONE batch: the user doc + an audit log + a
/// notification, so they are saved together or not at all. Rules in
/// `firestore.rules` enforce the same hierarchy as [UserAdminLogic].
class AdminUserRepository extends BaseRepository {
  AdminUserRepository({
    super.firestore,
    AuditRepository? audit,
    NotificationRepository? notifications,
    this._accounts,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _audit = audit ?? AuditRepository(firestore: firestore),
       _notifications =
           notifications ?? NotificationRepository(firestore: firestore);

  final AuditRepository _audit;
  final NotificationRepository _notifications;
  final StaffAccountService? _accounts;
  final DateTime Function() _clock;

  Map<UserRole, int>? _roleCounts;
  DateTime? _roleCountsAt;

  /// user doc + audit + notification.
  static const int _writesPerUser = 3;

  CollectionReference<Map<String, dynamic>> get _users =>
      db.collection(FirestorePaths.users);

  static UserModel _user(Map<String, dynamic> m, String id) =>
      UserModel.fromMap(m, id);

  static AuditActor _actor(UserModel u) =>
      AuditActor(uid: u.uid, name: u.name, role: u.role);

  // ───────────────────────── Read ─────────────────────────

  /// Indexes: (role|isActive…, createdAt DESC) and (role|isActive…,
  /// searchName). Email / roll search = equality only (no index needed).
  Query<Map<String, dynamic>> _query(UserFilter f, DateTime monthStart) {
    Query<Map<String, dynamic>> q = _users;
    final role = f.role;
    if (role != null) q = q.where('role', isEqualTo: role.value);
    final active = f.status.isActive;
    if (active != null) q = q.where('isActive', isEqualTo: active);
    final v = f.search.value;
    switch (f.search.kind) {
      case UserSearchKind.none:
        if (f.thisMonth) {
          q = q.where(
            'createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(monthStart),
          );
        }
        return q.orderBy('createdAt', descending: true);
      case UserSearchKind.name:
        return q
            .where('searchName', isGreaterThanOrEqualTo: v)
            .where('searchName', isLessThan: '$v\uf8ff')
            .orderBy('searchName');
      case UserSearchKind.email:
        return q.where('email', isEqualTo: v);
      case UserSearchKind.roll:
        return q.where('rollNumber', isEqualTo: v);
    }
  }

  Future<PageResult<UserModel>> fetchUsers(
    UserFilter filter, {
    required DateTime monthStart,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => fetchPage(
    query: _query(filter, monthStart),
    fromMap: _user,
    startAfter: startAfter,
    limit: UserAdminLogic.pageSize,
  );

  /// Total for the current filter (search ignores "This Month").
  Future<int> countUsers(UserFilter filter, {required DateTime monthStart}) =>
      count(_query(filter, monthStart));

  /// Up to [UserAdminLogic.exportMax] users for the CSV export.
  Future<List<UserModel>> fetchForExport(
    UserFilter filter, {
    required DateTime monthStart,
  }) => safeCall(() async {
    final out = <UserModel>[];
    DocumentSnapshot<Map<String, dynamic>>? after;
    final base = _query(filter, monthStart);
    while (out.length < UserAdminLogic.exportMax) {
      var q = base;
      if (after != null) q = q.startAfterDocument(after);
      final s = await q.limit(500).get();
      out.addAll([for (final d in s.docs) _user(d.data(), d.id)]);
      if (s.docs.length < 500) break;
      after = s.docs.last;
    }
    return [
      for (final u in out.take(UserAdminLogic.exportMax))
        if (filter.matches(u, monthStart)) u,
    ];
  });

  Future<UserModel?> fetchUser(String uid) => safeCall(() async {
    final s = await _users.doc(uid).get();
    final data = s.data();
    return data == null ? null : _user(data, s.id);
  });

  /// Users per role (5 `count()` queries, run together). Cached for
  /// [UserAdminLogic.countsTtl] to save reads; role changes clear it.
  Future<Map<UserRole, int>> roleCounts({bool force = false}) =>
      safeCall(() async {
        final at = _roleCountsAt;
        final cached = _roleCounts;
        if (!force &&
            cached != null &&
            at != null &&
            _clock().difference(at) < UserAdminLogic.countsTtl) {
          return cached;
        }
        final counts = await Future.wait([
          for (final r in UserRole.values)
            count(_users.where('role', isEqualTo: r.value)),
        ]);
        _roleCountsAt = _clock();
        return _roleCounts = {
          for (var i = 0; i < UserRole.values.length; i++)
            UserRole.values[i]: counts[i],
        };
      });

  Future<int> countSignedInSince(DateTime since) => count(
    _users.where(
      'lastLoginAt',
      isGreaterThanOrEqualTo: Timestamp.fromDate(since),
    ),
  );

  Future<int> countJoinedSince(DateTime since) => count(
    _users.where(
      'createdAt',
      isGreaterThanOrEqualTo: Timestamp.fromDate(since),
    ),
  );

  /// Support chats waiting for a staff reply.
  Future<int> countSupportWaiting() => count(
    db
        .collection(FirestorePaths.supportChats)
        .where('unreadForStaff', isGreaterThan: 0),
  );

  /// Latest audit logs (only [actorId]'s when given).
  /// Index: actorId ASC, createdAt DESC.
  Future<List<AuditLogModel>> recentAudit({int limit = 3, String? actorId}) =>
      safeCall(() async {
        Query<Map<String, dynamic>> q = db.collection(FirestorePaths.auditLogs);
        if (actorId != null) q = q.where('actorId', isEqualTo: actorId);
        final s = await q
            .orderBy('createdAt', descending: true)
            .limit(limit)
            .get();
        return [for (final d in s.docs) AuditLogModel.fromMap(d.data(), d.id)];
      });

  /// Every Admin (max 100), newest first. Index: role ASC, createdAt DESC.
  Future<List<UserModel>> fetchAdmins() => safeCall(() async {
    final s = await _users
        .where('role', isEqualTo: UserRole.admin.value)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get();
    return [for (final d in s.docs) _user(d.data(), d.id)];
  });

  /// Audit logs ABOUT the user (+ BY them when they are staff).
  /// Index: targetId ASC, createdAt DESC (actorId one exists already).
  Future<List<AuditLogModel>> auditFor(UserModel user) => safeCall(() async {
    final col = db.collection(FirestorePaths.auditLogs);
    Future<List<AuditLogModel>> by(String field) async {
      final s = await col
          .where(field, isEqualTo: user.uid)
          .orderBy('createdAt', descending: true)
          .limit(UserAdminLogic.activityLimit)
          .get();
      return [for (final d in s.docs) AuditLogModel.fromMap(d.data(), d.id)];
    }

    final staff = user.role.rank >= UserRole.organizer.rank;
    final lists = await Future.wait([by('targetId'), if (staff) by('actorId')]);
    final seen = <String>{};
    return [
      for (final list in lists)
        for (final l in list)
          if (seen.add(l.id)) l,
    ];
  });

  // ───────────────────────── Write ─────────────────────────

  /// Runs [write] for every target, in batches under the 500-write limit.
  Future<void> _inBatches(
    List<UserModel> targets,
    void Function(WriteBatch batch, UserModel target) write,
  ) async {
    const per = AppConstants.batchLimit ~/ _writesPerUser;
    for (var i = 0; i < targets.length; i += per) {
      final batch = db.batch();
      for (final t in targets.skip(i).take(per)) {
        write(batch, t);
      }
      await batch.commit();
    }
  }

  String? _clean(String? reason) {
    final r = reason?.trim() ?? '';
    return r.isEmpty ? null : r;
  }

  Future<void> changeRole({
    required UserModel actor,
    required List<UserModel> targets,
    required UserRole role,
    String? reason,
  }) => safeCall(() async {
    final note = NotificationFactory.roleChanged(role);
    _roleCounts = null;
    await _inBatches(targets, (batch, t) {
      batch.update(_users.doc(t.uid), {
        'role': role.value,
        // M26 — "Since Oct 2026" on the All Organizers list.
        if (role == UserRole.organizer)
          'organizerSince': FieldValue.serverTimestamp(),
        // Organizer → managed by the actor; everyone else → no scope.
        ...ScopeLogic.fieldsFor(role, actor),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _audit.addToBatch(
        batch,
        actor: _actor(actor),
        action: AuditAction.roleChanged,
        targetType: 'user',
        targetId: t.uid,
        targetName: t.name,
        oldValue: t.role.value,
        newValue: role.value,
        reason: _clean(reason),
        meta: {'email': t.email},
      );
      _notifications.addToBatch(
        batch,
        userId: t.uid,
        title: note.title,
        body: note.body,
        type: note.type,
        category: note.category,
        route: note.route,
        createdBy: actor.uid,
      );
    });
  });

  /// Super Admin → which department / faculty an Admin approves for.
  Future<void> setScope({
    required UserModel actor,
    required UserModel admin,
    required StaffScope scope,
  }) => safeCall(() async {
    final batch = db.batch();
    batch.update(_users.doc(admin.uid), {
      ...ScopeLogic.fieldsFor(UserRole.admin, actor, scope: scope),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _audit.addToBatch(
      batch,
      actor: _actor(actor),
      action: AuditAction.roleChanged,
      targetType: 'user',
      targetId: admin.uid,
      targetName: admin.name,
      oldValue: admin.role.value,
      newValue: admin.role.value,
      reason: 'Scope: ${scope.name}',
      meta: {'email': admin.email, 'scopeCode': scope.code},
    );
    _notifications.addToBatch(
      batch,
      userId: admin.uid,
      title: 'Your Admin Scope',
      body: 'You now approve events of ${scope.name}.',
      type: NotificationTypes.roleChanged,
      category: NotificationCategory.system,
      route: RouteNames.adminApprovals,
      createdBy: actor.uid,
    );
    await batch.commit();
  });

  /// Deactivated users are signed out at once (live profile listener).
  Future<void> setActive({
    required UserModel actor,
    required List<UserModel> targets,
    required bool active,
    String? reason,
  }) => safeCall(() async {
    final note = NotificationFactory.accountReactivated();
    await _inBatches(targets, (batch, t) {
      batch.update(_users.doc(t.uid), {
        'isActive': active,
        'statusReason': active ? null : _clean(reason),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _audit.addToBatch(
        batch,
        actor: _actor(actor),
        action: active
            ? AuditAction.userReactivated
            : AuditAction.userDeactivated,
        targetType: 'user',
        targetId: t.uid,
        targetName: t.name,
        oldValue: t.isActive,
        newValue: active,
        reason: _clean(reason),
        meta: {'email': t.email},
      );
      if (active) {
        _notifications.addToBatch(
          batch,
          userId: t.uid,
          title: note.title,
          body: note.body,
          type: note.type,
          category: note.category,
          route: note.route,
          createdBy: actor.uid,
        );
      }
    });
  });

  /// Login (helper Firebase app) → profile + audit + welcome notification
  /// in one batch. If the batch fails, the new login is removed again.
  Future<UserModel> createAccount({
    required UserModel actor,
    required NewStaffAccount data,
  }) => safeCall(() async {
    final accounts = _accounts;
    if (accounts == null) {
      throw StateError('Account creation needs Firebase');
    }
    if (data.role == UserRole.organizer &&
        !ScopeLogic.canManageOrganizers(actor)) {
      throw AppException.validation(
        'Your admin scope is not set yet — ask a Super Admin.',
      );
    }
    final email = data.email.trim().toLowerCase();
    final problem = UserAdminLogic.staffEmailError(
      email,
      role: data.role,
      actor: actor,
    );
    if (problem != null) throw AppException.validation(problem);
    final roll = RollNumberParser.fromEmail(email)?.normalized;
    if (roll != null &&
        (await db.doc(FirestorePaths.rollNumber(roll)).get()).exists) {
      throw const AppException(
        'roll-taken',
        'This student already has an account — find them in Users and '
            'change their role',
      );
    }
    final name = data.name.trim();
    final uid = await accounts.createLogin(
      email: email,
      password: data.password,
      name: name,
    );
    final d = UserAdminLogic.departmentFor(email, data.department);
    final typed = UserAdminLogic.cleanText(data.department);
    final base = UserModel(
      uid: uid,
      name: name,
      searchName: name.toLowerCase(),
      email: email,
      phone: data.phone,
      rollNumber: roll,
      departmentCode: d?.code,
      departmentName: d?.name ?? (typed.isEmpty ? null : typed),
      facultyCode: d?.facultyCode,
      facultyName: d?.facultyName,
      role: data.role,
      createdBy: actor.uid,
      mustChangePassword: true,
    );
    final map = {
      ...base.toMap(),
      ...ScopeLogic.fieldsFor(data.role, actor, scope: data.scope),
    };
    final user = UserModel.fromMap(map, uid);
    final note = NotificationFactory.welcomeStaff(data.role);
    _roleCounts = null;
    try {
      final batch = db.batch();
      batch.set(_users.doc(uid), {
        ...map,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (roll != null) {
        // One account per roll number (same lock as student sign-up).
        batch.set(db.doc(FirestorePaths.rollNumber(roll)), {
          'uid': uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      _audit.addToBatch(
        batch,
        actor: _actor(actor),
        action: AuditAction.accountCreated,
        targetType: 'user',
        targetId: uid,
        targetName: name,
        newValue: data.role.value,
        meta: {'email': email},
      );
      _notifications.addToBatch(
        batch,
        userId: uid,
        title: note.title,
        body: note.body,
        type: note.type,
        category: note.category,
        route: note.route,
        createdBy: actor.uid,
      );
      await batch.commit();
    } catch (_) {
      await accounts.discard();
      rethrow;
    }
    await accounts.finish();
    return user;
  });
}

import 'dart:math' as math;

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/constants/permissions.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/roll_number_parser.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/audit_log_model.dart';
import '../../../data/models/user_model.dart';
import 'scope_logic.dart';

/// How the search box text is matched (detected automatically).
enum UserSearchKind { none, name, email, roll }

/// Status chip of User Management.
enum UserStatusFilter {
  all('All'),
  active('Active'),
  deactivated('Deactivated');

  const UserStatusFilter(this.label);
  final String label;

  bool? get isActive => switch (this) {
    all => null,
    active => true,
    deactivated => false,
  };
}

/// Search box text → what to query.
class UserSearch {
  const UserSearch(this.kind, this.value);

  final UserSearchKind kind;

  /// Normalized value: lower-case name / email, upper-case roll number.
  final String value;

  static const none = UserSearch(UserSearchKind.none, '');

  factory UserSearch.parse(String raw) {
    final q = raw.trim();
    if (q.isEmpty) return none;
    if (q.contains('@')) {
      return UserSearch(UserSearchKind.email, q.toLowerCase());
    }
    final roll = RollNumberParser.parse(q);
    if (roll != null) return UserSearch(UserSearchKind.roll, roll.normalized);
    return UserSearch(UserSearchKind.name, q.toLowerCase());
  }

  String get label => switch (kind) {
    UserSearchKind.none => '',
    UserSearchKind.name => 'Name starts with "$value"',
    UserSearchKind.email => 'Email is $value',
    UserSearchKind.roll => 'Roll number is $value',
  };
}

/// Every filter of the User Management list.
class UserFilter {
  const UserFilter({
    this.role,
    this.status = UserStatusFilter.all,
    this.thisMonth = false,
    this.search = UserSearch.none,
  });

  /// Null = all roles.
  final UserRole? role;
  final UserStatusFilter status;
  final bool thisMonth;
  final UserSearch search;

  bool get isDefault =>
      role == null &&
      status == UserStatusFilter.all &&
      !thisMonth &&
      search.kind == UserSearchKind.none;

  UserFilter copyWith({
    UserRole? Function()? role,
    UserStatusFilter? status,
    bool? thisMonth,
    UserSearch? search,
  }) => UserFilter(
    role: role == null ? this.role : role(),
    status: status ?? this.status,
    thisMonth: thisMonth ?? this.thisMonth,
    search: search ?? this.search,
  );

  /// Client-side check (search results can't combine two range filters).
  bool matches(UserModel u, DateTime monthStart) {
    if (role != null && u.role != role) return false;
    final active = status.isActive;
    if (active != null && u.isActive != active) return false;
    // No createdAt yet = server time still pending = just created.
    if (thisMonth && (u.createdAt?.isBefore(monthStart) ?? false)) {
      return false;
    }
    return true;
  }
}

/// Actions on one or many users.
enum UserAction {
  promoteAdmin('Promote to Admin', 'promoted'),
  makeOrganizer('Make Organizer', 'made Organizer'),
  demote('Demote to Student', 'demoted'),
  changeRole('Change role', 'updated'),
  deactivate('Deactivate', 'deactivated'),
  reactivate('Reactivate', 'reactivated');

  const UserAction(this.label, this.pastTense);
  final String label;
  final String pastTense;

  /// New role this action gives ([picked] = Change role choice).
  UserRole? roleFor(UserRole? picked) => switch (this) {
    promoteAdmin => UserRole.admin,
    makeOrganizer => UserRole.organizer,
    demote => UserRole.student,
    changeRole => picked,
    deactivate || reactivate => null,
  };
}

/// Result of checking a bulk action: who it applies to, who is skipped.
class BulkPlan {
  const BulkPlan(this.valid, this.skipped);
  final List<UserModel> valid;
  final List<UserModel> skipped;
}

/// Pure rules for M29 (unit-tested). Who may do what lives in
/// [Permissions]; this adds the per-user checks and texts.
abstract final class UserAdminLogic {
  static const int pageSize = 20;
  static const int exportMax = 2000;
  static const int reasonMax = 200;
  static const int activityLimit = 20;

  /// Role-count cache of the Overview.
  static const Duration countsTtl = Duration(minutes: 5);

  /// First instant of the current PKT month.
  static DateTime monthStart(DateTime now) {
    final p = DateUtilsX.toPkt(now);
    return DateUtilsX.fromPkt(p.year, p.month, 1);
  }

  /// Staff member who owns [u]'s role: its creator, else the admin who
  /// appointed it (null = anyone the hierarchy allows).
  static String? ownerOf(UserModel u) => u.createdBy ?? u.managerId;

  /// Only the owner may change or deactivate an owned account.
  static bool owns(UserModel actor, UserModel target) =>
      switch (ownerOf(target)) {
        null => true,
        final o => o == actor.uid,
      };

  /// Shown instead of actions when someone else owns [target].
  static String? ownerLock(UserModel actor, UserModel target) {
    if (owns(actor, target)) return null;
    final who = ownerOf(target) == target.managerId ? target.managerName : null;
    return 'Only ${who ?? 'its creator'} can change this account';
  }

  /// May [actor] change [target] to [to]? Organizers can only be made
  /// by a Super Admin or an Admin whose scope is set; owned accounts
  /// only by their owner.
  static bool canSetRole(UserModel actor, UserModel target, UserRole to) =>
      owns(actor, target) &&
      Permissions.canChangeRole(
        actor: actor.role,
        from: target.role,
        to: to,
        isSelf: actor.uid == target.uid,
      ) &&
      (to != UserRole.organizer || ScopeLogic.canManageOrganizers(actor));

  /// May [actor] deactivate / reactivate [target]? (Same hierarchy as
  /// roles: Admin manages everyone below Admin; Super Admin also Admins.)
  static bool canSetActive(UserModel actor, UserModel target) =>
      owns(actor, target) &&
      Permissions.isStaff(actor.role) &&
      actor.uid != target.uid &&
      Permissions.assignableRoles(actor.role).contains(target.role);

  /// Roles [actor] may give [target] (empty = no role menu).
  static List<UserRole> rolesFor(UserModel actor, UserModel target) => [
    for (final r in UserRole.values)
      if (canSetRole(actor, target, r)) r,
  ];

  static bool allowed(
    UserModel actor,
    UserModel target,
    UserAction action, {
    UserRole? role,
  }) => switch (action) {
    UserAction.promoteAdmin => canSetRole(actor, target, UserRole.admin),
    UserAction.makeOrganizer => canSetRole(actor, target, UserRole.organizer),
    UserAction.demote =>
      target.role == UserRole.organizer &&
          canSetRole(actor, target, UserRole.student),
    UserAction.changeRole => role != null && canSetRole(actor, target, role),
    UserAction.deactivate => target.isActive && canSetActive(actor, target),
    UserAction.reactivate => !target.isActive && canSetActive(actor, target),
  };

  static BulkPlan plan(
    UserModel actor,
    Iterable<UserModel> targets,
    UserAction action, {
    UserRole? role,
  }) {
    final valid = <UserModel>[], skipped = <UserModel>[];
    for (final t in targets) {
      (allowed(actor, t, action, role: role) ? valid : skipped).add(t);
    }
    return BulkPlan(valid, skipped);
  }

  /// "2 promoted, 1 skipped".
  static String resultText(UserAction action, int done, int skipped) {
    final head = '$done ${action.pastTense}';
    return skipped == 0 ? head : '$head, $skipped skipped';
  }

  static String countLabel(int n) => n == 1 ? '1 user' : '$n users';

  /// Deactivation needs a reason; the others take an optional one.
  static String? reasonError(UserAction action, String reason) {
    final r = reason.trim();
    if (action == UserAction.deactivate && r.length < 5) {
      return 'Please write a reason (at least 5 characters)';
    }
    if (r.length > reasonMax) return 'Keep it under $reasonMax characters';
    return null;
  }

  static String confirmMessage(UserAction action, int n, {UserRole? role}) {
    final who = countLabel(n);
    return switch (action) {
      UserAction.promoteAdmin =>
        'Are you sure you want to promote $who to Admin? They will have '
            'elevated access to the admin panel.',
      UserAction.makeOrganizer =>
        'Make $who an Organizer? They can create events and manage '
            'volunteers, and their app switches to the Organizer panel.',
      UserAction.demote =>
        'Demote $who to Student? Organizer tools are removed at once. '
            'Their events stay, and you can still manage them.',
      UserAction.changeRole when role == UserRole.superAdmin =>
        'Make $who a Super Admin? This can NOT be undone — nobody can '
            'demote or deactivate a Super Admin.',
      UserAction.changeRole =>
        'Change the role of $who to ${role?.label ?? '—'}? Their app '
            'switches to the new panel straight away.',
      UserAction.deactivate =>
        'Deactivate $who? They are signed out at once and cannot use the '
            'app until reactivated.',
      UserAction.reactivate => 'Reactivate $who? They can sign in again.',
    };
  }

  // ───────────────────────── Staff accounts ─────────────────────────

  /// Roles a new staff account can get from [actor].
  static List<UserRole> creatableRoles(UserRole actor) => [
    if (Permissions.canManageAdmins(actor)) ...[
      UserRole.superAdmin,
      UserRole.admin,
    ],
    if (Permissions.isStaff(actor)) ...[UserRole.organizer, UserRole.volunteer],
  ];

  /// Organizers / volunteers can be students (roll-number email).
  static bool takesStudentEmail(UserRole role) =>
      role == UserRole.organizer || role == UserRole.volunteer;

  /// Must [actor] use a student's roll-number email for [role]? Yes for
  /// an Admin's organizers / volunteers; the Super Admin may use any.
  static bool needsRollEmail(UserRole role, UserModel actor) =>
      takesStudentEmail(role) && actor.role != UserRole.superAdmin;

  /// Email of a new account made by [actor]:
  /// • Admin / Super Admin role → a staff email (not a student's).
  /// • Admin's organizer / volunteer → the student's IUB roll-number
  ///   email, inside the admin's department / faculty.
  /// • Super Admin's organizer / volunteer → any email.
  static String? staffEmailError(
    String? email, {
    required UserRole role,
    required UserModel actor,
  }) {
    final basic = Validators.email(email);
    if (basic != null) return basic;
    final roll = RollNumberParser.fromEmail(email ?? '');
    if (!takesStudentEmail(role)) {
      return roll == null
          ? null
          : 'Student emails can only be organizers or volunteers';
    }
    if (!needsRollEmail(role, actor)) return null;
    if (roll == null) {
      return 'Use their IUB roll-number email '
          '(e.g. s23binft1m01017@iub.edu.pk)';
    }
    final dept = roll.program?.department;
    final scope = ScopeLogic.adminScope(actor);
    final inScope = switch (scope?.level) {
      null || EventLevel.university => true,
      EventLevel.department => dept?.code == scope?.code,
      EventLevel.faculty => dept?.facultyCode == scope?.code,
    };
    return inScope ? null : 'This student is not in ${scope?.name}';
  }

  /// Known IUB department of a new account: read from a roll-number
  /// email, else matched by the typed name, short name ("Information
  /// Technology") or code (case-insensitive).
  static Department? departmentFor(String email, String typed) {
    final fromRoll = RollNumberParser.fromEmail(email)?.program?.department;
    if (fromRoll != null) return fromRoll;
    final t = cleanText(typed).toLowerCase();
    if (t.isEmpty) return null;
    for (final d in IubDirectory.departments) {
      final n = d.name.toLowerCase();
      if (t == n || t == d.code.toLowerCase() || 'department of $t' == n) {
        return d;
      }
    }
    return null;
  }

  /// Trimmed, single-spaced text.
  static String cleanText(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');

  static const _upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const _lower = 'abcdefghijkmnpqrstuvwxyz';
  static const _digits = '23456789';
  static const _special = '@#\$%&*!?';

  /// 12-character temporary password that passes every [PasswordRule]
  /// (no look-alike characters such as O/0 or l/1).
  static String tempPassword([math.Random? random]) {
    final r = random ?? math.Random.secure();
    String pick(String set) => set[r.nextInt(set.length)];
    final all = '$_upper$_lower$_digits$_special';
    final chars = [
      pick(_upper),
      pick(_lower),
      pick(_digits),
      pick(_special),
      for (var i = 0; i < 8; i++) pick(all),
    ]..shuffle(r);
    return chars.join();
  }

  /// Text to share with the new staff member.
  static String credentialsText({
    required String name,
    required String email,
    required String password,
    required UserRole role,
  }) =>
      'Assalam-o-Alaikum $name,\n'
      'Your UniEvent 360 ${role.label} account is ready.\n'
      'Email: $email\n'
      'Temporary password: $password\n'
      'You will set your own password at first sign-in.';

  // ───────────────────────── CSV export ─────────────────────────

  static String _cell(String v) =>
      RegExp(r'[",\n\r]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;

  static String csv(List<UserModel> users) {
    final rows = [
      [
        'Name',
        'Email',
        'Roll No.',
        'Department',
        'Role',
        'Status',
        'Registered On',
        'Last Login',
      ],
      for (final u in users)
        [
          u.name,
          u.email,
          u.rollNumber ?? '',
          u.departmentName ?? '',
          u.role.label,
          u.isActive ? 'Active' : 'Deactivated',
          u.createdAt == null ? '' : Formatters.date(u.createdAt!),
          u.lastLoginAt == null ? '' : Formatters.dateTime(u.lastLoginAt!),
        ],
    ];
    return '${rows.map((r) => r.map(_cell).join(',')).join('\r\n')}\r\n';
  }

  static String csvFileName(DateTime now) =>
      'unievent360_users_${DateUtilsX.dayKey(now)}.csv';

  // ───────────────────────── Activity ─────────────────────────

  /// Timeline of a user: account events + audit logs about them, newest
  /// first, at most [activityLimit]. Bookings / tickets join in M07–M08.
  static List<ActivityItem> timeline(UserModel user, List<AuditLogModel> logs) {
    final created = logs.any(
      (l) => l.action == AuditAction.accountCreated && l.targetId == user.uid,
    );
    final items = <ActivityItem>[
      for (final l in logs) ActivityItem.fromLog(l, user.uid),
      if (user.lastLoginAt != null)
        ActivityItem(
          kind: ActivityKind.login,
          title: 'Last signed in',
          at: user.lastLoginAt!,
        ),
      if (user.createdAt != null && !created)
        ActivityItem(
          kind: ActivityKind.joined,
          title: user.isStaffCreated
              ? 'Account created by staff'
              : 'Registered on UniEvent 360',
          at: user.createdAt!,
        ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return items.take(activityLimit).toList(growable: false);
  }
}

enum ActivityKind { joined, login, role, deactivated, reactivated, action }

/// One row of the User Activity timeline.
class ActivityItem {
  const ActivityItem({
    required this.kind,
    required this.title,
    required this.at,
    this.detail,
  });

  final ActivityKind kind;
  final String title;
  final String? detail;
  final DateTime at;

  factory ActivityItem.fromLog(AuditLogModel l, String uid) {
    final by = 'by ${l.actorName}';
    String? withReason(String base) {
      final r = l.reason;
      return r == null || r.isEmpty ? base : '$base · "$r"';
    }

    if (l.targetId != uid) {
      return ActivityItem(
        kind: ActivityKind.action,
        title: '${l.action.label}: ${l.targetName}',
        detail: l.reason,
        at: l.createdAt,
      );
    }
    return switch (l.action) {
      AuditAction.roleChanged => ActivityItem(
        kind: ActivityKind.role,
        title:
            'Role changed: ${UserRole.fromValue('${l.oldValue}').label} → '
            '${UserRole.fromValue('${l.newValue}').label}',
        detail: withReason(by),
        at: l.createdAt,
      ),
      AuditAction.userDeactivated => ActivityItem(
        kind: ActivityKind.deactivated,
        title: 'Account deactivated',
        detail: withReason(by),
        at: l.createdAt,
      ),
      AuditAction.userReactivated => ActivityItem(
        kind: ActivityKind.reactivated,
        title: 'Account reactivated',
        detail: withReason(by),
        at: l.createdAt,
      ),
      AuditAction.accountCreated => ActivityItem(
        kind: ActivityKind.joined,
        title: '${UserRole.fromValue('${l.newValue}').label} account created',
        detail: by,
        at: l.createdAt,
      ),
      _ => ActivityItem(
        kind: ActivityKind.action,
        title: l.action.label,
        detail: withReason(by),
        at: l.createdAt,
      ),
    };
  }
}

enum AlertKind { maintenanceOn, supportWaiting, registrationClosed }

/// One "Critical Alerts" row of the Overview.
class SystemAlert {
  const SystemAlert(this.kind, {this.count = 0});
  final AlertKind kind;
  final int count;

  /// Info alerts don't change the health status.
  bool get isInfo => kind == AlertKind.registrationClosed;

  String get title => switch (kind) {
    AlertKind.maintenanceOn => 'Maintenance mode is ON',
    AlertKind.supportWaiting =>
      count == 1
          ? '1 support chat waiting for a reply'
          : '$count support chats waiting for a reply',
    AlertKind.registrationClosed => 'New sign-ups are closed',
  };
}

/// Overview "System Health" from the live alerts.
enum HealthLevel {
  optimal('Optimal'),
  attention('Needs attention');

  const HealthLevel(this.label);
  final String label;

  static HealthLevel of(List<SystemAlert> alerts) =>
      alerts.any((a) => !a.isInfo) ? attention : optimal;
}

/// Pure Overview helpers.
abstract final class OverviewLogic {
  /// Spark plan: 1 GiB stored data, 50K reads + 20K writes per day.
  static const double sparkStorageMb = 1024;
  static const int sparkReadsPerDay = 50000;
  static const int sparkWritesPerDay = 20000;

  static List<SystemAlert> alerts({
    required bool maintenance,
    required bool registrationOpen,
    required int supportWaiting,
  }) => [
    if (maintenance) const SystemAlert(AlertKind.maintenanceOn),
    if (supportWaiting > 0)
      SystemAlert(AlertKind.supportWaiting, count: supportWaiting),
    if (!registrationOpen) const SystemAlert(AlertKind.registrationClosed),
  ];

  /// Rough Firestore size from document counts (average doc sizes:
  /// user 1.5 KB, event 4 KB, booking + its tickets 3 KB).
  static double estimatedStorageMb({
    required int users,
    required int events,
    required int bookings,
  }) => (users * 1.5 + events * 4 + bookings * 3) / 1024;

  /// "12.4 MB" / "0.3 MB".
  static String mb(double v) =>
      v >= 100 ? '${v.round()} MB' : '${v.toStringAsFixed(1)} MB';

  static int total(Map<UserRole, int> counts) =>
      counts.values.fold(0, (s, v) => s + v);
}

import 'enums.dart';

/// Who may do what — ONE place for every role check in the app.
///
/// Decision: Admin and Super Admin share all system powers (settings,
/// payment mode, maintenance, audit logs, analytics, exports). The only
/// thing reserved for the Super Admin is managing Admin accounts.
///
/// The UI uses these checks to show/hide things; `firestore.rules`
/// enforces the same rules on the server, so hiding a button is never
/// the only protection.
abstract final class Permissions {
  /// Admin or Super Admin.
  static bool isStaff(UserRole? role) {
    return role != null && role.rank >= UserRole.admin.rank;
  }

  /// Super Admin only.
  static bool isSuperAdmin(UserRole? role) => role == UserRole.superAdmin;

  // ── Shared system powers (Admin + Super Admin) ──────────────────
  static bool canEditSettings(UserRole? role) => isStaff(role);
  static bool canSwitchPaymentMode(UserRole? role) => isStaff(role);
  static bool canToggleMaintenance(UserRole? role) => isStaff(role);
  static bool canViewAuditLogs(UserRole? role) => isStaff(role);
  static bool canViewSystemAnalytics(UserRole? role) => isStaff(role);
  static bool canExportReports(UserRole? role) => isStaff(role);
  static bool canApproveEvents(UserRole? role) => isStaff(role);
  static bool canManageVenues(UserRole? role) => isStaff(role);

  /// Staff can still use the app while maintenance mode is ON
  /// (so they can test and switch it off again).
  static bool bypassesMaintenance(UserRole? role) => isStaff(role);

  // ── Reserved for the Super Admin ────────────────────────────────
  /// Make someone an Admin, or remove an Admin.
  static bool canManageAdmins(UserRole? role) => isSuperAdmin(role);

  /// Roles [actor] may hand out / take away.
  static Set<UserRole> assignableRoles(UserRole? actor) {
    switch (actor) {
      case UserRole.superAdmin:
        return const {
          UserRole.student,
          UserRole.volunteer,
          UserRole.organizer,
          UserRole.admin,
        };
      case UserRole.admin:
        return const {UserRole.student, UserRole.volunteer, UserRole.organizer};
      case UserRole.organizer:
        return const {UserRole.student, UserRole.volunteer};
      case UserRole.volunteer:
      case UserRole.student:
      case null:
        return const {};
    }
  }

  /// Roles [actor] may GIVE: the assignable set, plus Super Admin for a
  /// Super Admin (who can never be demoted or deactivated afterwards).
  static Set<UserRole> grantableRoles(UserRole? actor) => {
    ...assignableRoles(actor),
    if (actor == UserRole.superAdmin) UserRole.superAdmin,
  };

  /// Can [actor] change someone's role from [from] to [to]?
  ///
  /// The old role must be assignable and the new one grantable by the
  /// actor, nobody can change their own role, and a Super Admin can never
  /// be changed from inside the app.
  static bool canChangeRole({
    required UserRole? actor,
    required UserRole from,
    required UserRole to,
    bool isSelf = false,
  }) {
    if (isSelf || from == to) {
      return false;
    }
    return assignableRoles(actor).contains(from) &&
        grantableRoles(actor).contains(to);
  }
}

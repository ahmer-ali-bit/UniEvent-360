import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/permissions.dart';

void main() {
  test('Admin and Super Admin share all system powers', () {
    for (final r in [UserRole.admin, UserRole.superAdmin]) {
      expect(Permissions.canEditSettings(r), isTrue);
      expect(Permissions.canSwitchPaymentMode(r), isTrue);
      expect(Permissions.canToggleMaintenance(r), isTrue);
      expect(Permissions.canViewAuditLogs(r), isTrue);
      expect(Permissions.canExportReports(r), isTrue);
      expect(Permissions.bypassesMaintenance(r), isTrue);
    }
    for (final r in [
      UserRole.student,
      UserRole.volunteer,
      UserRole.organizer,
      null,
    ]) {
      expect(Permissions.canEditSettings(r), isFalse);
      expect(Permissions.canViewAuditLogs(r), isFalse);
      expect(Permissions.bypassesMaintenance(r), isFalse);
    }
  });

  test('only Super Admin manages Admins', () {
    expect(Permissions.canManageAdmins(UserRole.superAdmin), isTrue);
    expect(Permissions.canManageAdmins(UserRole.admin), isFalse);
    expect(
      Permissions.canChangeRole(
        actor: UserRole.superAdmin,
        from: UserRole.student,
        to: UserRole.admin,
      ),
      isTrue,
    );
    expect(
      Permissions.canChangeRole(
        actor: UserRole.superAdmin,
        from: UserRole.admin,
        to: UserRole.student,
      ),
      isTrue,
    );
    expect(
      Permissions.canChangeRole(
        actor: UserRole.admin,
        from: UserRole.student,
        to: UserRole.admin,
      ),
      isFalse,
    );
    expect(
      Permissions.canChangeRole(
        actor: UserRole.admin,
        from: UserRole.admin,
        to: UserRole.student,
      ),
      isFalse,
    );
  });

  test('role hierarchy below admin', () {
    expect(
      Permissions.canChangeRole(
        actor: UserRole.admin,
        from: UserRole.student,
        to: UserRole.organizer,
      ),
      isTrue,
    );
    expect(
      Permissions.canChangeRole(
        actor: UserRole.organizer,
        from: UserRole.student,
        to: UserRole.volunteer,
      ),
      isTrue,
    );
    expect(
      Permissions.canChangeRole(
        actor: UserRole.organizer,
        from: UserRole.student,
        to: UserRole.organizer,
      ),
      isFalse,
    );
    expect(
      Permissions.canChangeRole(
        actor: UserRole.student,
        from: UserRole.student,
        to: UserRole.volunteer,
      ),
      isFalse,
    );
  });

  test('nobody changes their own role or a Super Admin', () {
    expect(
      Permissions.canChangeRole(
        actor: UserRole.superAdmin,
        from: UserRole.admin,
        to: UserRole.student,
        isSelf: true,
      ),
      isFalse,
    );
    expect(
      Permissions.canChangeRole(
        actor: UserRole.superAdmin,
        from: UserRole.superAdmin,
        to: UserRole.admin,
      ),
      isFalse,
    );
  });
}

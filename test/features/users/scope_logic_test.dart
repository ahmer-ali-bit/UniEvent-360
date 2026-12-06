import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/permissions.dart';
import 'package:unievent_360/features/users/logic/scope_logic.dart';
import 'package:unievent_360/features/users/logic/user_admin_logic.dart';

import '../../helpers/approval_fakes.dart';
import '../../helpers/event_fakes.dart';
import '../../helpers/user_admin_fakes.dart';

void main() {
  final sa = testUser('sa', UserRole.superAdmin, name: 'Super');
  final itAdmin = testUser('ad', UserRole.admin, name: 'Sara');
  final noScope = withScope(testUser('ad3', UserRole.admin));
  final facultyAdmin = withScope(
    testUser('fa', UserRole.admin),
    level: EventLevel.faculty,
    code: 'FOC',
  );
  final student = testUser('st', UserRole.student);

  group('StaffScope', () {
    test('codes, names and validity', () {
      const it = StaffScope(EventLevel.department, 'IT');
      expect(it.departmentCode, 'IT');
      expect(it.facultyCode, 'FOC');
      expect(it.isValid, isTrue);
      expect(it.adminTitle, contains('Department admin'));
      const foc = StaffScope(EventLevel.faculty, 'FOC');
      expect(foc.departmentCode, isNull);
      expect(foc.facultyCode, 'FOC');
      expect(foc.name, 'Faculty of Computing');
      expect(StaffScope.university.isValid, isTrue);
      expect(const StaffScope(EventLevel.department, 'XX').isValid, isFalse);
    });

    test('dropdown codes per level', () {
      expect(ScopeLogic.codesFor(EventLevel.faculty), isNotEmpty);
      expect(ScopeLogic.codesFor(EventLevel.department).first.$1, isNotEmpty);
      expect(ScopeLogic.codesFor(EventLevel.university), isEmpty);
    });
  });

  group('ScopeLogic', () {
    test('admin scope', () {
      expect(ScopeLogic.adminScope(sa), StaffScope.university);
      expect(
        ScopeLogic.adminScope(itAdmin),
        const StaffScope(EventLevel.department, 'IT'),
      );
      expect(ScopeLogic.adminScope(noScope), isNull);
      expect(ScopeLogic.adminScope(student), isNull);
      expect(ScopeLogic.canManageOrganizers(facultyAdmin), isTrue);
      expect(ScopeLogic.canManageOrganizers(noScope), isFalse);
    });

    test('organizer fields copy the manager scope', () {
      expect(ScopeLogic.fieldsFor(UserRole.organizer, itAdmin), {
        'scopeLevel': 'department',
        'scopeCode': 'IT',
        'managerId': 'ad',
        'managerName': 'Sara',
      });
      expect(ScopeLogic.fieldsFor(UserRole.organizer, sa), {
        'scopeLevel': null,
        'scopeCode': null,
        'managerId': 'sa',
        'managerName': 'Super',
      });
      expect(
        ScopeLogic.fieldsFor(
          UserRole.admin,
          sa,
          scope: const StaffScope(EventLevel.faculty, 'FOS'),
        )['scopeCode'],
        'FOS',
      );
      expect(
        ScopeLogic.fieldsFor(UserRole.student, itAdmin).values,
        everyElement(isNull),
      );
    });

    test('events get the organizer scope + approver', () {
      final e = ScopeLogic.stamp(
        testEvent('e1').copyWith(level: EventLevel.faculty, facultyCode: 'X'),
        approvalOrganizer,
      );
      expect(e.level, EventLevel.department);
      expect(e.departmentCode, 'IT');
      expect(e.facultyCode, 'FOC');
      expect(e.approverId, 'ad');

      final legacy = ScopeLogic.stamp(
        testEvent('e2').copyWith(level: EventLevel.department),
        testUser('o2', UserRole.organizer),
      );
      expect(legacy.level, EventLevel.university);
      expect(legacy.departmentCode, isNull);
      expect(legacy.approverId, '');
    });

    test('organizer picks the audience inside its scope (#13)', () {
      expect(ScopeLogic.levelOptions(approvalOrganizer), const [
        StaffScope(EventLevel.department, 'IT'),
        StaffScope(EventLevel.faculty, 'FOC'),
        StaffScope.university,
      ]);
      final faculty = ScopeLogic.stamp(
        testEvent('e1').copyWith(level: EventLevel.faculty, facultyCode: 'FOC'),
        approvalOrganizer,
      );
      expect(
        (faculty.level, faculty.facultyCode, faculty.departmentCode),
        (EventLevel.faculty, 'FOC', null),
      );
      expect(faculty.approverId, 'ad', reason: 'approver = own admin');
      final uni = ScopeLogic.stamp(
        testEvent('e2').copyWith(level: EventLevel.university),
        approvalOrganizer,
      );
      expect((uni.level, uni.facultyCode), (EventLevel.university, null));
      expect(uni.approverId, 'ad');
      expect(
        ScopeLogic.levelOptions(testUser('o2', UserRole.organizer)),
        const [StaffScope.university],
      );
      expect(
        ScopeLogic.scopeOfEvent(
          testEvent(
            'e3',
          ).copyWith(level: EventLevel.department, departmentCode: 'CS'),
        ),
        const StaffScope(EventLevel.department, 'CS'),
      );
    });

    test('who may decide', () {
      final mine = testEvent('e1').copyWith(approverId: 'ad');
      final legacy = testEvent('e2');
      expect(ScopeLogic.canDecide(itAdmin, mine), isTrue);
      expect(ScopeLogic.canDecide(facultyAdmin, mine), isFalse);
      expect(ScopeLogic.canDecide(itAdmin, legacy), isFalse);
      expect(ScopeLogic.canDecide(sa, legacy), isTrue);
      expect(ScopeLogic.canDecide(student, mine), isFalse);
    });
  });

  group('Super Admin safety', () {
    test('SA makes Super Admins; nobody changes one', () {
      expect(Permissions.grantableRoles(UserRole.superAdmin), {
        UserRole.student,
        UserRole.volunteer,
        UserRole.organizer,
        UserRole.admin,
        UserRole.superAdmin,
      });
      expect(
        Permissions.grantableRoles(UserRole.admin),
        isNot(contains(UserRole.superAdmin)),
      );
      final other = testUser('sa2', UserRole.superAdmin);
      expect(
        UserAdminLogic.canSetRole(sa, itAdmin, UserRole.superAdmin),
        isTrue,
      );
      expect(UserAdminLogic.rolesFor(sa, other), isEmpty);
      expect(UserAdminLogic.canSetActive(sa, other), isFalse);
      expect(
        UserAdminLogic.confirmMessage(
          UserAction.changeRole,
          1,
          role: UserRole.superAdmin,
        ),
        contains('can NOT be undone'),
      );
    });

    test('admin without scope cannot make organizers', () {
      expect(
        UserAdminLogic.canSetRole(noScope, student, UserRole.organizer),
        isFalse,
      );
      expect(
        UserAdminLogic.canSetRole(itAdmin, student, UserRole.organizer),
        isTrue,
      );
    });
  });
}

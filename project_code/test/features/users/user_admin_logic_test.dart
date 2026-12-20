import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/utils/validators.dart';
import 'package:unievent_360/data/models/audit_log_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/features/users/logic/user_admin_logic.dart';

UserModel _u(
  String uid,
  UserRole role, {
  bool active = true,
  DateTime? created,
  String? createdBy,
}) => UserModel(
  uid: uid,
  name: 'User $uid',
  email: '$uid@mail.com',
  role: role,
  isActive: active,
  createdAt: created,
  createdBy: createdBy,
);

AuditLogModel _log(
  String id,
  AuditAction action, {
  required String target,
  String actor = 'sa',
  Object? oldValue,
  Object? newValue,
  String? reason,
  required DateTime at,
}) => AuditLogModel(
  id: id,
  actorId: actor,
  actorName: 'Boss',
  actorRole: UserRole.superAdmin,
  action: action,
  targetType: 'user',
  targetId: target,
  targetName: 'Target',
  oldValue: oldValue,
  newValue: newValue,
  reason: reason,
  createdAt: at,
);

void main() {
  final sa = _u('sa', UserRole.superAdmin);
  final admin = _u('ad', UserRole.admin);
  final student = _u('st', UserRole.student);
  final organizer = _u('or', UserRole.organizer);
  final otherAdmin = _u('ad2', UserRole.admin);

  group('UserSearch.parse', () {
    test('detects email, roll number and name', () {
      expect(UserSearch.parse('  ').kind, UserSearchKind.none);
      final e = UserSearch.parse(' Ali@IUB.edu.pk ');
      expect((e.kind, e.value), (UserSearchKind.email, 'ali@iub.edu.pk'));
      final r = UserSearch.parse('s23binft1m01017');
      expect((r.kind, r.value), (UserSearchKind.roll, 'S23BINFT1M01017'));
      final n = UserSearch.parse('Ahmer A');
      expect((n.kind, n.value), (UserSearchKind.name, 'ahmer a'));
      expect(n.label, contains('ahmer a'));
    });
  });

  group('UserFilter', () {
    final month = DateTime.utc(2026, 9, 30, 19); // 1 Oct PKT
    test('default + copyWith', () {
      const f = UserFilter();
      expect(f.isDefault, isTrue);
      final g = f.copyWith(role: () => UserRole.admin, thisMonth: true);
      expect(g.role, UserRole.admin);
      expect(g.isDefault, isFalse);
      expect(g.copyWith(role: () => null).role, isNull);
    });

    test('matches role, status and month', () {
      const f = UserFilter(
        role: UserRole.student,
        status: UserStatusFilter.active,
        thisMonth: true,
      );
      expect(f.matches(_u('a', UserRole.student, created: month), month), true);
      expect(
        f.matches(
          _u('b', UserRole.student, created: DateTime.utc(2026, 9, 1)),
          month,
        ),
        false,
      );
      expect(f.matches(_u('c', UserRole.admin, created: month), month), false);
      expect(
        f.matches(
          _u('d', UserRole.student, active: false, created: month),
          month,
        ),
        false,
      );
      // Pending server time = just created.
      expect(f.matches(_u('e', UserRole.student), month), true);
    });

    test('monthStart is the 1st of the PKT month', () {
      expect(
        UserAdminLogic.monthStart(DateTime.utc(2026, 10, 19, 8)),
        DateTime.utc(2026, 9, 30, 19),
      );
    });
  });

  group('permissions per user', () {
    test('Super Admin manages admins, Admin does not', () {
      expect(UserAdminLogic.canSetRole(sa, student, UserRole.admin), isTrue);
      expect(UserAdminLogic.canSetRole(admin, student, UserRole.admin), false);
      expect(UserAdminLogic.canSetActive(sa, otherAdmin), isTrue);
      expect(UserAdminLogic.canSetActive(admin, otherAdmin), isFalse);
      expect(UserAdminLogic.canSetActive(admin, organizer), isTrue);
      expect(UserAdminLogic.canSetActive(admin, admin), isFalse);
      expect(UserAdminLogic.canSetActive(organizer, student), isFalse);
      expect(UserAdminLogic.rolesFor(admin, student), [UserRole.volunteer]);
      final scoped = UserModel(
        uid: 'ad3',
        name: 'Scoped',
        email: 'ad3@mail.com',
        role: UserRole.admin,
        isActive: true,
        scopeLevel: EventLevel.department,
        scopeCode: 'IT',
      );
      expect(UserAdminLogic.rolesFor(scoped, student), [
        UserRole.volunteer,
        UserRole.organizer,
      ]);
      expect(UserAdminLogic.rolesFor(sa, sa), isEmpty);
    });

    test('owned accounts: only the creator / appointing admin (#10)', () {
      final made = UserModel(
        uid: 'o9',
        name: 'Made',
        email: 'o9@mail.com',
        role: UserRole.organizer,
        isActive: true,
        createdBy: 'ad',
        managerId: 'ad',
        managerName: 'Sara',
      );
      expect(UserAdminLogic.ownerOf(made), 'ad');
      expect(UserAdminLogic.canSetActive(admin, made), isTrue);
      expect(UserAdminLogic.canSetActive(otherAdmin, made), isFalse);
      expect(UserAdminLogic.canSetActive(sa, made), isFalse);
      expect(UserAdminLogic.rolesFor(sa, made), isEmpty);
      expect(UserAdminLogic.ownerLock(admin, made), isNull);
      expect(
        UserAdminLogic.ownerLock(sa, made),
        'Only Sara can change this account',
      );
      expect(UserAdminLogic.ownerOf(student), isNull);
      expect(UserAdminLogic.ownerLock(sa, student), isNull);
    });

    test('allowed() checks state too', () {
      final off = _u('x', UserRole.student, active: false);
      expect(UserAdminLogic.allowed(sa, off, UserAction.deactivate), false);
      expect(UserAdminLogic.allowed(sa, off, UserAction.reactivate), true);
      expect(
        UserAdminLogic.allowed(sa, student, UserAction.changeRole),
        isFalse,
      );
      expect(
        UserAdminLogic.allowed(
          sa,
          student,
          UserAction.changeRole,
          role: UserRole.organizer,
        ),
        isTrue,
      );
    });

    test('bulk plan skips who is not allowed', () {
      final p = UserAdminLogic.plan(admin, [
        student,
        otherAdmin,
        organizer,
      ], UserAction.promoteAdmin);
      expect(p.valid, isEmpty);
      expect(p.skipped.length, 3);
      final q = UserAdminLogic.plan(sa, [
        student,
        otherAdmin,
        sa,
      ], UserAction.promoteAdmin);
      expect(q.valid.map((u) => u.uid), ['st']);
      expect(q.skipped.length, 2);
      expect(
        UserAdminLogic.resultText(UserAction.promoteAdmin, 2, 1),
        '2 promoted, 1 skipped',
      );
      expect(
        UserAdminLogic.resultText(UserAction.deactivate, 1, 0),
        '1 deactivated',
      );
    });

    test('creatable roles', () {
      expect(UserAdminLogic.creatableRoles(UserRole.superAdmin), [
        UserRole.superAdmin,
        UserRole.admin,
        UserRole.organizer,
        UserRole.volunteer,
      ]);
      expect(UserAdminLogic.creatableRoles(UserRole.admin), [
        UserRole.organizer,
        UserRole.volunteer,
      ]);
      expect(UserAdminLogic.creatableRoles(UserRole.student), isEmpty);
    });
  });

  group('texts and validation', () {
    test('reason rules', () {
      expect(
        UserAdminLogic.reasonError(UserAction.deactivate, ' ab '),
        isNotNull,
      );
      expect(
        UserAdminLogic.reasonError(UserAction.deactivate, 'Spam posts'),
        isNull,
      );
      expect(UserAdminLogic.reasonError(UserAction.reactivate, ''), isNull);
      expect(
        UserAdminLogic.reasonError(UserAction.changeRole, 'x' * 201),
        isNotNull,
      );
    });

    test('confirm message', () {
      expect(
        UserAdminLogic.confirmMessage(UserAction.promoteAdmin, 3),
        contains('promote 3 users to Admin'),
      );
      expect(
        UserAdminLogic.confirmMessage(
          UserAction.changeRole,
          1,
          role: UserRole.volunteer,
        ),
        contains('1 user to Volunteer'),
      );
    });

    test('staff email: roll emails only for organizers / volunteers', () {
      final sa = _u('sa', UserRole.superAdmin);
      final itAdmin = UserModel(
        uid: 'ad',
        name: 'IT Admin',
        email: 'ad@mail.com',
        role: UserRole.admin,
        scopeLevel: EventLevel.department,
        scopeCode: 'IT',
      );
      final focAdmin = UserModel(
        uid: 'fa',
        name: 'Computing Admin',
        email: 'fa@mail.com',
        role: UserRole.admin,
        scopeLevel: EventLevel.faculty,
        scopeCode: 'FOC',
      );
      String? check(String email, UserRole role, UserModel actor) =>
          UserAdminLogic.staffEmailError(email, role: role, actor: actor);
      const roll = 's23binft1m01017@iub.edu.pk';
      const csRoll = 's23bcsf1m01001@iub.edu.pk';

      expect(check('not-an-email', UserRole.admin, sa), isNotNull);
      expect(check(roll, UserRole.admin, sa), contains('Student emails'));
      expect(check('sana.ahmed@iub.edu.pk', UserRole.admin, sa), isNull);
      // Super Admin's organizers / volunteers: any email.
      expect(check('vol@gmail.com', UserRole.volunteer, sa), isNull);
      expect(check(roll, UserRole.organizer, sa), isNull);
      // Admin's organizers / volunteers: in-scope roll emails only.
      expect(
        check('org@gmail.com', UserRole.organizer, itAdmin),
        contains('roll-number email'),
      );
      expect(check(roll, UserRole.volunteer, itAdmin), isNull);
      expect(
        check(csRoll, UserRole.organizer, itAdmin),
        'This student is not in Department of Information Technology',
      );
      expect(check(csRoll, UserRole.organizer, focAdmin), isNull);
      expect(UserAdminLogic.needsRollEmail(UserRole.organizer, sa), isFalse);
      expect(UserAdminLogic.needsRollEmail(UserRole.admin, itAdmin), isFalse);
    });

    test('department: roll first, then a typed name or code', () {
      expect(
        UserAdminLogic.departmentFor(
          's23binft1m01017@iub.edu.pk',
          'Physics',
        )?.code,
        'IT',
      );
      expect(
        UserAdminLogic.departmentFor(
          'x@gmail.com',
          '  department of information   technology ',
        )?.code,
        'IT',
      );
      expect(UserAdminLogic.departmentFor('x@gmail.com', 'cs')?.code, 'CS');
      expect(
        UserAdminLogic.departmentFor('x@gmail.com', 'Admin Block'),
        isNull,
      );
      expect(UserAdminLogic.departmentFor('x@gmail.com', ' '), isNull);
      expect(
        UserAdminLogic.cleanText('  Student   Affairs '),
        'Student Affairs',
      );
    });

    test('temp password passes every rule and changes', () {
      for (var seed = 0; seed < 50; seed++) {
        final p = UserAdminLogic.tempPassword(Random(seed));
        expect(p.length, 12);
        for (final r in PasswordRule.values) {
          expect(r.check(p), isTrue, reason: '$p fails ${r.label}');
        }
        expect(p, isNot(matches(RegExp('[O0Il1]'))));
      }
      expect(
        UserAdminLogic.tempPassword(Random(1)),
        isNot(UserAdminLogic.tempPassword(Random(2))),
      );
    });

    test('credentials text', () {
      final t = UserAdminLogic.credentialsText(
        name: 'Sana',
        email: 's@x.com',
        password: 'Pw#12345abcd',
        role: UserRole.organizer,
      );
      expect(t, contains('Organizer account'));
      expect(t, contains('Pw#12345abcd'));
    });
  });

  group('CSV', () {
    test('header, escaping and status', () {
      final u = UserModel(
        uid: 'a',
        name: 'Ali, "The" Khan',
        email: 'a@x.com',
        rollNumber: 'S23BINFT1M01017',
        departmentName: 'Department of IT',
        isActive: false,
        createdAt: DateTime.utc(2026, 5, 12, 7),
      );
      final csv = UserAdminLogic.csv([u]);
      final lines = csv.trim().split('\r\n');
      expect(lines.first, startsWith('Name,Email,Roll No.'));
      expect(
        lines[1],
        startsWith('"Ali, ""The"" Khan",a@x.com,S23BINFT1M01017'),
      );
      expect(lines[1], contains('Deactivated'));
      expect(
        UserAdminLogic.csvFileName(DateTime.utc(2026, 10, 19, 8)),
        'unievent360_users_20261019.csv',
      );
    });
  });

  group('timeline', () {
    test('merges logs + account events, newest first', () {
      final user = _u(
        'st',
        UserRole.volunteer,
        created: DateTime.utc(2026, 1, 1),
      ).copyWith(lastLoginAt: DateTime.utc(2026, 3, 1));
      final items = UserAdminLogic.timeline(user, [
        _log(
          'l1',
          AuditAction.roleChanged,
          target: 'st',
          oldValue: 'student',
          newValue: 'volunteer',
          reason: 'Helps at events',
          at: DateTime.utc(2026, 2, 1),
        ),
        _log(
          'l2',
          AuditAction.userDeactivated,
          target: 'st',
          at: DateTime.utc(2026, 4, 1),
        ),
      ]);
      expect(items.map((i) => i.kind), [
        ActivityKind.deactivated,
        ActivityKind.login,
        ActivityKind.role,
        ActivityKind.joined,
      ]);
      expect(items[2].title, 'Role changed: Student → Volunteer');
      expect(items[2].detail, 'by Boss · "Helps at events"');
    });

    test('staff-created account: the audit entry replaces "joined"', () {
      final user = _u(
        'or',
        UserRole.organizer,
        created: DateTime.utc(2026, 1, 1),
        createdBy: 'sa',
      );
      final items = UserAdminLogic.timeline(user, [
        _log(
          'c',
          AuditAction.accountCreated,
          target: 'or',
          newValue: 'organizer',
          at: DateTime.utc(2026, 1, 1),
        ),
        _log(
          'x',
          AuditAction.userReactivated,
          target: 'someone',
          actor: 'or',
          at: DateTime.utc(2026, 1, 2),
        ),
      ]);
      expect(items.length, 2);
      expect(items.first.kind, ActivityKind.action);
      expect(items.last.title, 'Organizer account created');
    });
  });

  group('Overview', () {
    test('alerts + health', () {
      final none = OverviewLogic.alerts(
        maintenance: false,
        registrationOpen: true,
        supportWaiting: 0,
      );
      expect(none, isEmpty);
      expect(HealthLevel.of(none), HealthLevel.optimal);

      final info = OverviewLogic.alerts(
        maintenance: false,
        registrationOpen: false,
        supportWaiting: 0,
      );
      expect(HealthLevel.of(info), HealthLevel.optimal);

      final bad = OverviewLogic.alerts(
        maintenance: true,
        registrationOpen: true,
        supportWaiting: 2,
      );
      expect(bad.map((a) => a.kind), [
        AlertKind.maintenanceOn,
        AlertKind.supportWaiting,
      ]);
      expect(bad[1].title, '2 support chats waiting for a reply');
      expect(HealthLevel.of(bad), HealthLevel.attention);
    });

    test('storage estimate + total', () {
      final mb = OverviewLogic.estimatedStorageMb(
        users: 1024,
        events: 256,
        bookings: 0,
      );
      expect(mb, 2.5);
      expect(OverviewLogic.mb(2.5), '2.5 MB');
      expect(OverviewLogic.mb(150.4), '150 MB');
      expect(OverviewLogic.total({UserRole.student: 3, UserRole.admin: 1}), 4);
    });
  });
}

import 'package:equatable/equatable.dart';

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';

/// A department, a faculty or the whole university.
class StaffScope extends Equatable {
  const StaffScope(this.level, [this.code]);

  static const university = StaffScope(EventLevel.university);

  final EventLevel level;

  /// Department code (department) or faculty code (faculty).
  final String? code;

  String? get departmentCode => level == EventLevel.department ? code : null;

  String? get facultyCode => switch (level) {
    EventLevel.university => null,
    EventLevel.faculty => code,
    EventLevel.department => IubDirectory.department(code)?.facultyCode,
  };

  /// Known department / faculty (university is always valid).
  bool get isValid => switch (level) {
    EventLevel.university => true,
    EventLevel.faculty => IubDirectory.faculty(code) != null,
    EventLevel.department => IubDirectory.department(code) != null,
  };

  String get name => switch (level) {
    EventLevel.university => 'Whole university',
    EventLevel.faculty => IubDirectory.faculty(code)?.name ?? code ?? '',
    EventLevel.department => IubDirectory.department(code)?.name ?? code ?? '',
  };

  /// "Department admin · Department of IT".
  String get adminTitle => '${level.label} admin · $name';

  @override
  List<Object?> get props => [level, code];
}

/// Multi-admin approvals: department / faculty admins approve the events
/// of the organizers THEY made; the Super Admin approves its own
/// organizers' (university) events and can decide on any event.
abstract final class ScopeLogic {
  /// Levels a Super Admin can give an admin.
  static const adminLevels = [EventLevel.department, EventLevel.faculty];

  /// Codes for [level] → (code, name) for a dropdown.
  static List<(String, String)> codesFor(EventLevel level) => switch (level) {
    EventLevel.department => [
      for (final d in IubDirectory.departments) (d.code, d.name),
    ],
    EventLevel.faculty => [
      for (final f in IubDirectory.faculties) (f.code, f.name),
    ],
    EventLevel.university => const [],
  };

  /// The admin's own scope. Super Admin → university; admin without a
  /// valid scope → null (must be set by a Super Admin first).
  static StaffScope? adminScope(UserModel u) => switch (u.role) {
    UserRole.superAdmin => StaffScope.university,
    UserRole.admin => switch (u.scopeLevel) {
      final l? when l != EventLevel.university => switch (StaffScope(
        l,
        u.scopeCode,
      )) {
        final s when s.isValid => s,
        _ => null,
      },
      _ => null,
    },
    _ => null,
  };

  /// Level + codes every event of [u] gets (no scope = university).
  static StaffScope eventScopeOf(UserModel u) => switch (u.scopeLevel) {
    null || EventLevel.university => StaffScope.university,
    final l => StaffScope(l, u.scopeCode),
  };

  /// Audiences [u] may pick for an event: its own department, that
  /// department's faculty, or the whole university.
  static List<StaffScope> levelOptions(UserModel u) {
    final own = eventScopeOf(u);
    return [
      if (own.level == EventLevel.department) own,
      if (own.facultyCode case final f?) StaffScope(EventLevel.faculty, f),
      StaffScope.university,
    ];
  }

  /// The audience saved on [e] (code = department or faculty code).
  static StaffScope scopeOfEvent(EventModel e) =>
      StaffScope(e.level, switch (e.level) {
        EventLevel.university => null,
        EventLevel.faculty => e.facultyCode,
        EventLevel.department => e.departmentCode,
      });

  /// Only scoped admins and the Super Admin can make organizers.
  static bool canManageOrganizers(UserModel actor) => adminScope(actor) != null;

  /// May [u] approve / reject [e]? Super Admin: any event. Admin: only
  /// its own organizers' events (`approverId`).
  static bool canDecide(UserModel u, EventModel e) =>
      u.role == UserRole.superAdmin ||
      (u.role == UserRole.admin &&
          e.approverId.isNotEmpty &&
          e.approverId == u.uid);

  /// [e] with an allowed audience (else the organizer's own scope) and
  /// the approver forced to the organizer's admin ('' = Super Admin).
  static EventModel stamp(EventModel e, UserModel organizer) {
    final options = levelOptions(organizer);
    final picked = scopeOfEvent(e);
    final s = options.contains(picked) ? picked : eventScopeOf(organizer);
    return EventModel.fromMap({
      ...e.toMap(),
      'level': s.level.value,
      'departmentCode': s.departmentCode,
      'facultyCode': s.facultyCode,
      'approverId': organizer.managerId ?? '',
    }, e.id);
  }

  static Map<String, Object?> _fields(
    StaffScope? scope, {
    String? managerId,
    String? managerName,
  }) => {
    'scopeLevel': scope?.level.value,
    'scopeCode': scope?.code,
    'managerId': managerId,
    'managerName': managerName,
  };

  /// User fields written when [actor] gives someone [role].
  /// Organizer → managed by [actor] in [actor]'s scope. Admin → [scope].
  /// Everyone else → cleared.
  static Map<String, Object?> fieldsFor(
    UserRole role,
    UserModel actor, {
    StaffScope? scope,
  }) => switch (role) {
    UserRole.organizer => _fields(
      actor.role == UserRole.admin ? adminScope(actor) : null,
      managerId: actor.uid,
      managerName: actor.name,
    ),
    UserRole.admin => _fields(scope),
    _ => _fields(null),
  };
}

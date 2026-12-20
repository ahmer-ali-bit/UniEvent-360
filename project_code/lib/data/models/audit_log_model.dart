import 'package:equatable/equatable.dart';

import '../../core/constants/enums.dart';
import 'model_utils.dart';

/// Who performed an action (written into every audit log).
class AuditActor extends Equatable {
  const AuditActor({required this.uid, required this.name, required this.role});
  final String uid;
  final String name;
  final UserRole role;

  @override
  List<Object?> get props => [uid, name, role];
}

/// `auditLogs/{id}` — create-only, immutable security trail.
class AuditLogModel extends Equatable {
  const AuditLogModel({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.targetName,
    required this.createdAt,
    this.oldValue,
    this.newValue,
    this.reason,
    this.meta = const {},
  });

  final String id;
  final String actorId;
  final String actorName;
  final UserRole actorRole;
  final AuditAction action;

  /// e.g. `user`, `event`, `venue`, `booking`, `settings`.
  final String targetType;
  final String targetId;
  final String targetName;

  /// String / number / map snapshot of the value before & after.
  final Object? oldValue;
  final Object? newValue;
  final String? reason;
  final Map<String, dynamic> meta;
  final DateTime createdAt;

  factory AuditLogModel.fromMap(Map<String, dynamic> m, String id) =>
      AuditLogModel(
        id: id,
        actorId: Fx.str(m['actorId']),
        actorName: Fx.str(m['actorName']),
        actorRole: UserRole.fromValue(Fx.strOrNull(m['actorRole'])),
        action: AuditAction.fromValue(Fx.strOrNull(m['action'])),
        targetType: Fx.str(m['targetType']),
        targetId: Fx.str(m['targetId']),
        targetName: Fx.str(m['targetName']),
        oldValue: m['oldValue'],
        newValue: m['newValue'],
        reason: Fx.strOrNull(m['reason']),
        meta: Fx.map(m['meta']),
        createdAt: Fx.date(m['createdAt']),
      );

  @override
  List<Object?> get props => [
    id,
    actorId,
    actorName,
    actorRole,
    action,
    targetType,
    targetId,
    targetName,
    oldValue,
    newValue,
    reason,
    meta,
    createdAt,
  ];
}

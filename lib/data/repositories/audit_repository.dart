import 'package:cloud_firestore/cloud_firestore.dart' hide count;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../features/audit/logic/audit_logic.dart';
import '../models/audit_log_model.dart';
import '../models/model_utils.dart';
import '../models/user_model.dart';
import '../services/device_meta_service.dart';
import 'base_repository.dart';

/// Writes the immutable `auditLogs` trail. Prefer [addToBatch] /
/// [addToTransaction] so the audit entry is saved atomically with the action
/// (either both are saved or neither).
///
/// M30 — every log also gets `targetNameLower` (search) and
/// `meta.device`; the Audit Logs screen reads pages, counts and exports.
class AuditRepository extends BaseRepository {
  AuditRepository({super.firestore});

  CollectionReference<Map<String, dynamic>> get _col =>
      db.collection(FirestorePaths.auditLogs);

  Map<String, dynamic> _build({
    required AuditActor actor,
    required AuditAction action,
    required String targetType,
    required String targetId,
    required String targetName,
    Object? oldValue,
    Object? newValue,
    String? reason,
    Map<String, dynamic> meta = const {},
  }) => {
    'actorId': actor.uid,
    'actorName': actor.name,
    'actorRole': actor.role.value,
    'action': action.value,
    'targetType': targetType,
    'targetId': targetId,
    'targetName': targetName,
    'targetNameLower': targetName.toLowerCase(),
    'oldValue': oldValue,
    'newValue': newValue,
    'reason': reason,
    'meta': {...meta, 'device': ?DeviceMeta.label},
    'createdAt': FieldValue.serverTimestamp(),
  };

  /// Standalone log (use only when there is no other write to join).
  Future<void> log({
    required AuditActor actor,
    required AuditAction action,
    required String targetType,
    required String targetId,
    required String targetName,
    Object? oldValue,
    Object? newValue,
    String? reason,
    Map<String, dynamic> meta = const {},
  }) => safeCall(
    () => _col.add(
      _build(
        actor: actor,
        action: action,
        targetType: targetType,
        targetId: targetId,
        targetName: targetName,
        oldValue: oldValue,
        newValue: newValue,
        reason: reason,
        meta: meta,
      ),
    ),
  );

  void addToBatch(
    WriteBatch batch, {
    required AuditActor actor,
    required AuditAction action,
    required String targetType,
    required String targetId,
    required String targetName,
    Object? oldValue,
    Object? newValue,
    String? reason,
    Map<String, dynamic> meta = const {},
  }) {
    batch.set(
      _col.doc(),
      _build(
        actor: actor,
        action: action,
        targetType: targetType,
        targetId: targetId,
        targetName: targetName,
        oldValue: oldValue,
        newValue: newValue,
        reason: reason,
        meta: meta,
      ),
    );
  }

  void addToTransaction(
    Transaction tx, {
    required AuditActor actor,
    required AuditAction action,
    required String targetType,
    required String targetId,
    required String targetName,
    Object? oldValue,
    Object? newValue,
    String? reason,
    Map<String, dynamic> meta = const {},
  }) {
    tx.set(
      _col.doc(),
      _build(
        actor: actor,
        action: action,
        targetType: targetType,
        targetId: targetId,
        targetName: targetName,
        oldValue: oldValue,
        newValue: newValue,
        reason: reason,
        meta: meta,
      ),
    );
  }

  // ───────────────────────── M30 reads ─────────────────────────

  /// Filters combine. Indexes (all `createdAt DESC` last):
  /// - action · actorId · actorId+action (date range on createdAt)
  /// - targetId (+action, +actorId, +actorId+action)
  /// - targetNameLower ASC (+action, +actorId, +actorId+action)
  /// Search looks at all dates (a 2nd range field is not allowed).
  Query<Map<String, dynamic>> _query(AuditFilter f, DateTime now) {
    Query<Map<String, dynamic>> q = _col;
    if (f.action case final a?) q = q.where('action', isEqualTo: a.value);
    if (f.actor case final a?) q = q.where('actorId', isEqualTo: a.uid);
    final s = f.search;
    switch (s.kind) {
      case AuditSearchKind.id:
        q = q.where('targetId', isEqualTo: s.value);
      case AuditSearchKind.name:
        q = q
            .where('targetNameLower', isGreaterThanOrEqualTo: s.value)
            .where('targetNameLower', isLessThan: '${s.value}\uf8ff')
            .orderBy('targetNameLower');
      case AuditSearchKind.none:
        final w = f.window(now);
        if (w.start case final d?) {
          q = q.where('createdAt', isGreaterThanOrEqualTo: Fx.ts(d));
        }
        if (w.end case final d?) {
          q = q.where('createdAt', isLessThan: Fx.ts(d));
        }
    }
    return q.orderBy('createdAt', descending: true);
  }

  /// 20 logs per page (newest first; A–Z when searching by name).
  Future<PageResult<AuditLogModel>> logs(
    AuditFilter f, {
    required DateTime now,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) => safeCall(
    () => fetchPage(
      query: _query(f, now),
      fromMap: AuditLogModel.fromMap,
      startAfter: startAfter,
    ),
  );

  /// `count()` of the same filter (1 read per 1,000 logs).
  Future<int> countLogs(AuditFilter f, {required DateTime now}) =>
      safeCall(() => count(_query(f, now)));

  /// Up to [AuditLogic.exportCap] logs of the filter for CSV / PDF.
  Future<List<AuditLogModel>> exportLogs(
    AuditFilter f, {
    required DateTime now,
  }) => safeCall(() async {
    final s = await _query(f, now).limit(AuditLogic.exportCap).get();
    return [for (final d in s.docs) AuditLogModel.fromMap(d.data(), d.id)];
  });

  /// Actor picker: staff accounts (Organizer and above). Empty [raw] →
  /// the first 30 staff; otherwise a name prefix (`searchName`).
  Future<List<UserModel>> staff(String raw) => safeCall(() async {
    final users = db.collection(FirestorePaths.users);
    final q = raw.trim().toLowerCase();
    final s = q.isEmpty
        ? await users
              .where(
                'role',
                whereIn: [
                  UserRole.superAdmin.value,
                  UserRole.admin.value,
                  UserRole.organizer.value,
                ],
              )
              .limit(30)
              .get()
        : await users
              .where('searchName', isGreaterThanOrEqualTo: q)
              .where('searchName', isLessThan: '$q\uf8ff')
              .orderBy('searchName')
              .limit(30)
              .get();
    final list = [
      for (final d in s.docs) UserModel.fromMap(d.data(), d.id),
    ].where((u) => u.role.rank >= UserRole.organizer.rank).toList();
    list.sort((a, b) {
      final r = b.role.rank.compareTo(a.role.rank);
      return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  });

  /// One user (actor / target email in Log Details).
  Future<UserModel?> user(String uid) => safeCall(() async {
    final s = await db.collection(FirestorePaths.users).doc(uid).get();
    final data = s.data();
    return data == null ? null : UserModel.fromMap(data, s.id);
  });
}

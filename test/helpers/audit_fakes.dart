import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/user_model.dart';

import 'user_admin_fakes.dart';
import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock.
final Duration auditShift = testShiftFrom(DateTime.utc(2026, 10, 20));


/// M30 — fixed clock for repository / provider tests (Oct 20, 2026 PKT).
final auditNow = DateTime.utc(2026, 10, 20, 10).add(auditShift);

final auditSuper = testUser('sa', UserRole.superAdmin, name: 'Super Admin');
final auditAdmin = testUser('ad', UserRole.admin, name: 'Sara Admin');
final auditOrganizer = testUser(
  'or',
  UserRole.organizer,
  name: 'Bilal Organizer',
);
final auditStudent = testUser('st', UserRole.student, name: 'Ahmer Ali');

/// One stored log, written the way `AuditRepository._build` does.
Map<String, dynamic> auditDoc({
  required UserModel actor,
  required AuditAction action,
  required String targetId,
  required String targetName,
  required DateTime at,
  String targetType = 'user',
  Object? oldValue,
  Object? newValue,
  String? reason,
  Map<String, dynamic> meta = const {},
  bool searchable = true,
}) => {
  'actorId': actor.uid,
  'actorName': actor.name,
  'actorRole': actor.role.value,
  'action': action.value,
  'targetType': targetType,
  'targetId': targetId,
  'targetName': targetName,
  if (searchable) 'targetNameLower': targetName.toLowerCase(),
  'oldValue': oldValue,
  'newValue': newValue,
  'reason': reason,
  'meta': meta,
  'createdAt': Timestamp.fromDate(at),
};

/// Users + 7 logs: 6 recent (newest first: promotion, approval, refund,
/// cancellation, deactivation, settings) and 1 old venue log (40 days ago,
/// written before M30 → no `targetNameLower`).
Future<FakeFirebaseFirestore> seedAudit({DateTime? now}) async {
  final t = now ?? DateTime.now();
  final db = FakeFirebaseFirestore();
  await seedUsers(db, [auditSuper, auditAdmin, auditOrganizer, auditStudent]);
  final logs = db.collection(FirestorePaths.auditLogs);
  Future<void> add(String id, Map<String, dynamic> d) => logs.doc(id).set(d);
  await add(
    'log-promo',
    auditDoc(
      actor: auditSuper,
      action: AuditAction.roleChanged,
      targetId: 'st',
      targetName: 'Ahmer Ali',
      oldValue: 'student',
      newValue: 'admin',
      meta: {'email': 'st@mail.com', 'device': 'iPhone 16 Pro · iOS 18.2'},
      at: t.subtract(const Duration(minutes: 1)),
    ),
  );
  await add(
    'log-approve',
    auditDoc(
      actor: auditAdmin,
      action: AuditAction.eventApproved,
      targetType: 'event',
      targetId: 'ev1TechFestEvent00',
      targetName: 'Tech Fest',
      oldValue: 'pending',
      newValue: 'approved',
      at: t.subtract(const Duration(minutes: 2)),
    ),
  );
  await add(
    'log-refund',
    auditDoc(
      actor: auditOrganizer,
      action: AuditAction.refundProcessed,
      targetType: 'booking',
      targetId: 'bk1',
      targetName: 'Ibrahim Khan · Tech Fest',
      oldValue: 'confirmed',
      newValue: 'refunded',
      reason: 'Event moved',
      meta: {'amount': 4500, 'seats': 2, 'eventId': 'ev1'},
      at: t.subtract(const Duration(minutes: 3)),
    ),
  );
  await add(
    'log-cancel',
    auditDoc(
      actor: auditOrganizer,
      action: AuditAction.bookingCancelled,
      targetType: 'booking',
      targetId: 'bk2',
      targetName: 'Zara Noor · Tech Fest',
      oldValue: 'confirmed',
      newValue: 'cancelled',
      reason: 'User requested cancellation',
      meta: {'amount': 0, 'seats': 1, 'eventId': 'ev1'},
      at: t.subtract(const Duration(minutes: 4)),
    ),
  );
  await add(
    'log-deactivate',
    auditDoc(
      actor: auditSuper,
      action: AuditAction.userDeactivated,
      targetId: 'sj',
      targetName: 'Sara Javed',
      oldValue: true,
      newValue: false,
      reason: 'Violation of terms',
      meta: {'email': 'sj@mail.com'},
      at: t.subtract(const Duration(minutes: 5)),
    ),
  );
  await add(
    'log-settings',
    auditDoc(
      actor: auditSuper,
      action: AuditAction.settingsChanged,
      targetType: 'settings',
      targetId: 'app',
      targetName: 'System settings',
      oldValue: {'holdMinutes': 10, 'paymentMode': 'sandbox'},
      newValue: {'holdMinutes': 15, 'paymentMode': 'sandbox'},
      at: t.subtract(const Duration(minutes: 6)),
    ),
  );
  await add(
    'log-old',
    auditDoc(
      actor: auditAdmin,
      action: AuditAction.venueCreated,
      targetType: 'venue',
      targetId: 'vn1',
      targetName: 'Main Auditorium',
      meta: {'campus': 'Baghdad', 'capacity': 300},
      at: t.subtract(const Duration(days: 40)),
      searchable: false,
    ),
  );
  return db;
}

/// [n] approval logs by [auditAdmin], one minute apart (pagination).
Future<void> seedMany(FakeFirebaseFirestore db, int n, {DateTime? now}) async {
  final t = now ?? DateTime.now();
  for (var i = 0; i < n; i++) {
    await db
        .collection(FirestorePaths.auditLogs)
        .doc('bulk-${i.toString().padLeft(3, '0')}')
        .set(
          auditDoc(
            actor: auditAdmin,
            action: AuditAction.eventApproved,
            targetType: 'event',
            targetId: 'ev-$i',
            targetName: 'Event $i',
            oldValue: 'pending',
            newValue: 'approved',
            at: t.subtract(Duration(minutes: 10 + i)),
          ),
        );
  }
}

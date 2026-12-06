import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/data/models/audit_log_model.dart';
import 'package:unievent_360/data/models/user_model.dart';

import 'user_admin_fakes.dart';

/// M32 — the Super Admin who edits System Settings.
final UserModel settingsSuper = testUser(
  'sa',
  UserRole.superAdmin,
  name: 'Ahmer Ali',
);

final AuditActor settingsActor = AuditActor(
  uid: settingsSuper.uid,
  name: settingsSuper.name,
  role: settingsSuper.role,
);

/// `settings/app` + `settings/public` as saved by the app.
Future<FakeFirebaseFirestore> seedSettings([
  AppSettings s = const AppSettings(),
]) async {
  final db = FakeFirebaseFirestore();
  await db.doc(FirestorePaths.settingsApp).set(s.toMap());
  await db.doc(FirestorePaths.settingsPublic).set(s.publicPart.toMap());
  return db;
}

Future<Map<String, dynamic>> settingsDoc(
  FakeFirebaseFirestore db, [
  String path = FirestorePaths.settingsApp,
]) async => (await db.doc(path).get()).data() ?? const {};

/// Audit logs by action (oldest first is not guaranteed → by action).
Future<Map<String, Map<String, dynamic>>> settingsLogs(
  FakeFirebaseFirestore db,
) async {
  final s = await db.collection(FirestorePaths.auditLogs).get();
  return {for (final d in s.docs) '${d.data()['action']}': d.data()};
}

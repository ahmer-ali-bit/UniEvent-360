import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/services/staff_account_service.dart';
import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock.
final Duration userAdminShift = testShiftFrom(DateTime.utc(2026, 11, 1));


/// Records staff-login calls instead of using a second Firebase app.
class FakeStaffAccounts extends StaffAccountService {
  FakeStaffAccounts({this.failWith});

  /// Firebase Auth error code to throw from [createLogin].
  final String? failWith;
  final List<String> created = [];
  int discarded = 0;
  int finished = 0;

  @override
  Future<String> createLogin({
    required String email,
    required String password,
    required String name,
  }) async {
    final code = failWith;
    if (code != null) throw FirebaseAuthException(code: code);
    created.add(email);
    return 'new-${created.length}';
  }

  @override
  Future<void> discard() async => discarded++;

  @override
  Future<void> finish() async => finished++;
}

UserModel testUser(
  String uid,
  UserRole role, {
  String? name,
  bool active = true,
  DateTime? created,
  String? roll,
}) {
  final n = name ?? 'User $uid';
  return UserModel(
    uid: uid,
    name: n,
    searchName: n.toLowerCase(),
    email: '$uid@mail.com',
    rollNumber: roll,
    role: role,
    isActive: active,
    // Admins approve for the Department of IT unless a test says otherwise.
    scopeLevel: role == UserRole.admin ? EventLevel.department : null,
    scopeCode: role == UserRole.admin ? 'IT' : null,
    createdAt: created ?? DateTime.utc(2026, 10, 1).add(userAdminShift),
  );
}

/// Writes [users] into the fake `users` collection.
Future<void> seedUsers(FakeFirebaseFirestore db, List<UserModel> users) async {
  for (final u in users) {
    await db.doc(FirestorePaths.user(u.uid)).set(u.toMap());
  }
}

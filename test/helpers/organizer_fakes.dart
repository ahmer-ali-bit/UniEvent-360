import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';

import 'user_admin_fakes.dart';
import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock.
final Duration organizerShift = testShiftFrom(DateTime.utc(2026, 11, 1));


/// Organizer with M26 stats (department + events + ratings + since).
Future<void> seedOrganizer(
  FakeFirebaseFirestore db,
  UserModel u, {
  String dept = 'Computer Science',
  int events = 0,
  int ratingSum = 0,
  int ratingCount = 0,
  DateTime? since,
}) => db.doc(FirestorePaths.user(u.uid)).set({
  ...u.toMap(),
  'departmentName': dept,
  'eventsOrganized': events,
  'ratingSum': ratingSum,
  'ratingCount': ratingCount,
  'organizerSince': since == null ? null : Timestamp.fromDate(since),
});

/// Student / volunteer with a department and attended-events count.
Future<void> seedMember(
  FakeFirebaseFirestore db,
  UserModel u, {
  String dept = 'Information Technology',
  int attended = 0,
}) => db.doc(FirestorePaths.user(u.uid)).set({
  ...u.toMap(),
  'departmentName': dept,
  'eventsAttended': attended,
});

Future<void> seedEvent(
  FakeFirebaseFirestore db,
  String id, {
  required String organizerId,
  required String title,
  required DateTime start,
  EventStatus status = EventStatus.approved,
}) => db
    .collection(FirestorePaths.events)
    .doc(id)
    .set(
      EventModel(
        id: id,
        title: title,
        startAt: start,
        endAt: start.add(const Duration(hours: 3)),
        organizerId: organizerId,
        venueName: 'Main Auditorium',
        status: status,
      ).toMap(),
    );

/// An earlier "made Organizer" audit log by [actorId].
Future<void> seedPromotion(
  FakeFirebaseFirestore db, {
  required String actorId,
  required String targetName,
  required String email,
  required DateTime at,
}) => db.collection(FirestorePaths.auditLogs).add({
  'actorId': actorId,
  'actorName': 'Sara Admin',
  'actorRole': UserRole.admin.value,
  'action': AuditAction.roleChanged.value,
  'targetType': 'user',
  'targetId': 'x-$targetName',
  'targetName': targetName,
  'oldValue': UserRole.student.value,
  'newValue': UserRole.organizer.value,
  'reason': null,
  'meta': {'email': email},
  'createdAt': Timestamp.fromDate(at),
});

/// The M26 test world: an Admin, 3 organizers (1 deactivated), students,
/// a volunteer, the Super Admin, Riya's events and one promotion.
Future<void> seedOrganizerWorld(FakeFirebaseFirestore db) async {
  final now = DateTime.now();
  await seedUsers(db, [
    testUser('ad', UserRole.admin, name: 'Sara Admin'),
    testUser('sa', UserRole.superAdmin, name: 'Ahmer Boss'),
  ]);
  await seedOrganizer(
    db,
    testUser(
      'or1',
      UserRole.organizer,
      name: 'Riya Khan',
      roll: 'S23BSCS1M01009',
    ),
    events: 24,
    ratingSum: 110,
    ratingCount: 24,
    since: DateTime.utc(2024, 10, 5),
  );
  await seedOrganizer(
    db,
    testUser(
      'or2',
      UserRole.organizer,
      name: 'Ali Raza',
      roll: 'S23BSEE1M01020',
    ),
    dept: 'Electrical Engineering',
    events: 20,
    ratingSum: 90,
    ratingCount: 20,
    since: DateTime.utc(2024, 11, 2),
  );
  await seedOrganizer(
    db,
    testUser('or3', UserRole.organizer, name: 'Hina Shah', active: false),
    dept: 'Business Administration',
    events: 18,
    ratingSum: 85,
    ratingCount: 18,
    since: DateTime.utc(2024, 12, 1),
  );
  for (final (i, n) in ['Ayesha Noor', 'Bilal Ahmed', 'Zara Iqbal'].indexed) {
    await seedMember(
      db,
      testUser(
        's$i',
        UserRole.student,
        name: n,
        roll: 'S23BINFT1M0101$i',
        created: DateTime.utc(2026, 10, 2, i).add(organizerShift),
      ),
      attended: i * 3,
    );
  }
  await seedMember(
    db,
    testUser('v1', UserRole.volunteer, name: 'Kamran Volunteer'),
    attended: 6,
  );
  await seedEvent(
    db,
    'e1',
    organizerId: 'or1',
    title: 'Tech Expo 2026',
    start: now.add(const Duration(days: 10)),
  );
  await seedEvent(
    db,
    'e2',
    organizerId: 'or1',
    title: 'AI Workshop',
    start: now.add(const Duration(days: 20)),
    status: EventStatus.pending,
  );
  await seedEvent(
    db,
    'e3',
    organizerId: 'or1',
    title: 'Old Seminar',
    start: now.subtract(const Duration(days: 40)),
    status: EventStatus.completed,
  );
  await seedPromotion(
    db,
    actorId: 'ad',
    targetName: 'Riya Khan',
    email: 's23bscs1m01009@iub.edu.pk',
    at: now.subtract(const Duration(days: 2)),
  );
}

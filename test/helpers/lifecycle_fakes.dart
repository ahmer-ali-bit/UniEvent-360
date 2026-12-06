import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/venue_model.dart';
import 'package:unievent_360/data/repositories/lifecycle_repository.dart';

import 'approval_fakes.dart';
import 'booking_fakes.dart';
import 'discovery_fakes.dart';
import 'ticket_fakes.dart';
import 'user_admin_fakes.dart';
import 'venue_fakes.dart';

/// Live paid event 'ai' of 'org' (approver 'ad'): 5 Nov, 3–6 PM PKT at
/// `v1`, 120 seats.
EventModel lifeEvent({
  EventStatus status = EventStatus.approved,
  PendingChange? change,
}) => bookableEvent().copyWith(
  status: status,
  approverId: 'ad',
  totalCapacity: 120,
  pendingChange: change,
);

/// Main Auditorium (500), Seminar Hall (100, too small), Lecture Hall
/// (300), CS Lab 1 (maintenance).
final List<VenueModel> lifeVenues = [
  venueWorld[0],
  testVenue('v4', name: 'Seminar Hall', type: 'Hall', capacity: 100),
  testVenue('v5', name: 'Lecture Hall', type: 'Hall', capacity: 300),
  venueWorld[1],
];

/// A pending live payment of 'stu2' (1 × General, Rs. 500).
BookingModel verifyingBooking() => BookingModel.fromMap({
  ...paidBooking(status: BookingStatus.pending, total: 500).toMap(),
  'userId': 'stu2',
  'quantity': 1,
  'unitPrice': 500,
  'paymentMode': 'live',
}, 'ai_stu2');

/// Event + inventory + `walletBooking()` (2 active tickets of 'stu') +
/// venues + the admin, organizer and Super Admin.
Future<FakeFirebaseFirestore> seedLifecycle({
  EventModel? event,
  bool verifying = false,
}) async {
  final db = await seedWallet(event: event ?? lifeEvent());
  await seedVenues(db, lifeVenues);
  await seedUsers(db, [approvalAdmin, approvalOrganizer, approvalSuper]);
  if (verifying) {
    final b = verifyingBooking();
    await db.doc(FirestorePaths.booking(b.id)).set(b.toMap());
  }
  return db;
}

LifecycleRepository lifecycleRepo(FakeFirebaseFirestore db, {DateTime? now}) =>
    LifecycleRepository(firestore: db, clock: () => now ?? discoNow);

/// Notifications of [uid] with [type].
Future<List<Map<String, dynamic>>> noticesOf(
  FakeFirebaseFirestore db,
  String uid,
  String type,
) async {
  final s = await db
      .collection(FirestorePaths.notifications)
      .where('userId', isEqualTo: uid)
      .where('type', isEqualTo: type)
      .get();
  return [for (final d in s.docs) d.data()];
}

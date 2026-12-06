import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/audit_repository.dart';
import 'package:unievent_360/data/repositories/feedback_repository.dart';
import 'package:unievent_360/data/repositories/settings_repository.dart';

import 'booking_fakes.dart';
import 'ticket_fakes.dart';
import 'user_admin_fakes.dart';

/// Owner of the rated event ('org').
final feedbackOrganizer = testUser(
  'org',
  UserRole.organizer,
  name: 'Ali Organizer',
);

/// 'ai' of 'org': 3 h long, ended [ago] before [now].
EventModel endedEvent({
  required DateTime now,
  Duration ago = const Duration(days: 1),
  EventStatus status = EventStatus.completed,
}) {
  final end = now.subtract(ago);
  return bookableEvent().copyWith(
    status: status,
    startAt: end.subtract(const Duration(hours: 3)),
    endAt: end,
  );
}

/// [endedEvent] + 'stu' booking with seats [seats] (seat 1 used by
/// default) + the organizer + a [windowDays] feedback window.
Future<FakeFirebaseFirestore> seedFeedback({
  required DateTime now,
  Duration ago = const Duration(days: 1),
  EventStatus status = EventStatus.completed,
  List<TicketStatus> seats = const [TicketStatus.used, TicketStatus.active],
  int windowDays = 7,
}) async {
  final e = endedEvent(now: now, ago: ago, status: status);
  final w = walletBooking();
  final b = BookingModel.fromMap({
    ...w.toMap(),
    'eventStartAt': Timestamp.fromDate(e.startAt),
  }, w.id);
  final db = await seedWallet(event: e, booking: b, seats: seats);
  await db
      .doc(FirestorePaths.settingsApp)
      .set(AppSettings(feedbackWindowDays: windowDays).toMap());
  await seedUsers(db, [feedbackOrganizer]);
  return db;
}

FeedbackRepository feedbackRepo(FakeFirebaseFirestore db, DateTime now) =>
    FeedbackRepository(firestore: db, clock: () => now);

SettingsRepository settingsRepoOf(FakeFirebaseFirestore db) =>
    SettingsRepository(
      firestore: db,
      audit: AuditRepository(firestore: db),
    );

Future<Map<String, dynamic>> docData(
  FakeFirebaseFirestore db,
  String path,
) async => (await db.doc(path).get()).data() ?? const {};

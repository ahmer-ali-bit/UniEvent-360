import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/analytics_repository.dart';

import 'approval_fakes.dart';
import 'report_fakes.dart';
import 'user_admin_fakes.dart';
import 'test_clock.dart';

/// M28 tests share the M24 clock: 25 Oct 2026, 12:00 PM PKT.
DateTime get analyticsNow => reportNow;

AnalyticsRepository analyticsRepo(
  FakeFirebaseFirestore db, {
  DateTime Function()? clock,
}) => AnalyticsRepository(firestore: db, clock: clock ?? () => reportNow);

/// A held event with a level / department / category.
EventModel analyticsEvent(
  String id, {
  required DateTime start,
  EventStatus status = EventStatus.completed,
  EventLevel level = EventLevel.department,
  String? department,
  String category = 'workshop',
  int bookings = 0,
  int scanned = 0,
  int ratingSum = 0,
  int ratingCount = 0,
}) => reportEvent(
  id,
  title: 'Event $id',
  start: start,
  status: status,
  bookings: bookings,
  scanned: scanned,
  ratingSum: ratingSum,
  ratingCount: ratingCount,
).copyWith(level: level, departmentCode: department, category: category);

/// University data on 25 Oct 2026:
/// - Users: 2 in Jun, 1 Aug, 1 Sep, 3 Oct → 7 now, 4 before 26 Sep.
/// - Held this month: e1 (IT), e2 (CS), e3 (faculty), `live` (IT, now)
///   = 4 events, 20 bookings, 12 scanned, 13★ / 3 ratings.
///   Not held: future, draft, cancelled. September: e6. March: e8.
/// - Daily stats: Oct revenue 3,200 (+500 sandbox, 100 refunds), Sep 600.
/// - 1 refund today on 'ad' events (+1 of another organizer), 2
///   questions with 3+ reports, 2 approvals for 'ad'.
Future<FakeFirebaseFirestore> seedAnalytics() async {
  final db = FakeFirebaseFirestore();
  await seedUsers(db, [
    testUser('u1', UserRole.student, created: pkt(6, 10)),
    testUser('u2', UserRole.student, created: pkt(6, 11)),
    testUser('u3', UserRole.organizer, created: pkt(8, 5)),
    testUser('u4', UserRole.student, created: pkt(9, 15)),
    testUser('u5', UserRole.student, created: pkt(10, 3)),
    testUser('u6', UserRole.volunteer, created: pkt(10, 3)),
    testUser('ad', UserRole.admin, name: 'Sara Admin', created: pkt(10, 20)),
  ]);
  final events = [
    analyticsEvent(
      'e1',
      start: pkt(10, 10),
      department: 'IT',
      bookings: 10,
      scanned: 8,
      ratingSum: 9,
      ratingCount: 2,
    ),
    analyticsEvent(
      'e2',
      start: pkt(10, 20),
      status: EventStatus.approved,
      department: 'CS',
      bookings: 6,
      scanned: 3,
      ratingSum: 4,
      ratingCount: 1,
    ),
    analyticsEvent(
      'e3',
      start: pkt(10, 22),
      status: EventStatus.postponed,
      level: EventLevel.faculty,
      category: 'seminar',
      bookings: 4,
      scanned: 1,
    ),
    analyticsEvent(
      'live',
      start: pkt(10, 25, 11),
      status: EventStatus.approved,
      department: 'IT',
      category: 'talk',
    ),
    analyticsEvent(
      'future',
      start: pkt(10, 28),
      status: EventStatus.approved,
      department: 'IT',
    ),
    analyticsEvent(
      'draft',
      start: pkt(10, 15),
      status: EventStatus.draft,
      department: 'IT',
    ),
    analyticsEvent(
      'gone',
      start: pkt(10, 24),
      status: EventStatus.cancelled,
      department: 'IT',
    ),
    analyticsEvent(
      'e6',
      start: pkt(9, 12),
      level: EventLevel.university,
      bookings: 5,
      scanned: 5,
    ),
    analyticsEvent('e8', start: pkt(3, 10), department: 'SE'),
    pendingEvent('p1'),
    changeEvent('c1', PendingChangeType.cancel),
  ];
  for (final e in events) {
    await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
  }
  await db.doc(FirestorePaths.eventLiveStats('live')).set({
    'scanned': 31,
    'valid': 30,
  });
  for (final (day, data) in [
    (
      shiftDayKey(10, 5),
      {
        'revenueLive': 1000,
        'revenueCash': 200,
        'revenueSandbox': 500,
        'refunds': 100,
        'bookings': 3,
      },
    ),
    (shiftDayKey(10, 20), {'revenueLive': 2000, 'bookings': 2}),
    (shiftDayKey(9, 10), {'revenueLive': 600, 'bookings': 1}),
  ]) {
    await db.doc('stats/daily_$day').set({'date': day, ...data});
  }
  await db.doc(FirestorePaths.statsGlobal).set({'revenueLive': 99999});
  await db.doc('stats/monthly_${shiftMonthKey(10, 15)}').set({
    'month': shiftMonthKey(10, 15),
    'revenueLive': 99999,
  });
  for (final (id, org, status, at) in [
    ('r1', 'ad', BookingStatus.refunded, pkt(10, 25, 9)),
    ('r2', 'ad', BookingStatus.confirmed, pkt(10, 24, 18)),
    ('r3', 'ad', BookingStatus.cancelled, pkt(10, 25, 10)),
    ('r4', 'other', BookingStatus.refunded, pkt(10, 25, 9)),
  ]) {
    await db.doc(FirestorePaths.booking(id)).set({
      'organizerId': org,
      'status': status.value,
      'refund': {'amount': 300, 'processedAt': Timestamp.fromDate(at)},
    });
  }
  for (final (event, id, reports, hidden) in [
    ('e1', 'q1', 4, false),
    ('e1', 'q2', 1, false),
    ('e2', 'q3', 5, true),
  ]) {
    await db.doc(FirestorePaths.question(event, id)).set({
      'uid': 'u1',
      'name': 'Ali Raza',
      'text': 'Question $id',
      'likes': 0,
      'isPinned': false,
      'isHidden': hidden,
      'reportCount': reports,
      'replyCount': 0,
      'createdAt': Timestamp.fromDate(pkt(10, 20)),
    });
  }
  return db;
}

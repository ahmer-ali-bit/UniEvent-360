import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/repositories/system_analytics_repository.dart';

import 'analytics_fakes.dart';
import 'report_fakes.dart';
import 'user_admin_fakes.dart';
import 'test_clock.dart';

/// M31 shares the M24 / M28 clock: 25 Oct 2026, 12:00 PM PKT.
DateTime get systemNow => reportNow;

SystemAnalyticsRepository systemRepo(
  FakeFirebaseFirestore db, {
  DateTime Function()? clock,
}) => SystemAnalyticsRepository(firestore: db, clock: clock ?? () => reportNow);

/// University data on 25 Oct 2026:
/// - Users: IT ×3 (u1 attended 5, u2 attended 2), CS ×1, staff without a
///   department ×2 (org1, sa). u1 + u2 signed in today, u3 last week.
/// - Held events: e1 (org1, 10 bookings, Rs 3,000 live + 500 cash),
///   e2 (org2, 6 bookings, Rs 800 sandbox), e3 (org1, 4 bookings, no
///   money). Pending p1, draft d1. e1 has 2 scans.
/// - org1 is managed by 'sa'; org2 by another admin (private, #11).
/// - Bookings: org1 confirmed live 2,000 + walk-in cash 500 (+ a refunded
///   1,000 that does not count); org2 confirmed sandbox 800.
/// - Daily stats: Oct 5 + Oct 20 + today (Oct 3,200 real, 500 sandbox),
///   Sep 10 (600). August has a saved rollup (400).
Future<FakeFirebaseFirestore> seedSystem() async {
  final db = FakeFirebaseFirestore();
  await seedUsers(db, [
    testUser('u1', UserRole.student, name: 'Ali Raza').copyWith(
      departmentCode: 'IT',
      eventsAttended: 5,
      lastLoginAt: pkt(10, 25, 9),
    ),
    testUser('u2', UserRole.volunteer, name: 'Sana Khan').copyWith(
      departmentCode: 'IT',
      eventsAttended: 2,
      lastLoginAt: pkt(10, 25, 8),
    ),
    testUser(
      'u3',
      UserRole.student,
    ).copyWith(departmentCode: 'IT', lastLoginAt: pkt(10, 21)),
    testUser('u4', UserRole.student).copyWith(departmentCode: 'CS'),
    testUser('org1', UserRole.organizer, name: 'Bilal Organizer'),
    testUser('sa', UserRole.superAdmin, name: 'Super Admin'),
  ]);
  await db.doc(FirestorePaths.user('org1')).update({'managerId': 'sa'});
  final events = [
    analyticsEvent(
      'e1',
      start: pkt(10, 10),
      department: 'IT',
      bookings: 10,
    ).copyWith(organizerId: 'org1', organizerName: 'Bilal Organizer'),
    analyticsEvent(
      'e2',
      start: pkt(10, 20),
      status: EventStatus.approved,
      level: EventLevel.university,
      category: 'seminar',
      bookings: 6,
    ).copyWith(organizerId: 'org2', organizerName: 'Hina Organizer'),
    analyticsEvent(
      'e3',
      start: pkt(10, 22),
      department: 'CS',
      bookings: 4,
    ).copyWith(organizerId: 'org1', organizerName: 'Bilal Organizer'),
    analyticsEvent(
      'p1',
      start: pkt(11, 5),
      status: EventStatus.pending,
    ).copyWith(organizerId: 'org1'),
    analyticsEvent(
      'd1',
      start: pkt(11, 6),
      status: EventStatus.draft,
    ).copyWith(organizerId: 'org1'),
  ];
  for (final e in events) {
    await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
  }
  await db.doc(FirestorePaths.eventLiveStats('e1')).set({
    'revenueLive': 3000,
    'revenueCash': 500,
  });
  await db.doc(FirestorePaths.eventLiveStats('e2')).set({
    'revenueSandbox': 800,
  });
  for (final (id, org, mode, status, total) in [
    ('b1', 'org1', PaymentMode.live, BookingStatus.confirmed, 2000),
    ('b2', 'org1', PaymentMode.offline, BookingStatus.confirmed, 500),
    ('b3', 'org1', PaymentMode.live, BookingStatus.refunded, 1000),
    ('b4', 'org2', PaymentMode.sandbox, BookingStatus.confirmed, 800),
  ]) {
    await db.doc(FirestorePaths.booking(id)).set({
      'organizerId': org,
      'paymentMode': mode.value,
      'status': status.value,
      'total': total,
    });
  }
  for (final (day, data) in [
    (
      shiftDayKey(10, 5),
      {
        'revenueLive': 1000,
        'revenueCash': 200,
        'revenueSandbox': 500,
        'refunds': 100,
        'bookings': 3,
        'newUsers': 2,
        'scans': 4,
      },
    ),
    (shiftDayKey(10, 20), {'revenueLive': 2000, 'bookings': 2, 'newUsers': 1}),
    (shiftDayKey(10, 25), {'bookings': 2, 'newUsers': 1, 'scans': 3}),
    (shiftDayKey(9, 10), {'revenueLive': 600, 'bookings': 1}),
  ]) {
    await db.doc('stats/daily_$day').set({'date': day, ...data});
  }
  await db.doc('stats/monthly_${shiftMonthKey(8, 15)}').set({
    'month': shiftMonthKey(8, 15),
    'revenueLive': 400,
    'bookings': 1,
  });
  await db.doc(FirestorePaths.statsGlobal).set({
    'totalUsers': 6,
    'totalEvents': 5,
    'totalBookings': 4,
    'revenueLive': 3000,
    'revenueCash': 500,
    'revenueSandbox': 800,
    'refundsTotal': 1000,
  });
  await db.doc(FirestorePaths.event('e1')).update({'counters.scanned': 2});
  await db.doc('${FirestorePaths.auditLogs}/l1').set({'action': 'x'});
  return db;
}

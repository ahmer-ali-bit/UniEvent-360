import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/report_repository.dart';

import 'event_fakes.dart';
import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock.
final Duration reportShift = testShiftFrom(DateTime.utc(2026, 10, 25));


/// Fixed "now" for M24 tests: 25 Oct 2026, 12:00 PM PKT.
final DateTime reportNow = DateTime.utc(2026, 10, 25, 7).add(reportShift);

/// [day] of [month] 2026 at [hour]:00 PKT, moved by [reportShift].
DateTime pkt(int month, int day, [int hour = 12]) =>
    DateUtilsX.fromPkt(2026, month, day, hour).add(reportShift);

ReportRepository reportRepo(
  FakeFirebaseFirestore db, {
  DateTime Function()? clock,
}) => ReportRepository(firestore: db, clock: clock ?? () => reportNow);

/// An event of 'org' with counters and General + VIP tiers (no cover:
/// widget tests have no image cache).
EventModel reportEvent(
  String id, {
  String title = 'AI Innovation Summit',
  required DateTime start,
  String organizerId = 'org',
  EventStatus status = EventStatus.completed,
  int bookings = 0,
  int scanned = 0,
  int ratingSum = 0,
  int ratingCount = 0,
}) =>
    testEvent(
      id,
      title: title,
      organizerId: organizerId,
      status: status,
      start: start,
      end: start.add(const Duration(hours: 3)),
    ).copyWith(
      coverUrl: '',
      tiers: const {
        'general': TicketTier(
          id: 'general',
          name: 'General',
          studentPrice: 300,
          outsiderPrice: 500,
          capacity: 150,
          order: 1,
        ),
        'vip': TicketTier(
          id: 'vip',
          name: 'VIP',
          studentPrice: 1000,
          outsiderPrice: 1000,
          capacity: 50,
          order: 2,
        ),
      },
      counters: EventCounters(
        bookings: bookings,
        scanned: scanned,
        ratingSum: ratingSum,
        ratingCount: ratingCount,
      ),
    );

/// Only the fields M24 reads. `refund` is always a map (fake_cloud_firestore
/// cannot `sum()` through a null parent; Firestore skips it).
Map<String, dynamic> reportBooking({
  required String eventId,
  required DateTime created,
  String organizerId = 'org',
  BookingStatus status = BookingStatus.confirmed,
  BookingChannel channel = BookingChannel.online,
  PaymentMode mode = PaymentMode.sandbox,
  String tierId = 'general',
  int total = 600,
  int refund = 0,
}) => {
  'eventId': eventId,
  'organizerId': organizerId,
  'status': status.value,
  'channel': channel.value,
  'paymentMode': mode.value,
  'tierId': tierId,
  'total': total,
  'refund': {'amount': refund},
  'createdAt': Timestamp.fromDate(created),
};

/// Organizer 'org' in Oct 2026:
/// - `ai` (20 Oct, completed): 6 seats, 4 scanned, 4.5★ from 2 ratings.
/// - `web` (24 Oct, ended): 2 seats, 2 scanned.
/// - `sep` (30 Sep), a draft and another organizer's event.
/// This month: revenue 3,800 from 5 bookings (Sep 1–25: 1,000).
Future<FakeFirebaseFirestore> seedReports() async {
  final db = FakeFirebaseFirestore();
  final events = [
    reportEvent(
      'ai',
      start: pkt(10, 20, 10),
      bookings: 6,
      scanned: 4,
      ratingSum: 9,
      ratingCount: 2,
    ),
    reportEvent(
      'web',
      title: 'Web Dev Bootcamp',
      start: pkt(10, 24, 9),
      status: EventStatus.approved,
      bookings: 2,
      scanned: 2,
    ),
    reportEvent('sep', title: 'September Meetup', start: pkt(9, 30)),
    reportEvent(
      'draft',
      title: 'Draft Event',
      start: pkt(10, 22),
      status: EventStatus.draft,
    ),
    reportEvent(
      'other',
      title: 'Other Event',
      start: pkt(10, 15),
      organizerId: 'x',
    ),
  ];
  for (final e in events) {
    await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
  }
  final bookings = {
    'b1': reportBooking(eventId: 'ai', created: pkt(10, 18)),
    'b2': reportBooking(
      eventId: 'ai',
      created: pkt(10, 19),
      mode: PaymentMode.live,
      tierId: 'vip',
      total: 2000,
    ),
    'b3': reportBooking(
      eventId: 'ai',
      created: pkt(10, 20),
      channel: BookingChannel.walkIn,
      mode: PaymentMode.offline,
      total: 300,
    ),
    'b4': reportBooking(
      eventId: 'ai',
      created: pkt(10, 18),
      status: BookingStatus.refunded,
      refund: 600,
    ),
    'b5': reportBooking(
      eventId: 'ai',
      created: pkt(10, 18),
      status: BookingStatus.cancelled,
      total: 300,
    ),
    'b6': reportBooking(eventId: 'ai', created: pkt(10, 19), refund: 300),
    'b7': reportBooking(eventId: 'web', created: pkt(10, 24)),
    'b8': reportBooking(eventId: 'sep', created: pkt(9, 28), total: 500),
    'b9': reportBooking(eventId: 'sep', created: pkt(9, 10), total: 1000),
    'b10': reportBooking(
      eventId: 'other',
      organizerId: 'x',
      created: pkt(10, 20),
      total: 9999,
    ),
    'b11': reportBooking(
      eventId: 'ai',
      created: pkt(10, 21),
      status: BookingStatus.pending,
      mode: PaymentMode.live,
      total: 2000,
    ),
  };
  for (final b in bookings.entries) {
    await db.doc(FirestorePaths.booking(b.key)).set(b.value);
  }
  await db.doc(FirestorePaths.eventLiveStats('ai')).set({
    'scanned': 5,
    'valid': 4,
    'gateCounts': {'Gate 1': 3, 'Gate 2': 1},
    'hourly': {'10': 3, '11': 1},
  });
  for (final (tier, cap, sold) in [('general', 150, 4), ('vip', 50, 2)]) {
    await db.doc(FirestorePaths.inventoryTier('ai', tier)).set({
      'tierId': tier,
      'name': tier,
      'capacity': cap,
      'sold': sold,
    });
  }
  for (final (uid, name, rating, review) in [
    ('u1', 'Sara Khan', 5, 'Great talks and smooth entry.'),
    ('u2', 'Bilal', 4, ''),
  ]) {
    await db.doc(FirestorePaths.feedback('ai', uid)).set({
      'name': name,
      'rating': rating,
      'review': review,
      'createdAt': Timestamp.fromDate(pkt(10, 21)),
    });
  }
  for (final (uid, status) in [
    ('w1', WaitlistStatus.converted),
    ('w2', WaitlistStatus.waiting),
    ('w3', WaitlistStatus.expired),
  ]) {
    await db.doc(FirestorePaths.waitlistEntry('ai', uid)).set({
      'status': status.value,
    });
  }
  for (final (uid, name, gate, scans, active) in [
    ('v1', 'Hamza', 'Gate 1', 3, true),
    ('v2', 'Ayesha', 'Gate 2', 1, false),
    ('v3', 'Zain', 'Gate 1', 0, true),
  ]) {
    await db.doc(FirestorePaths.volunteerAssignment('ai', uid)).set({
      'eventId': 'ai',
      'organizerId': 'org',
      'volunteerId': uid,
      'volunteerName': name,
      'gate': gate,
      'scanCount': scans,
      'isActive': active,
    });
  }
  return db;
}

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/report_repository.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';

import '../helpers/report_fakes.dart';

/// M24 — overview + event report from aggregates, cache, ownership.
void main() {
  late FakeFirebaseFirestore db;
  late DateTime now;
  late ReportRepository repo;

  setUp(() async {
    db = await seedReports();
    now = reportNow;
    repo = reportRepo(db, clock: () => now);
  });

  ReportPeriod period(ReportRange r) => ReportPeriod.of(r, reportNow);

  group('overview', () {
    test('this month: revenue, bookings, trend, buckets', () async {
      final d = await repo.overview('org', period(ReportRange.thisMonth));
      expect(d.totalRevenue, 3800);
      expect(d.totalBookings, 5);
      expect(d.previous.net, 1000);
      expect(d.revenueTrend, closeTo(280, 0.001));
      expect(d.buckets, hasLength(25));
      expect(d.money[17].net, 600); // 18 Oct
      expect(d.money[18].net, 2300); // 19 Oct: 2,000 + (600 − 300)
      expect(d.hasRevenue, isTrue);
    });

    test('events: mine, reportable, newest first, KPIs', () async {
      final d = await repo.overview('org', period(ReportRange.thisMonth));
      expect(d.events.map((e) => e.id), ['web', 'ai']);
      expect(d.revenue, {'web': 600, 'ai': 3200});
      expect(d.attendance, 0.75);
      expect(d.rating, (4.5, 2));
      expect(d.reads, lessThan(65));
    });

    test('last 30 days adds late September', () async {
      final d = await repo.overview('org', period(ReportRange.last30));
      expect(d.totalRevenue, 4300);
      expect(d.totalBookings, 6);
      expect(d.events.map((e) => e.id), ['web', 'ai', 'sep']);
      expect(d.previous.net, 1000);
    });

    test('nothing for an organizer without data', () async {
      final d = await repo.overview('nobody', period(ReportRange.thisMonth));
      expect(d.totalRevenue, 0);
      expect(d.hasRevenue, isFalse);
      expect(d.events, isEmpty);
      expect(d.revenueTrend, isNull);
      expect(d.attendance, isNull);
    });

    test('10-minute cache, force refresh and expiry', () async {
      final p = period(ReportRange.thisMonth);
      final first = await repo.overview('org', p);
      await db
          .doc(FirestorePaths.booking('b12'))
          .set(reportBooking(eventId: 'ai', created: pkt(10, 25, 9)));
      expect(identical(await repo.overview('org', p), first), isTrue);
      now = reportNow.add(const Duration(minutes: 9));
      expect((await repo.overview('org', p)).totalRevenue, 3800);
      expect((await repo.overview('org', p, force: true)).totalRevenue, 4400);
      await db
          .doc(FirestorePaths.booking('b13'))
          .set(reportBooking(eventId: 'ai', created: pkt(10, 25, 10)));
      now = reportNow.add(const Duration(minutes: 20));
      expect((await repo.overview('org', p)).totalRevenue, 5000);
    });

    test('eventRevenue for "View All" rows', () async {
      final d = await repo.overview('org', period(ReportRange.last30));
      expect(await repo.eventRevenue('org', d.events), {
        'web': 600,
        'ai': 3200,
        'sep': 1500,
      });
    });
  });

  group('event report', () {
    test('bookings breakdown, revenue split and tiers', () async {
      final r = await repo.eventReport('org', 'ai');
      expect(r.online.count, 3);
      expect(r.walkIn.count, 1);
      expect(r.closedCount, 2);
      expect(r.bookingsTotal, 6);
      expect(r.revenue, 3200);
      expect(r.liveRevenue, 2000);
      expect(r.sandboxRevenue, 900);
      expect(r.cashRevenue, 300);
      expect(
        [for (final t in r.tiers) (t.name, t.money.net, t.sold)],
        [('General', 1200, 4), ('VIP', 2000, 2)],
      );
      expect(r.refundCount, 1);
      expect(r.refundAmount, 900);
    });

    test('attendance, gates and peak hour from stats/live', () async {
      final r = await repo.eventReport('org', 'ai');
      expect(r.scanned, 4);
      expect(r.seats, 6);
      expect(r.attendance, closeTo(0.667, 0.001));
      expect(r.gates, [('Gate 1', 3), ('Gate 2', 1)]);
      expect(r.peakHour, 10);
    });

    test('feedback, waitlist and volunteer scans', () async {
      final r = await repo.eventReport('org', 'ai');
      expect(r.stars, [0, 0, 0, 1, 1]);
      expect(r.rating, 4.5);
      expect(r.topReviews.map((f) => f.name), ['Sara Khan']);
      expect(r.waitJoined, 3);
      expect(r.waitConverted, 1);
      expect(r.waitRate, closeTo(0.333, 0.001));
      expect(r.scanners.map((a) => a.volunteerName), ['Hamza', 'Ayesha']);
      expect(r.volunteerScans, 4);
      expect(r.reads, lessThan(50));
    });

    test('revenue matches the overview row', () async {
      final d = await repo.overview('org', period(ReportRange.thisMonth));
      final r = await repo.eventReport('org', 'ai');
      expect(r.revenue, d.revenue['ai']);
    });

    test('empty event: zeros, no stats doc', () async {
      final r = await repo.eventReport('org', 'sep');
      expect(r.bookingsTotal, 2);
      expect(r.scanned, 0);
      expect(r.gates, isEmpty);
      expect(r.peakHour, isNull);
      expect(r.rating, isNull);
      expect(r.waitRate, isNull);
      expect(r.scanners, isEmpty);
    });

    test('another organizer\'s event → permission-denied', () async {
      expect(
        () => repo.eventReport('org', 'other'),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
    });

    test('missing event → not-found', () async {
      expect(
        () => repo.eventReport('org', 'nope'),
        throwsA(isA<AppException>().having((e) => e.code, 'code', 'not-found')),
      );
    });

    test('cached until forced', () async {
      final first = await repo.eventReport('org', 'ai');
      await db.doc(FirestorePaths.feedback('ai', 'u3')).set({
        'name': 'New',
        'rating': 1,
      });
      expect(identical(await repo.eventReport('org', 'ai'), first), isTrue);
      final fresh = await repo.eventReport('org', 'ai', force: true);
      expect(fresh.stars.first, 1);
    });
  });
}

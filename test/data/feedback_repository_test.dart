import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/feedback_fakes.dart';
import '../helpers/ticket_fakes.dart';

void main() {
  final now = discoNow;
  final stu = student();
  final b = walletBooking();
  final used = ticketOf(b, 1).ticketId;
  final active = ticketOf(b, 2).ticketId;

  Future<Map<String, dynamic>> counters(FakeFirebaseFirestore db) async =>
      Map<String, dynamic>.from(
        (await docData(db, FirestorePaths.event('ai')))['counters'] as Map,
      );

  group('load', () {
    test('event + my used ticket + no rating yet', () async {
      final db = await seedFeedback(now: now);
      final c = await feedbackRepo(db, now).load(eventId: 'ai', uid: 'stu');
      expect(c.event.id, 'ai');
      expect(c.ticket?.ticketId, used);
      expect(c.mine, isNull);
    });

    test('no used ticket → null', () async {
      final db = await seedFeedback(
        now: now,
        seats: const [TicketStatus.active],
      );
      final c = await feedbackRepo(db, now).load(eventId: 'ai', uid: 'stu');
      expect(c.ticket, isNull);
    });

    test('missing event → not found', () async {
      final db = await seedFeedback(now: now);
      await expectLater(
        feedbackRepo(db, now).load(eventId: 'nope', uid: 'stu'),
        throwsA(isA<AppException>().having((e) => e.code, 'code', 'not-found')),
      );
    });
  });

  group('submit', () {
    test('rate 4 → feedback + event + organizer totals', () async {
      final db = await seedFeedback(now: now);
      final saved = await feedbackRepo(db, now).submit(
        user: stu,
        eventId: 'ai',
        ticketId: used,
        rating: 4,
        review: '  Great talk  ',
        tags: const ['On Time', 'Great Speaker', 'Free Food'],
        windowDays: 7,
      );
      expect(saved.rating, 4);
      final fb = await docData(db, FirestorePaths.feedback('ai', 'stu'));
      expect(fb['rating'], 4);
      expect(fb['ticketId'], used);
      expect(fb['review'], 'Great talk');
      expect(fb['quickTags'], ['Great Speaker', 'On Time']);
      expect(fb['createdAt'], isNotNull);
      // The seeded event already has 10 ratings (sum 48).
      final c = await counters(db);
      expect((c['ratingSum'], c['ratingCount']), (52, 11));
      final org = await docData(db, FirestorePaths.user('org'));
      expect((org['ratingSum'], org['ratingCount']), (4, 1));
      expect(org['lastRatedEvent'], 'ai');
    });

    test('edit 4 → 5 adjusts without a double count', () async {
      final db = await seedFeedback(now: now);
      final repo = feedbackRepo(db, now);
      Future<void> rate(int r, [String review = '']) => repo.submit(
        user: stu,
        eventId: 'ai',
        ticketId: used,
        rating: r,
        review: review,
        tags: const [],
        windowDays: 7,
      );
      await rate(4);
      final created = (await docData(
        db,
        FirestorePaths.feedback('ai', 'stu'),
      ))['createdAt'];
      await rate(5);
      var c = await counters(db);
      expect((c['ratingSum'], c['ratingCount']), (53, 11));
      final org = await docData(db, FirestorePaths.user('org'));
      expect((org['ratingSum'], org['ratingCount']), (5, 1));
      await rate(5, 'Loved it');
      c = await counters(db);
      expect((c['ratingSum'], c['ratingCount']), (53, 11));
      final fb = await docData(db, FirestorePaths.feedback('ai', 'stu'));
      expect(fb['review'], 'Loved it');
      expect(fb['createdAt'], created);
    });

    Future<void> denied(Future<Object?> f, String text) => expectLater(
      f,
      throwsA(
        isA<AppException>().having((e) => e.message, 'msg', contains(text)),
      ),
    );

    test('a non-attendee cannot rate', () async {
      final db = await seedFeedback(now: now);
      await denied(
        feedbackRepo(db, now).submit(
          user: stu,
          eventId: 'ai',
          ticketId: active,
          rating: 4,
          review: '',
          tags: const [],
          windowDays: 7,
        ),
        'scanned at the gate',
      );
      expect((await counters(db))['ratingCount'], 10);
    });

    test('blocked after the window, before the end, when cancelled', () async {
      final db = await seedFeedback(now: now);
      Future<Object?> at(DateTime t) => feedbackRepo(db, t).submit(
        user: stu,
        eventId: 'ai',
        ticketId: used,
        rating: 4,
        review: '',
        tags: const [],
        windowDays: 7,
      );
      await denied(at(now.add(const Duration(days: 7))), 'Feedback closed');
      await denied(at(now.subtract(const Duration(days: 2))), 'after it ends');
      final gone = await seedFeedback(now: now, status: EventStatus.cancelled);
      await denied(
        feedbackRepo(gone, now).submit(
          user: stu,
          eventId: 'ai',
          ticketId: used,
          rating: 4,
          review: '',
          tags: const [],
          windowDays: 7,
        ),
        'cancelled',
      );
    });

    test('rating and review are validated first', () async {
      final db = await seedFeedback(now: now);
      final repo = feedbackRepo(db, now);
      await denied(
        repo.submit(
          user: stu,
          eventId: 'ai',
          ticketId: used,
          rating: 0,
          review: '',
          tags: const [],
          windowDays: 7,
        ),
        'Tap a star',
      );
      await denied(
        repo.submit(
          user: stu,
          eventId: 'ai',
          ticketId: used,
          rating: 3,
          review: 'x' * 501,
          tags: const [],
          windowDays: 7,
        ),
        '500',
      );
    });
  });
}

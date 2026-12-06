import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/features/feedback/logic/feedback_logic.dart';
import 'package:unievent_360/providers/feedback_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/feedback_fakes.dart';
import '../helpers/notification_fakes.dart';

void main() {
  final now = discoNow;

  FeedbackProvider make(
    FakeFirebaseFirestore? db, {
    String uid = 'stu',
    int days = 7,
  }) => FeedbackProvider(
    auth: FakeAuth()..signIn(student(uid: uid)),
    settings: FakeSettings(
      settingsRepoOf(db ?? FakeFirebaseFirestore()),
      AppSettings(feedbackWindowDays: days),
    ),
    repository: db == null ? null : feedbackRepo(db, now),
    eventId: 'ai',
    clock: () => now,
  );

  test('first rating: empty form, submit after a star', () async {
    final db = await seedFeedback(now: now);
    final p = make(db);
    await p.load();
    expect(p.editing, isFalse);
    expect(p.block, isNull);
    expect(p.rating, 0);
    expect(p.canSubmit, isFalse);
    expect(p.attendedOn, p.event?.startAt);
    p.setRating(4);
    p.toggleTag('Networking');
    p.setReview('Well run');
    expect(p.canSubmit, isTrue);
    expect(await p.submit(), isTrue);
    expect(p.editing, isTrue);
    expect(p.mine?.rating, 4);
    expect(p.event?.counters.ratingCount, 11);
    expect(p.event?.averageRating, closeTo(52 / 11, 0.001));
    expect(p.changed, isFalse);
    expect(p.canSubmit, isFalse);
  });

  test('edit mode is prefilled; Update only after a change', () async {
    final db = await seedFeedback(now: now);
    await db.doc(FirestorePaths.feedback('ai', 'stu')).set({
      'uid': 'stu',
      'name': 'Ahmer Ali',
      'rating': 3,
      'ticketId': 'x',
      'review': 'Okay event',
      'quickTags': ['On Time'],
      'createdAt': now,
    });
    final p = make(db);
    await p.load();
    expect(p.editing, isTrue);
    expect((p.rating, p.review), (3, 'Okay event'));
    expect(p.tags, {'On Time'});
    expect(p.canSubmit, isFalse);
    p.toggleTag('Learning');
    expect(p.canSubmit, isTrue);
    p.toggleTag('Learning');
    expect(p.changed, isFalse);
    p.setReview('  Okay event ');
    expect(p.changed, isFalse);
    p.setRating(5);
    expect(p.canSubmit, isTrue);
    expect(await p.submit(), isTrue);
    expect(p.event?.counters.ratingSum, 50);
    expect(p.event?.counters.ratingCount, 10);
  });

  test('blocks: not attended, closed window', () async {
    final noScan = await seedFeedback(
      now: now,
      seats: const [TicketStatus.active],
    );
    final a = make(noScan);
    await a.load();
    expect(a.block, FeedbackBlock.notAttended);
    a.setRating(5);
    expect(a.canSubmit, isFalse);

    final late = await seedFeedback(now: now, ago: const Duration(days: 3));
    final b = make(late, days: 2);
    await b.load();
    expect(b.block, FeedbackBlock.closed);
    expect(b.windowEnd, b.event?.endAt.add(const Duration(days: 2)));
  });

  test('long review blocks submit', () async {
    final db = await seedFeedback(now: now);
    final p = make(db);
    await p.load();
    p.setRating(2);
    p.setReview('x' * 501);
    expect(p.reviewError, isNotNull);
    expect(p.canSubmit, isFalse);
  });

  test('no Firebase → error state', () async {
    final p = make(null);
    await p.load();
    expect(p.error, isNotNull);
    expect(p.loaded, isTrue);
  });
}

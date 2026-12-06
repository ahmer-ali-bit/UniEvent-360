import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/repositories/approval_repository.dart';
import 'package:unievent_360/features/lifecycle/logic/lifecycle_logic.dart';
import 'package:unievent_360/features/notifications/logic/notification_logic.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/lifecycle_fakes.dart';
import '../helpers/ticket_fakes.dart';
import '../helpers/waitlist_fakes.dart';

void main() {
  Future<Map<String, dynamic>> docOf(
    FakeFirebaseFirestore db,
    String path,
  ) async => (await db.doc(path).get()).data()!;

  group('requests', () {
    test('postpone writes only pendingChange and tells the approver', () async {
      final db = await seedLifecycle();
      final repo = lifecycleRepo(db);
      final saved = await repo.requestPostpone(
        actor: approvalOrganizer,
        event: lifeEvent(),
        start: nov(7, 15),
        end: nov(7, 18),
        venueId: 'v5',
        venueName: 'Lecture Hall',
        reason: '  Heavy rain is expected  ',
      );
      expect(saved.status, EventStatus.approved);
      expect(saved.pendingChange?.type, PendingChangeType.postpone);
      expect(saved.pendingChange?.reason, 'Heavy rain is expected');
      final e = await docOf(db, FirestorePaths.event('ai'));
      final c = e['pendingChange'] as Map<String, dynamic>;
      expect(c['newVenueName'], 'Lecture Hall');
      expect(c['newVenueId'], 'v5');
      expect(
        (c['newStartAt'] as Timestamp).toDate().isAtSameMomentAs(nov(7, 15)),
        isTrue,
      );
      expect(e['status'], 'approved');
      expect(
        (e['startAt'] as Timestamp).toDate().isAtSameMomentAs(nov(5, 15)),
        isTrue,
      );
      expect(repo.revision.value, 1);
      final n = await noticesOf(db, 'ad', NotificationTypes.changeRequested);
      expect(n, hasLength(1));
      expect(n.single['data'], containsPair('eventId', 'ai'));
    });

    test(
      'bad reason, past slot, not owner and a second request fail',
      () async {
        final db = await seedLifecycle();
        final repo = lifecycleRepo(db);
        Future<EventModel> ask({
          String reason = 'Heavy rain is expected',
          DateTime? start,
          EventModel? event,
        }) => repo.requestPostpone(
          actor: approvalOrganizer,
          event: event ?? lifeEvent(),
          start: start ?? nov(7, 15),
          end: nov(7, 18),
          venueId: 'v1',
          venueName: 'Main Auditorium',
          reason: reason,
        );
        await expectLater(ask(reason: 'rain'), throwsA(isA<AppException>()));
        await expectLater(ask(start: nov(2, 15)), throwsA(isA<AppException>()));
        await expectLater(
          repo.requestCancel(
            actor: approvalAdmin,
            event: lifeEvent(),
            reason: 'Venue Issue',
          ),
          throwsA(isA<AppException>()),
        );
        await ask();
        await expectLater(ask(), throwsA(isA<AppException>()));
      },
    );

    test('cancel: Other needs notes; no approver → Super Admins', () async {
      final db = await seedLifecycle(
        event: lifeEvent().copyWith(approverId: ''),
      );
      final repo = lifecycleRepo(db);
      final e = lifeEvent().copyWith(approverId: '');
      await expectLater(
        repo.requestCancel(
          actor: approvalOrganizer,
          event: e,
          reason: LifecycleLogic.otherReason,
          notes: 'short',
        ),
        throwsA(isA<AppException>()),
      );
      final saved = await repo.requestCancel(
        actor: approvalOrganizer,
        event: e,
        reason: LifecycleLogic.otherReason,
        notes: 'The department changed the plan',
      );
      expect(saved.pendingChange?.type, PendingChangeType.cancel);
      expect(saved.pendingChange?.notes, 'The department changed the plan');
      expect(
        await noticesOf(db, 'sa', NotificationTypes.changeRequested),
        hasLength(1),
      );
      expect(
        await noticesOf(db, 'ad', NotificationTypes.changeRequested),
        isEmpty,
      );
    });
  });

  test('impact counts paid bookings, money and verifying payments', () async {
    final db = await seedLifecycle(verifying: true);
    final i = await lifecycleRepo(db).impact(lifeEvent());
    expect((i.bookings, i.amount, i.pending), (1, 1000, 1));
  });

  test('notifyPostponed tells every holder the new date', () async {
    final db = await seedLifecycle(verifying: true);
    final moved = EventModel.fromMap({
      ...lifeEvent().toMap(),
      'status': 'postponed',
      'startAt': nov(7, 15),
      'endAt': nov(7, 18),
    }, 'ai');
    await lifecycleRepo(db).notifyPostponed(moved, approvalAdmin, 48);
    for (final uid in ['stu', 'stu2']) {
      final n = await noticesOf(db, uid, NotificationTypes.eventPostponed);
      expect(n, hasLength(1));
      expect(
        (n.single['data'] as Map)['startAt'],
        nov(7, 15).millisecondsSinceEpoch,
      );
    }
  });

  test('approved postpone opens the refund window and notifies', () async {
    final change = PendingChange(
      type: PendingChangeType.postpone,
      reason: 'Heavy rain is expected',
      newStartAt: nov(7, 15),
      newEndAt: nov(7, 18),
      newVenueId: 'v1',
      newVenueName: 'Main Auditorium',
      requestedAt: discoNow,
      requestedBy: 'org',
    );
    final e = lifeEvent(change: change);
    final db = await seedLifecycle(event: e);
    final repo = ApprovalRepository(
      firestore: db,
      lifecycle: lifecycleRepo(db),
    );
    final saved = await repo.approvePostpone(
      actor: approvalAdmin,
      event: e,
      now: discoNow,
    );
    expect(saved.status, EventStatus.postponed);
    final doc = await docOf(db, FirestorePaths.event('ai'));
    expect(
      (doc['refundOptOutUntil'] as Timestamp).toDate().isAtSameMomentAs(
        discoNow.add(const Duration(hours: 48)),
      ),
      isTrue,
    );
    expect(
      await noticesOf(db, 'stu', NotificationTypes.eventPostponed),
      hasLength(1),
    );
  });

  group('refundAll', () {
    test(
      'refunds, rejects verifying payments and closes the waitlist',
      () async {
        final db = await seedLifecycle(
          event: lifeEvent(status: EventStatus.cancelled),
          verifying: true,
        );
        await seedEntry(db, waitEntry(uid: 'w1'));
        await seedEntry(
          db,
          waitEntry(uid: 'w2', offerLeft: const Duration(minutes: 5)),
        );
        final repo = lifecycleRepo(db);
        final steps = <RefundRun>[];
        final run = await repo.refundAll(
          staff: approvalAdmin,
          event: lifeEvent(status: EventStatus.cancelled),
          onProgress: steps.add,
        );
        expect((run.total, run.done, run.failed), (2, 2, 0));
        expect(steps.first.handled, 0);
        expect(steps.last.handled, 2);

        final b = await docOf(db, FirestorePaths.booking('ai_stu'));
        expect(b['status'], 'refunded');
        expect((b['refund'] as Map)['amount'], 1000);
        expect((b['refund'] as Map)['reason'], LifecycleLogic.refundReason);
        expect(
          (await docOf(db, FirestorePaths.booking('ai_stu2')))['status'],
          'rejected',
        );
        final t = walletBooking();
        expect(
          (await docOf(
            db,
            FirestorePaths.ticket(ticketOf(t, 1).ticketId),
          ))['status'],
          'refunded',
        );
        expect(
          (await docOf(
            db,
            FirestorePaths.inventoryTier('ai', 'general'),
          ))['sold'],
          0,
        );
        for (final uid in ['w1', 'w2']) {
          expect(
            (await docOf(
              db,
              FirestorePaths.waitlistEntry('ai', uid),
            ))['status'],
            'expired',
          );
          expect(
            await noticesOf(db, uid, NotificationTypes.waitlistClosed),
            hasLength(1),
          );
        }
        expect(
          await noticesOf(db, 'stu', NotificationTypes.eventCancelled),
          hasLength(1),
        );
        expect(
          await repo.openCount(lifeEvent(status: EventStatus.cancelled)),
          0,
        );

        final again = await repo.refundAll(
          staff: approvalAdmin,
          event: lifeEvent(status: EventStatus.cancelled),
        );
        expect((again.total, again.done), (0, 0));
      },
    );

    test('only cancelled events are refunded', () async {
      final db = await seedLifecycle();
      await expectLater(
        lifecycleRepo(db).refundAll(staff: approvalAdmin, event: lifeEvent()),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('complete', () {
    test('not before the end', () async {
      final db = await seedLifecycle();
      await expectLater(
        lifecycleRepo(
          db,
        ).complete(actor: approvalOrganizer, event: lifeEvent()),
        throwsA(isA<AppException>()),
      );
    });

    test('after the end: status, history, audit, thanks, waitlist', () async {
      final db = await seedWalletWithUsed();
      await seedEntry(db, waitEntry(uid: 'w1'));
      final repo = lifecycleRepo(db, now: nov(5, 19));
      final saved = await repo.complete(
        actor: approvalOrganizer,
        event: lifeEvent(),
      );
      expect(saved.status, EventStatus.completed);
      expect(saved.statusHistory.last.status, EventStatus.completed);
      final e = await docOf(db, FirestorePaths.event('ai'));
      expect(e['status'], 'completed');
      expect(e['completedAt'], isNotNull);
      final logs = await db.collection(FirestorePaths.auditLogs).get();
      expect(
        logs.docs.map((d) => d['action']),
        contains(AuditAction.eventCompleted.value),
      );
      final done = await noticesOf(db, 'stu', NotificationTypes.eventCompleted);
      expect(done, hasLength(1));
      expect(done.single['title'], 'Rate this Event');
      expect(done.single['route'], RouteNames.feedback('ai'));
      expect(
        (await docOf(db, FirestorePaths.waitlistEntry('ai', 'w1')))['status'],
        'expired',
      );
      expect(
        await noticesOf(db, 'w1', NotificationTypes.waitlistClosed),
        isEmpty,
      );
      expect(repo.revision.value, 1);
    });

    test('autoComplete only events ended 6 h+ ago', () async {
      final db = await seedLifecycle();
      expect(
        await lifecycleRepo(
          db,
          now: nov(5, 20),
        ).autoComplete(approvalOrganizer),
        0,
      );
      final repo = lifecycleRepo(db, now: nov(6, 1));
      expect(await repo.autoComplete(approvalOrganizer), 1);
      final e = await docOf(db, FirestorePaths.event('ai'));
      expect(e['status'], 'completed');
      expect(
        ((e['statusHistory'] as List).last as Map)['note'],
        contains('automatically'),
      );
      expect(repo.revision.value, 1);
    });
  });
}

/// [seedLifecycle] where the first ticket was scanned at the gate.
Future<FakeFirebaseFirestore> seedWalletWithUsed() async {
  final db = await seedLifecycle();
  final t = ticketOf(walletBooking(), 1);
  await db.doc(FirestorePaths.ticket(t.ticketId)).update({'status': 'used'});
  return db;
}

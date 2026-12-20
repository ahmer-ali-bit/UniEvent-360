import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/admin_user_repository.dart';
import 'package:unievent_360/data/repositories/approval_repository.dart';
import 'package:unievent_360/data/repositories/stats_repository.dart';
import 'package:unievent_360/features/approvals/logic/approval_logic.dart';
import 'package:unievent_360/providers/admin_dashboard_provider.dart';
import 'package:unievent_360/providers/approval_queue_provider.dart';
import 'package:unievent_360/providers/event_review_provider.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/event_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  late FakeFirebaseFirestore db;
  late ApprovalRepository repo;
  late FakeAuth auth;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = ApprovalRepository(firestore: db);
    auth = FakeAuth()..signIn(approvalAdmin);
    await seedApprovalWorld(db);
    await seedEvents(db, [
      pendingEvent('old', submitted: DateTime.utc(2026, 10, 18)),
      pendingEvent(
        'new',
        title: 'Robotics Expo',
        venueId: '',
        submitted: DateTime.utc(2026, 10, 22),
      ).copyWith(venueName: 'Lal Sohanra Park', venueLat: 29.4, venueLng: 71.8),
      changeEvent('c1', PendingChangeType.cancel),
    ]);
  });

  /// Lets listener-started loads finish.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  group('ApprovalQueueProvider', () {
    ApprovalQueueProvider make() => ApprovalQueueProvider(
      repository: repo,
      auth: auth,
      clock: () => eventNow,
    );

    test('loads counts + oldest submissions, switches tabs', () async {
      final q = make();
      await q.load();
      expect(q.pending, 2);
      expect(q.changes, 1);
      expect(q.events.map((e) => e.id), ['old', 'new']);

      await q.setTab(ApprovalTab.reapproval);
      expect(q.events.single.id, 'c1');

      await repo.approve(
        actor: approvalAdmin,
        event: pendingEvent('old'),
        now: eventNow,
      );
      await settle();
      await q.setTab(ApprovalTab.history);
      expect(q.history.single.action, AuditAction.eventApproved);
      expect(q.pending, 1, reason: 'reloaded after the decision');
      q.dispose();
    });

    test('admin sees only its organizers; Super Admin mine ↔ all', () async {
      await seedEvents(db, [
        pendingEvent('legacy').copyWith(approverId: ''),
        pendingEvent('other').copyWith(approverId: 'ad2'),
      ]);
      final q = make();
      await q.load();
      expect(q.events.map((e) => e.id), ['old', 'new']);
      expect(
        q.scopeTitle,
        'Department admin · Department of '
        'Information Technology',
      );
      expect(q.needsScope, isFalse);

      auth.signIn(approvalSuper);
      await q.load();
      expect(q.isSuper, isTrue);
      expect(q.events, isEmpty, reason: 'no own organizers yet');
      await q.setShowAll(true);
      expect(q.showAll, isTrue);
      expect(q.pending, 4);
      q.dispose();
    });

    test('admin without scope is told so', () async {
      auth.signIn(withScope(testUser('ad3', UserRole.admin)));
      final q = make();
      expect(q.needsScope, isTrue);
      q.dispose();
    });

    test('preview account → nothing is read', () async {
      auth.signIn(testUser('demo-admin', UserRole.admin));
      final q = make();
      await q.load();
      expect(q.isAvailable, isFalse);
      expect(q.loaded, isFalse);
      q.dispose();
    });
  });

  group('EventReviewProvider', () {
    EventReviewProvider make(String id, {DateTime? now}) => EventReviewProvider(
      repository: repo,
      auth: auth,
      eventId: id,
      clock: () => now ?? eventNow,
    );

    test('opens with queue position and checks', () async {
      final r = make('old');
      await r.load();
      await settle();
      expect(r.mode, ReviewMode.submission);
      expect(ApprovalLogic.position(r.index, r.total), '1 of 2');
      expect(r.hasNext, isTrue);
      expect(r.checks, isNotEmpty);
      expect(r.canApprove, isTrue);
      r.next();
      expect(r.event?.id, 'new');
      r.dispose();
    });

    test('approve → next one, reject last → all caught up', () async {
      final r = make('old');
      await r.load();
      await settle();
      await r.approve();
      await settle();
      expect(r.event?.id, 'new');
      expect(r.total, 1);
      await r.reject('Venue is too far from campus', null);
      expect(r.done, isTrue);
      final stored = await db.doc(FirestorePaths.event('new')).get();
      expect(stored.data()!['status'], 'rejected');
      r.dispose();
    });

    test('decided by another admin → error + read-only', () async {
      final r = make('old');
      await r.load();
      await settle();
      await db.doc(FirestorePaths.event('old')).update({'status': 'approved'});
      await expectLater(r.approve(), throwsA(isA<AppException>()));
      expect(r.mode, ReviewMode.readOnly);
      expect(r.total, 1);
      expect(r.busy, isFalse);
      r.dispose();
    });

    test('passed start cannot be approved', () async {
      final r = make('old', now: nov5(11));
      await r.load();
      await settle();
      expect(r.canApprove, isFalse);
      r.dispose();
    });

    test('change request: approve cancellation', () async {
      final r = make('c1');
      await r.load();
      expect(r.mode, ReviewMode.change);
      await r.approveChange();
      expect(r.event?.status, EventStatus.cancelled);
      expect(r.mode, ReviewMode.readOnly);
      r.dispose();
    });

    test(
      'another admin\'s event → read-only for me, open for Super Admin',
      () async {
        await seedEvents(db, [pendingEvent('x').copyWith(approverId: 'ad2')]);
        final r = make('x');
        await r.load();
        await settle();
        expect(r.mode, ReviewMode.otherAdmin);
        expect(r.canApprove, isFalse);
        expect(r.total, 2, reason: 'my queue only');
        r.dispose();

        auth.signIn(approvalSuper);
        final s = make('x');
        await s.load();
        await settle();
        expect(s.mode, ReviewMode.submission);
        expect(s.total, 3);
        s.dispose();
      },
    );

    test('unknown id → not found', () async {
      final r = make('nope');
      await r.load();
      expect(r.event, isNull);
      expect(r.error?.message, contains('not found'));
      r.dispose();
    });
  });

  group('AdminDashboardProvider', () {
    test('loads KPIs, activity and live events', () async {
      await seedEvents(db, [
        testEvent(
          'live',
          status: EventStatus.approved,
          start: DateTime.now().subtract(const Duration(hours: 1)),
          end: DateTime.now().add(const Duration(hours: 2)),
        ).copyWith(approverId: 'ad'),
        testEvent('elsewhere', status: EventStatus.approved),
      ]);
      await db.doc(FirestorePaths.event('live')).update({'organizerId': 'org'});
      final d = AdminDashboardProvider(
        auth: auth,
        approvals: repo,
        stats: StatsRepository(firestore: db),
        users: AdminUserRepository(
          firestore: db,
          accounts: FakeStaffAccounts(),
        ),
      );
      await d.load();
      expect(d.loaded, isTrue);
      expect(d.scope?.code, 'IT');
      expect(d.totalUsers, 3);
      expect(d.pending, 2);
      expect(d.activeEvents, 2, reason: 'live + c1, not elsewhere');
      expect(d.revenue, 0);
      expect(d.live.single.event.id, 'live');

      await repo.approve(
        actor: approvalAdmin,
        event: pendingEvent('old'),
        now: eventNow,
      );
      await settle();
      expect(d.pending, 1);
      expect(d.recent.single.action, AuditAction.eventApproved);
      d.dispose();
    });

    test('preview mode reads nothing', () async {
      final d = AdminDashboardProvider(
        auth: auth,
        approvals: repo,
        stats: StatsRepository(firestore: db),
        users: null,
      );
      await d.load();
      expect(d.isAvailable, isFalse);
      expect(d.loaded, isFalse);
      d.dispose();
    });
  });
}

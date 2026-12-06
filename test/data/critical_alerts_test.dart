import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/data/repositories/booking_repository.dart';
import 'package:unievent_360/data/repositories/lifecycle_repository.dart';
import 'package:unievent_360/features/lifecycle/logic/lifecycle_logic.dart';
import 'package:unievent_360/features/notifications/logic/notification_logic.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/lifecycle_fakes.dart';

/// M32 — "Critical alerts to Super Admins".
void main() {
  Future<void> alerts(FakeFirebaseFirestore db, bool on) => db
      .doc(FirestorePaths.settingsApp)
      .set(AppSettings(criticalAlerts: on).toMap());

  Future<void> cancel(FakeFirebaseFirestore db) =>
      lifecycleRepo(db).requestCancel(
        actor: approvalOrganizer,
        event: lifeEvent(),
        reason: LifecycleLogic.otherReason,
        notes: 'The department changed the plan',
      );

  Future<int> requests(FakeFirebaseFirestore db, String uid) async =>
      (await noticesOf(db, uid, NotificationTypes.changeRequested)).length;

  test('on: a cancellation request also reaches the Super Admin', () async {
    final db = await seedLifecycle();
    await alerts(db, true);
    await cancel(db);
    expect(await requests(db, 'ad'), 1);
    expect(await requests(db, 'sa'), 1);
  });

  test('off: only the approver', () async {
    final db = await seedLifecycle();
    await alerts(db, false);
    await cancel(db);
    expect(await requests(db, 'ad'), 1);
    expect(await requests(db, 'sa'), 0);
  });

  test('a postpone request never alerts the Super Admin', () async {
    final db = await seedLifecycle();
    await alerts(db, true);
    await lifecycleRepo(db).requestPostpone(
      actor: approvalOrganizer,
      event: lifeEvent(),
      start: nov(7, 15),
      end: nov(7, 18),
      venueId: 'v5',
      venueName: 'Lecture Hall',
      reason: 'Heavy rain is expected',
    );
    expect(await requests(db, 'sa'), 0);
  });

  group('failed refunds', () {
    Future<FakeFirebaseFirestore> cancelled(bool on) async {
      final db = await seedLifecycle(
        event: lifeEvent(status: EventStatus.cancelled),
        verifying: true,
      );
      await alerts(db, on);
      return db;
    }

    /// The verifying payment cannot be rejected → 1 refund fails.
    Future<RefundRun> run(FakeFirebaseFirestore db) =>
        LifecycleRepository(
          firestore: db,
          bookings: _FailingReject(db),
          clock: () => discoNow,
        ).refundAll(
          staff: approvalAdmin,
          event: lifeEvent(status: EventStatus.cancelled),
        );

    test('on: every Super Admin is told', () async {
      final db = await cancelled(true);
      final r = await run(db);
      expect((r.done, r.failed), (1, 1));
      final n = await noticesOf(db, 'sa', NotificationTypes.refundsFailed);
      expect(n, hasLength(1));
      expect(n.single['route'], RouteNames.adminReview('ai'));
      expect(n.single['category'], 'system');
      expect(n.single['body'], contains('1 of 2 refunds'));
    });

    test('off: nobody is told', () async {
      final db = await cancelled(false);
      expect((await run(db)).failed, 1);
      expect(
        await noticesOf(db, 'sa', NotificationTypes.refundsFailed),
        isEmpty,
      );
    });
  });
}

class _FailingReject extends BookingRepository {
  _FailingReject(FakeFirebaseFirestore db) : super(firestore: db);

  @override
  Future<void> reject(
    String bookingId, {
    required String verifierId,
    required String reason,
  }) async => throw AppException.network();
}

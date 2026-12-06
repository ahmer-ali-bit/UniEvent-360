import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/router/route_names.dart';
import 'package:unievent_360/features/notifications/logic/notification_logic.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/lifecycle_fakes.dart';
import '../helpers/ticket_fakes.dart';

/// M14 — completing an event tells each attendee "Certificate Ready".
void main() {
  test('one notice per attendee, linked to their first used ticket', () async {
    final db = await seedLifecycle();
    for (final seat in [2, 1]) {
      final t = ticketOf(walletBooking(), seat);
      await db.doc(FirestorePaths.ticket(t.ticketId)).update({
        'status': 'used',
      });
    }
    await lifecycleRepo(
      db,
      now: nov(5, 19),
    ).complete(actor: approvalOrganizer, event: lifeEvent());
    final n = await noticesOf(db, 'stu', NotificationTypes.certificateReady);
    expect(n, hasLength(1));
    expect(n.single['title'], 'Certificate Ready');
    expect(
      n.single['route'],
      RouteNames.certificate(ticketOf(walletBooking(), 1).ticketId),
    );
    expect(n.single['body'], contains(lifeEvent().title));
  });

  test('nobody scanned → no certificate notices', () async {
    final db = await seedLifecycle();
    await lifecycleRepo(
      db,
      now: nov(5, 19),
    ).complete(actor: approvalOrganizer, event: lifeEvent());
    final n = await db
        .collection(FirestorePaths.notifications)
        .where('type', isEqualTo: NotificationTypes.certificateReady)
        .get();
    expect(n.docs, isEmpty);
  });
}

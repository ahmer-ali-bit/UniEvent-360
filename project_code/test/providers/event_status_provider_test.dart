import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/widgets/app_toast.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/features/events/logic/approval_tracking_logic.dart';
import 'package:unievent_360/features/events/logic/event_form_logic.dart';
import 'package:unievent_360/providers/event_status_provider.dart';
import 'package:unievent_360/providers/organizer_dashboard_provider.dart';

import '../helpers/event_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final org = testUser('org', UserRole.organizer);
  late FakeFirebaseFirestore db;
  late EventRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = EventRepository(firestore: db);
    await seedEvents(db, [
      testEvent('pen', status: EventStatus.pending),
      testEvent('other', organizerId: 'org2', status: EventStatus.pending),
    ]);
  });

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 20));

  EventStatusProvider make(String id) {
    final p = EventStatusProvider(
      repository: repo,
      auth: FakeAuth()..signIn(org),
      eventId: id,
      clock: () => eventNow,
    )..start();
    addTearDown(p.dispose);
    return p;
  }

  group('EventStatusProvider', () {
    test('streams the event; a decision bumps changes + toast', () async {
      final p = make('pen');
      expect(p.loaded, isFalse);
      await idle();
      expect(p.loaded, isTrue);
      expect(p.kind, TrackKind.pending);
      expect(p.changes, 0);

      await db.doc(FirestorePaths.event('pen')).update({
        'status': 'rejected',
        'rejectionReason': 'Venue too small',
      });
      await idle();
      expect(p.kind, TrackKind.rejected);
      expect(p.event?.rejectionReason, 'Venue too small');
      expect(p.changes, 1);
      expect(p.change?.$2, ToastType.error);

      // A field the organizer does not care about → no toast.
      await db.doc(FirestorePaths.event('pen')).update({'title': 'New name'});
      await idle();
      expect(p.changes, 1);
    });

    test('initial copy shows at once; first snapshot never toasts', () async {
      final p = EventStatusProvider(
        repository: repo,
        auth: FakeAuth()..signIn(org),
        eventId: 'pen',
        initial: testEvent('pen', status: EventStatus.draft),
        clock: () => eventNow,
      )..start();
      addTearDown(p.dispose);
      expect(p.loaded, isTrue);
      expect(p.kind, TrackKind.draft);
      await idle();
      expect(p.kind, TrackKind.pending);
      expect(p.changes, 0);
    });

    test("someone else's event or a deleted one → missing", () async {
      final other = make('other');
      final gone = make('nope');
      await idle();
      expect(other.missing, isTrue);
      expect(other.event, isNull);
      expect(gone.missing, isTrue);

      final p = make('pen');
      await idle();
      await db.doc(FirestorePaths.event('pen')).delete();
      await idle();
      expect(p.missing, isTrue);
      expect(p.kind, isNull);
    });
  });

  test('dashboard tab badges', () async {
    await seedEvents(db, [
      testEvent('live', status: EventStatus.approved),
      testEvent('post', status: EventStatus.postponed),
      testEvent('rej', status: EventStatus.rejected),
      testEvent(
        'old',
        status: EventStatus.approved,
        start: DateTime.utc(2026, 10, 1),
        end: DateTime.utc(2026, 10, 1, 3),
      ),
    ]);
    final p = OrganizerDashboardProvider(
      auth: FakeAuth()..signIn(org),
      repository: repo,
      clock: () => eventNow,
    );
    addTearDown(p.dispose);
    expect(p.countFor(OrganizerTab.active), isNull);
    await p.load();
    expect(p.countFor(OrganizerTab.active), 1);
    expect(p.countFor(OrganizerTab.pending), 1);
    expect(p.countFor(OrganizerTab.rejected), 1);
    expect(p.countFor(OrganizerTab.postponed), 1);
    expect(p.countFor(OrganizerTab.completed), 1);
  });
}

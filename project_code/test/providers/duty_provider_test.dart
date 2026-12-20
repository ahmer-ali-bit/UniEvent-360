import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/volunteer_models.dart';
import 'package:unievent_360/data/repositories/duty_repository.dart';
import 'package:unievent_360/data/repositories/volunteer_repository.dart';
import 'package:unievent_360/data/services/location_service.dart';
import 'package:unievent_360/features/duty/logic/duty_logic.dart';
import 'package:unievent_360/providers/duty_provider.dart';

import '../helpers/duty_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/scan_fakes.dart';
import '../helpers/volunteer_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  final now = DateTime.now();

  DutyProvider make({
    LocationService location = const FakeLocation(),
    bool repos = true,
  }) {
    final p = DutyProvider(
      auth: FakeAuth()..signIn(volunteer),
      volunteers: repos
          ? VolunteerRepository(firestore: db, clock: () => now)
          : null,
      duty: repos ? DutyRepository(firestore: db, clock: () => now) : null,
      location: location,
      clock: () => now,
    );
    addTearDown(p.dispose);
    return p;
  }

  Future<bool> never(DutyFix _) async => fail('no dialog expected');

  test('loads duties (active → upcoming → completed) + summary', () async {
    db = await seedDuty(now);
    final p = make();
    await p.start();
    expect((p.loading, p.error, p.isAvailable), (false, null, true));
    expect(p.assignments.map((a) => a.eventId), ['ev', 'up', 'old']);
    expect(p.assignments.map(p.phase), [
      DutyPhase.active,
      DutyPhase.upcoming,
      DutyPhase.completed,
    ]);
    expect(p.open, isNull);
    expect(p.next?.eventId, 'ev');
    expect(p.canCheckIn(p.assignments[0]).$1, isTrue);
    expect(p.canCheckIn(p.assignments[1]).$1, isFalse);
    expect(p.scansToday, 2);
    expect(p.minutesToday, 0);
    expect(p.canExpand, isFalse);
  });

  test('check in at the venue → verified, no dialog', () async {
    db = await seedDuty(now);
    final p = make();
    await p.start();
    final log = await p.checkIn(p.assignments[0], confirmAway: never);
    expect(log?.locationVerified, isTrue);
    expect(p.open?.id, log?.id);
    expect(p.openAssignment?.eventId, 'ev');
    expect(p.busy, isFalse);
    expect(
      () => p.checkIn(p.assignments[0], confirmAway: never),
      throwsA(isA<AppException>()),
    );
  });

  test(
    'far away → dialog: cancel keeps off duty, confirm = unverified',
    () async {
      db = await seedDuty(now);
      final p = make(location: const FakeLocation(at: (29.3898, 71.7647)));
      await p.start();
      DutyFix? asked;
      final none = await p.checkIn(
        p.assignments[0],
        confirmAway: (f) async {
          asked = f;
          return false;
        },
      );
      expect(none, isNull);
      expect(asked?.meters, inInclusiveRange(1150, 1250));
      expect(p.open, isNull);
      final log = await p.checkIn(
        p.assignments[0],
        confirmAway: (_) async => true,
      );
      expect(log?.locationVerified, isFalse);
      expect(log?.distanceMeters, inInclusiveRange(1150, 1250));
    },
  );

  test('no GPS → dialog with the reason, check-in without distance', () async {
    db = await seedDuty(now);
    final p = make(
      location: const FakeLocation(error: AppException('location-denied', 'x')),
    );
    await p.start();
    String? reason;
    final log = await p.checkIn(
      p.assignments[0],
      confirmAway: (f) async {
        reason = f.problem;
        return true;
      },
    );
    expect(reason, 'Location permission was not given.');
    expect(log?.distanceMeters, isNull);
    expect(log?.locationVerified, isFalse);
  });

  test('check out closes the open log', () async {
    db = await seedDuty(now, open: true);
    final p = make();
    await p.start();
    final open = p.open;
    expect(open?.id, 'd1');
    expect(p.minutesToday, greaterThanOrEqualTo(40));
    expect(p.canCheckIn(p.assignments[0]).$2, 'You are already checked in.');
    final done = await p.checkOut(open!);
    expect(done.durationMinutes, 40);
    expect(p.open, isNull);
    expect(p.canCheckIn(p.assignments[0]).$1, isTrue);
  });

  test('start auto-closes a forgotten log of an ended event', () async {
    db = await seedDuty(now);
    await db
        .collection(FirestorePaths.dutyLogs)
        .doc('x')
        .set(
          DutyLog(
            id: 'x',
            volunteerId: 'vol',
            eventId: 'old',
            organizerId: 'org',
            gate: 'Gate 1',
            checkInAt: now.subtract(const Duration(days: 2, hours: 2)),
          ).toMap(),
        );
    await db.doc('${FirestorePaths.volunteerAssignments}/old_vol').update({
      'openLogId': 'x',
    });
    final p = make();
    await p.start();
    expect(p.open, isNull);
    expect(p.logs.single.autoClosed, isTrue);
    expect(p.logs.single.durationMinutes, 120);
  });

  test('View All after 4 duties; unavailable without repositories', () async {
    db = await seedDuty(now);
    for (final id in ['e4', 'e5']) {
      final e = teamEvent(
        id: id,
        start: now.add(const Duration(days: 3)),
        end: now.add(const Duration(days: 3, hours: 2)),
      );
      final a = dutyOf(e);
      await db
          .doc('${FirestorePaths.volunteerAssignments}/${a.id}')
          .set(a.toMap());
    }
    final p = make();
    await p.start();
    expect((p.canExpand, p.visible.length), (true, 4));
    p.toggleExpanded();
    expect((p.expanded, p.visible.length), (true, 5));
    final off = make(repos: false);
    await off.start();
    expect((off.isAvailable, off.loading), (false, false));
  });
}

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/volunteer_models.dart';
import 'package:unievent_360/data/repositories/duty_repository.dart';
import 'package:unievent_360/features/duty/logic/duty_logic.dart';

import '../helpers/duty_fakes.dart';
import '../helpers/volunteer_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late DutyRepository repo;
  final now = DateTime.now();

  Future<void> seed({bool open = false}) async {
    db = await seedDuty(now, open: open);
    repo = DutyRepository(firestore: db, clock: () => now);
  }

  Future<VolunteerAssignment> duty(String eventId) async {
    final s = await db
        .doc('${FirestorePaths.volunteerAssignments}/${eventId}_vol')
        .get();
    return VolunteerAssignment.fromMap(s.data() ?? const {}, s.id);
  }

  Future<DutyLog> log(String id) async {
    final s = await db.collection(FirestorePaths.dutyLogs).doc(id).get();
    return DutyLog.fromMap(s.data() ?? const {}, s.id);
  }

  test('check in → open log + assignment locked', () async {
    await seed();
    final a = await duty('ev');
    final l = await repo.checkIn(
      a,
      const DutyFix(lat: 29.3791, lng: 71.7648, meters: 15),
    );
    expect(l.isOnDuty, isTrue);
    expect(l.gate, 'Gate 1');
    expect(l.locationVerified, isTrue);
    expect(l.distanceMeters, 15);
    expect(l.autoClosed, isFalse);
    expect((await duty('ev')).openLogId, l.id);
    await expectLater(
      repo.checkIn(a, const DutyFix(meters: 15)),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'You are already checked in.',
        ),
      ),
    );
  });

  test('check in: window closed / event not live → error', () async {
    await seed();
    await expectLater(
      repo.checkIn(await duty('up'), const DutyFix()),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          contains('Check-in opens'),
        ),
      ),
    );
    await db.doc(FirestorePaths.event('ev')).update({'status': 'cancelled'});
    await expectLater(
      repo.checkIn(await duty('ev'), const DutyFix()),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'This event is cancelled.',
        ),
      ),
    );
  });

  test('check out → duration saved + assignment unlocked', () async {
    await seed(open: true);
    final done = await repo.checkOut(await log('d1'));
    expect(done.durationMinutes, 40);
    final stored = await log('d1');
    expect(stored.isOnDuty, isFalse);
    expect(stored.durationMinutes, 40);
    expect(stored.autoClosed, isFalse);
    expect((await duty('ev')).openLogId, '');
  });

  test('my logs (newest first) + scans today', () async {
    await seed(open: true);
    await db
        .collection(FirestorePaths.dutyLogs)
        .doc('d0')
        .set(
          dutyLog(
            'd0',
            now.subtract(const Duration(days: 2, hours: 3)),
            now.subtract(const Duration(days: 2, hours: 1)),
          ).toMap(),
        );
    final logs = await repo.myLogs('vol');
    expect(logs.map((l) => l.id), ['d1', 'd0']);
    expect(await repo.scansToday('vol'), 2);
  });

  test('auto-close: forgotten log of an ended event only', () async {
    await seed(open: true);
    final end = now.subtract(const Duration(days: 2));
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
            checkInAt: end.subtract(const Duration(hours: 3)),
          ).toMap(),
        );
    await db.doc('${FirestorePaths.volunteerAssignments}/old_vol').update({
      'openLogId': 'x',
    });
    final closed = await repo.autoClose('vol');
    expect(closed.map((l) => l.id), ['x']);
    final x = await log('x');
    expect(x.autoClosed, isTrue);
    expect(x.durationMinutes, 180);
    expect(x.checkOutAt?.isAtSameMomentAs(end), isTrue);
    expect((await duty('old')).openLogId, '');
    expect((await log('d1')).isOnDuty, isTrue);
  });
}

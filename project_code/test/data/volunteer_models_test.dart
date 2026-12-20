import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/data/models/volunteer_models.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/volunteer_fakes.dart';

void main() {
  test('VolunteerAssignment: map round-trip + copyWith', () {
    final a = assignment();
    final back = VolunteerAssignment.fromMap(a.toMap(), a.id);
    expect(back.organizerId, 'org');
    expect(back.gate, 'Gate 1');
    expect(back.eventStartAt.isAtSameMomentAs(a.eventStartAt), isTrue);
    expect(back.copyWith(gate: 'Gate 2', isActive: false).isActive, isFalse);
    expect(a.toCreateMap()['createdAt'], isA<FieldValue>());
    expect(VolunteerAssignment.fromMap(const {}, 'x').gate, 'Gate 1');
  });

  test('VolunteerAssignment: openLogId is read but never written', () {
    final a = VolunteerAssignment.fromMap({
      ...assignment().toMap(),
      'openLogId': 'd1',
    }, 'ev_vol');
    expect(a.openLogId, 'd1');
    expect(a.copyWith(gate: 'Gate 3').openLogId, 'd1');
    expect(a.toMap().containsKey('openLogId'), isFalse);
    expect(assignment().openLogId, '');
  });

  test('DutyLog: open vs closed', () {
    final open = dutyLog('d', nov(5, 10));
    expect(open.isOnDuty, isTrue);
    expect(open.toMap()['checkOutAt'], isNull);
    final closed = DutyLog.fromMap(
      dutyLog('d', nov(5, 10), nov(5, 12)).toMap(),
      'd',
    );
    expect(closed.isOnDuty, isFalse);
    expect(closed.durationMinutes, 120);
    expect(closed.organizerId, 'org');
    expect(closed.autoClosed, isFalse);
    expect(closed.distanceMeters, isNull);
  });

  test('DutyLog: check-in map + close()', () {
    final open = DutyLog.fromMap({
      ...dutyLog('d', nov(5, 10)).toMap(),
      'distanceMeters': 120,
      'locationVerified': true,
    }, 'd');
    expect(open.distanceMeters, 120);
    final m = open.toCreateMap();
    expect(m['checkInAt'], isA<FieldValue>());
    expect(
      (m['checkOutAt'], m['durationMinutes'], m['autoClosed']),
      (null, null, false),
    );
    final auto = open.close(nov(5, 18), auto: true);
    expect(
      (auto.durationMinutes, auto.autoClosed, auto.isOnDuty),
      (480, true, false),
    );
    expect(open.close(nov(5, 9)).durationMinutes, 0);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/volunteer_models.dart';
import 'package:unievent_360/features/volunteers/logic/volunteer_logic.dart';

import '../../helpers/discovery_fakes.dart';
import '../../helpers/volunteer_fakes.dart';

void main() {
  final event = disco('ev', start: nov(5, 10), end: nov(5, 18));

  group('gates', () {
    test('default 1–3, current gates, extra in number order', () {
      expect(VolunteerLogic.gates(const []), ['Gate 1', 'Gate 2', 'Gate 3']);
      expect(VolunteerLogic.gates(const ['Gate 10', 'Gate 2', 'Main']), [
        'Gate 2',
        'Gate 10',
      ]);
      expect(VolunteerLogic.gates(const ['Gate 1', 'Gate 3'], 1), [
        'Gate 1',
        'Gate 3',
        'Gate 4',
      ]);
      expect(VolunteerLogic.gates(const [], 2).last, 'Gate 5');
      expect(
        VolunteerLogic.gates(const [], 99).length,
        VolunteerLogic.maxGates,
      );
    });

    test('merge keeps gates where volunteers still work (#14)', () {
      expect(
        VolunteerLogic.mergeGates(const ['Gate 1', 'Gate 3'], {'Gate 2'}),
        ['Gate 1', 'Gate 2', 'Gate 3'],
      );
      expect(VolunteerLogic.mergeGates(const ['Gate 1'], {'Main'}), ['Gate 1']);
    });

    test('isGate / gateNumber', () {
      expect(VolunteerLogic.isGate('Gate 4'), isTrue);
      expect(VolunteerLogic.isGate('Gate'), isFalse);
      expect(VolunteerLogic.isGate('gate 4'), isFalse);
      expect(VolunteerLogic.gateNumber('Gate 12'), 12);
      expect(VolunteerLogic.gateNumber('Main Gate'), 0);
    });
  });

  test('assignment id', () {
    expect(VolunteerLogic.assignmentId('ev', 'u1'), 'ev_u1');
  });

  group('candidate', () {
    test('student → make, volunteer → assign, team → assigned', () {
      final s = student(uid: 'a');
      expect(
        VolunteerLogic.candidate(s, const {}),
        VolunteerCandidate.makeVolunteer,
      );
      expect(
        VolunteerLogic.candidate(
          s.copyWith(role: UserRole.volunteer),
          const {},
        ),
        VolunteerCandidate.assign,
      );
      expect(
        VolunteerLogic.candidate(s, const {'a'}),
        VolunteerCandidate.assigned,
      );
    });

    test('staff, inactive and non-IUB accounts are refused', () {
      final s = student(uid: 'a');
      for (final u in [
        s.copyWith(role: UserRole.organizer),
        s.copyWith(isActive: false),
        s.copyWith(rollNumber: ''),
      ]) {
        expect(
          VolunteerLogic.candidate(u, const {}),
          VolunteerCandidate.notAllowed,
        );
      }
    });
  });

  group('canManage', () {
    test('approved / postponed before the end', () {
      expect(VolunteerLogic.canManage(event, discoNow).$1, isTrue);
      expect(
        VolunteerLogic.canManage(
          event.copyWith(status: EventStatus.postponed),
          discoNow,
        ).$1,
        isTrue,
      );
    });

    test('ended, cancelled or not approved', () {
      expect(VolunteerLogic.canManage(event, nov(5, 18)).$2, contains('ended'));
      expect(
        VolunteerLogic.canManage(
          event.copyWith(status: EventStatus.cancelled),
          discoNow,
        ).$2,
        contains('cancelled'),
      );
      expect(
        VolunteerLogic.canManage(
          event.copyWith(status: EventStatus.pending),
          discoNow,
        ).$2,
        contains('approved'),
      );
    });
  });

  group('conflict / canRevert', () {
    VolunteerAssignment other(
      String eventId,
      DateTime start,
      DateTime end, {
      bool active = true,
    }) => assignment(
      eventId: eventId,
      start: start,
      end: end,
    ).copyWith(isActive: active);

    test('overlapping live duty elsewhere is a conflict', () {
      final clash = other('x', nov(5, 16), nov(5, 20));
      expect(VolunteerLogic.conflict([clash], event, discoNow), clash);
    });

    test('touching, ended, inactive or same event are fine', () {
      expect(
        VolunteerLogic.conflict(
          [
            other('a', nov(5, 18), nov(5, 20)),
            other('b', nov(5, 9), nov(5, 13), active: false),
            other('ev', nov(5, 10), nov(5, 18)),
            other('c', nov(2, 9), nov(2, 13)),
          ],
          event,
          discoNow,
        ),
        isNull,
      );
    });

    test('revert only without other live duties', () {
      final mine = other('ev', nov(5, 10), nov(5, 18));
      expect(VolunteerLogic.canRevert([mine], 'ev', discoNow), isTrue);
      expect(
        VolunteerLogic.canRevert(
          [mine, other('c', nov(2, 9), nov(2, 13))],
          'ev',
          discoNow,
        ),
        isTrue,
      );
      expect(
        VolunteerLogic.canRevert(
          [mine, other('d', nov(9, 9), nov(9, 13))],
          'ev',
          discoNow,
        ),
        isFalse,
      );
    });
  });

  test('visible: filter by name / roll / gate, A→Z', () {
    final list = [
      assignment(uid: 'b', name: 'Zainab Fatima', gate: 'Gate 1'),
      assignment(uid: 'a', name: 'ayesha Khan', gate: 'Gate 3'),
      assignment(uid: 'c', name: 'Bilal Ahmed', roll: 'S23BCSF1M01001'),
    ];
    expect(VolunteerLogic.visible(list, '').map((a) => a.volunteerName), [
      'ayesha Khan',
      'Bilal Ahmed',
      'Zainab Fatima',
    ]);
    expect(VolunteerLogic.visible(list, 'zain').single.volunteerId, 'b');
    expect(VolunteerLogic.visible(list, 'bcsf').single.volunteerId, 'c');
    expect(VolunteerLogic.visible(list, 'gate 3').single.volunteerId, 'a');
  });

  group('duty time', () {
    final now = nov(5, 17);
    final logs = [
      dutyLog('1', nov(5, 10), nov(5, 12)),
      dutyLog('2', nov(5, 14)),
      dutyLog('3', nov(4, 22), nov(4, 23)),
    ];

    test('minutes today count the open session until now', () {
      expect(VolunteerLogic.minutesToday(logs, now), 120 + 180);
    });

    test('a session from yesterday counts from midnight', () {
      expect(
        VolunteerLogic.minutesToday([dutyLog('x', nov(4, 23), nov(5, 1))], now),
        60,
      );
    });

    test('open log, session length and labels', () {
      expect(VolunteerLogic.openLog(logs)?.id, '2');
      expect(VolunteerLogic.sessionMinutes(logs[0], now), 120);
      expect(VolunteerLogic.sessionMinutes(logs[1], now), 180);
      expect(VolunteerLogic.hoursLabel(270), '4h 30m');
      expect(VolunteerLogic.hoursLabel(45), '45m');
      expect(VolunteerLogic.hoursLabel(-5), '0m');
      expect(VolunteerLogic.clock(154), '02:34');
    });
  });

  group('hourly', () {
    test('event hours of today + scans grouped per PKT hour', () {
      final b = VolunteerLogic.hourly(
        [nov(5, 10), nov(5, 10), nov(5, 13), nov(4, 13)],
        event,
        nov(5, 15),
      );
      expect(b.first.hour, 10);
      expect(b.last.hour, 17);
      expect(b.first.count, 2);
      expect(b.firstWhere((x) => x.hour == 13).count, 1);
      expect(b.first.label, '10 AM');
      expect(b.firstWhere((x) => x.hour == 12).label, '12 PM');
    });

    test('scans outside event hours widen the range, min 6 bars', () {
      final other = disco('o', start: nov(9, 10), end: nov(9, 12));
      final b = VolunteerLogic.hourly([nov(5, 20)], other, nov(5, 21));
      expect(b.length, 6);
      expect(b.last.hour, 23);
      expect(b.last.count, 0);
      expect(b.firstWhere((x) => x.hour == 20).count, 1);
    });
  });

  test('scan stats + message checks', () {
    const s = ScanStats(total: 142, valid: 138);
    expect(s.rejected, 4);
    expect(s.accuracy, closeTo(97.18, 0.01));
    expect(ScanStats.zero.accuracy, 0);
    expect(VolunteerLogic.messageError('  '), isNotNull);
    expect(VolunteerLogic.messageError('x' * 301), isNotNull);
    expect(VolunteerLogic.messageError('Move to Gate 2'), isNull);
  });
}

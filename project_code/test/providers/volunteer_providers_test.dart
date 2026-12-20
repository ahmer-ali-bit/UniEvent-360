import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/data/repositories/volunteer_repository.dart';
import 'package:unievent_360/features/volunteers/logic/volunteer_logic.dart';
import 'package:unievent_360/providers/volunteer_performance_provider.dart';
import 'package:unievent_360/providers/volunteers_provider.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/volunteer_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late VolunteerRepository repo;
  final now = nov(5, 15);

  setUp(() async {
    db = await seedTeam();
    repo = VolunteerRepository(firestore: db, clock: () => now);
  });

  group('VolunteersProvider', () {
    VolunteersProvider make({String uid = 'org', String eventId = 'ev'}) {
      final p = VolunteersProvider(
        auth: FakeAuth()
          ..signIn(
            student(
              uid: uid,
            ).copyWith(name: 'CS Society', role: UserRole.organizer),
          ),
        repository: repo,
        events: EventRepository(firestore: db),
        eventId: eventId,
        clock: () => now,
      );
      addTearDown(p.dispose);
      return p;
    }

    test('loads the team with duty + scans', () async {
      final p = make();
      await p.start();
      expect(p.loading, isFalse);
      expect(p.team.single.volunteerName, 'Zainab Fatima');
      expect(p.isOnDuty('vol'), isTrue);
      expect(p.scansToday('vol'), 3);
      expect((p.onDutyCount, p.scansTotal, p.gatesInUse), (1, 3, 1));
      expect(p.manage.$1, isTrue);
      expect(p.gates, VolunteerLogic.defaultGates);
    });

    test('another organizer is refused', () async {
      final p = make(uid: 'org2');
      await p.start();
      expect(p.error?.message, contains('Only the organizer'));
    });

    test('missing event → error', () async {
      final p = make(eventId: 'nope');
      await p.start();
      expect(p.error?.message, contains('no longer exists'));
    });

    test('filter, gates and search', () async {
      final p = make();
      await p.start();
      p.setFilter('nobody');
      expect(p.visible, isEmpty);
      p.addGate();
      expect(p.gate, 'Gate 4');
      p.setGate('Gate 2');
      expect(p.gate, 'Gate 2');
      await p.search('m');
      expect(p.results, isNull);
      await p.search('musa');
      expect(p.results?.single.uid, 'stu');
      expect(
        p.candidateFor(p.results!.single),
        VolunteerCandidate.makeVolunteer,
      );
    });

    test('assign → team + result role; change gate; remove', () async {
      final p = make();
      await p.start();
      await p.search('musa');
      p.setGate('Gate 2');
      final a = await p.assign(p.results!.single);
      expect(p.team, hasLength(2));
      expect(p.results!.single.role, UserRole.volunteer);
      expect(p.candidateFor(p.results!.single), VolunteerCandidate.assigned);
      await p.changeGate(a, 'Gate 3');
      expect(p.team.firstWhere((x) => x.id == a.id).gate, 'Gate 3');
      expect(await p.canRevert(a), isTrue);
      await p.remove(a, backToStudent: true);
      expect(p.team.single.volunteerId, 'vol');
      expect(p.results!.single.role, UserRole.student);
      p.removedElsewhere('ev_vol');
      expect(p.team, isEmpty);
    });

    test('ended event is read-only', () async {
      final late = VolunteersProvider(
        auth: FakeAuth()..signIn(organizer),
        repository: VolunteerRepository(firestore: db, clock: () => nov(6)),
        eventId: 'ev',
        clock: () => nov(6),
      );
      addTearDown(late.dispose);
      await late.start();
      expect(late.manage.$1, isFalse);
      expect(late.manage.$2, contains('ended'));
    });

    test('demo account → unavailable', () async {
      final p = VolunteersProvider(
        auth: FakeAuth()..signIn(student(uid: 'demo-org')),
        repository: repo,
        eventId: 'ev',
      );
      addTearDown(p.dispose);
      await p.start();
      expect(p.isAvailable, isFalse);
      expect(p.loading, isFalse);
    });
  });

  group('VolunteerPerformanceProvider', () {
    VolunteerPerformanceProvider make([String id = 'ev_vol']) {
      final p = VolunteerPerformanceProvider(
        auth: FakeAuth()..signIn(organizer),
        repository: repo,
        assignmentId: id,
        clock: () => now,
      );
      addTearDown(p.dispose);
      return p;
    }

    test('duty, rings, log and hourly chart', () async {
      final p = make();
      await p.start();
      expect(p.error, isNull);
      expect(p.volunteer?.name, 'Zainab Fatima');
      expect(p.onDuty, isTrue);
      expect(p.minutesToday, 60);
      expect((p.stats.total, p.stats.valid), (3, 2));
      expect(p.logs, hasLength(1));
      expect(p.hourly.first.hour, 10);
      expect(p.hourly.firstWhere((b) => b.hour == 11).count, 1);
      expect(p.canChange, isTrue);
    });

    test('unknown assignment → error', () async {
      final p = make('nope');
      await p.start();
      expect(p.error?.message, contains('no longer on the team'));
    });

    test('message + remove', () async {
      final p = make();
      await p.start();
      await p.sendMessage('Please move to Gate 2');
      final notes = await db.collection(FirestorePaths.notifications).get();
      expect(notes.docs.single.data()['body'], 'Please move to Gate 2');
      expect(await p.canRevert(), isTrue);
      await p.remove(backToStudent: false);
      expect(p.assignment?.isActive, isFalse);
      expect(p.canChange, isFalse);
    });
  });
}

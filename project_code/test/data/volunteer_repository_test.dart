import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/models/volunteer_models.dart';
import 'package:unievent_360/data/repositories/volunteer_repository.dart';
import 'package:unievent_360/features/notifications/logic/notification_logic.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/volunteer_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late VolunteerRepository repo;
  final event = teamEvent();
  final now = nov(5, 15);

  setUp(() async {
    db = await seedTeam();
    repo = VolunteerRepository(firestore: db, clock: () => now);
  });

  Future<UserModel> user(String uid) async => UserModel.fromMap(
    (await db.doc(FirestorePaths.user(uid)).get()).data()!,
    uid,
  );

  Future<Map<String, dynamic>> doc(String eventId, String uid) async =>
      (await db.doc(FirestorePaths.volunteerAssignment(eventId, uid)).get())
          .data()!;

  Future<List<Map<String, dynamic>>> all(String col) async => [
    for (final d in (await db.collection(col).get()).docs) d.data(),
  ];

  Matcher fails(String text) => throwsA(
    isA<AppException>().having((e) => e.message, 'message', contains(text)),
  );

  group('read', () {
    test('team, on duty, scans today, stats, chart, duty log', () async {
      final team = await repo.fetchTeam(event);
      expect(team.single.volunteerName, 'Zainab Fatima');
      expect(await repo.onDuty(event), {'vol'});
      expect(await repo.scansToday(event, ['vol', 'stu']), {
        'vol': 3,
        'stu': 0,
      });
      final a = team.single;
      final s = await repo.scanStats(a);
      expect((s.total, s.valid, s.rejected), (3, 2, 1));
      expect(await repo.scanTimesToday(a), hasLength(3));
      expect((await repo.dutyLogs(a)).single.isOnDuty, isTrue);
      expect((await repo.fetchAssignment(a.id))?.gate, 'Gate 1');
      expect((await repo.fetchEvent('ev'))?.title, 'TechFest 26');
    });

    test('search: name prefix, roll, students + volunteers only', () async {
      expect((await repo.searchUsers('musa')).single.uid, 'stu');
      expect((await repo.searchUsers('S23BINFT1M01099')).single.uid, 'vol');
      expect(await repo.searchUsers('cs soc'), isEmpty);
    });
  });

  group('assign', () {
    test('Make Volunteer: role + assignment + audit + notification', () async {
      final a = await repo.assign(
        event: event,
        actor: organizer,
        volunteer: await user('stu'),
        gate: 'Gate 2',
      );
      expect(a.id, 'ev_stu');
      final u = await user('stu');
      expect(u.role, UserRole.volunteer);
      final raw = (await db.doc(FirestorePaths.user('stu')).get()).data()!;
      expect(raw['lastAssignment'], 'ev_stu');
      final d = await doc('ev', 'stu');
      expect(d['gate'], 'Gate 2');
      expect(d['isActive'], isTrue);
      expect(d['organizerId'], 'org');
      expect(d['scanCount'], 0);
      expect(d['rollNumber'], 'S23BINFT1M01017');
      final audit = await all(FirestorePaths.auditLogs);
      expect(audit.single['action'], 'roleChanged');
      expect(audit.single['newValue'], 'volunteer');
      final note = (await all(FirestorePaths.notifications)).single;
      expect(note['type'], NotificationTypes.volunteerAssigned);
      expect(note['body'], contains('Gate 2'));
    });

    test('re-adding a removed volunteer keeps scans, no role change', () async {
      await db.doc(FirestorePaths.volunteerAssignment('ev', 'vol')).update({
        'isActive': false,
        'scanCount': 5,
      });
      final a = await repo.assign(
        event: event,
        actor: organizer,
        volunteer: await user('vol'),
        gate: 'Gate 3',
      );
      expect(a.scanCount, 5);
      final d = await doc('ev', 'vol');
      expect((d['isActive'], d['gate'], d['scanCount']), (true, 'Gate 3', 5));
      expect(await all(FirestorePaths.auditLogs), isEmpty);
    });

    test('already on the team / clash / ended / bad gate', () async {
      await expectLater(
        repo.assign(
          event: event,
          actor: organizer,
          volunteer: await user('vol'),
          gate: 'Gate 1',
        ),
        fails('already on this team'),
      );
      final other = assignment(
        eventId: 'x',
        uid: 'stu',
        start: nov(5, 16),
        end: nov(5, 20),
      );
      await db
          .doc(FirestorePaths.volunteerAssignment('x', 'stu'))
          .set(other.toMap());
      await expectLater(
        repo.assign(
          event: event,
          actor: organizer,
          volunteer: await user('stu'),
          gate: 'Gate 1',
        ),
        fails('same time'),
      );
      final late = VolunteerRepository(firestore: db, clock: () => nov(6));
      await expectLater(
        late.assign(
          event: event,
          actor: organizer,
          volunteer: await user('stu'),
          gate: 'Gate 1',
        ),
        fails('ended'),
      );
      await expectLater(
        repo.assign(
          event: event,
          actor: organizer,
          volunteer: await user('stu'),
          gate: 'Main',
        ),
        fails('gate'),
      );
    });

    test('staff accounts are refused', () async {
      await expectLater(
        repo.assign(
          event: event,
          actor: organizer,
          volunteer: organizer,
          gate: 'Gate 1',
        ),
        fails('Only active students'),
      );
    });
  });

  test('changeGate updates + tells the volunteer', () async {
    final a = (await repo.fetchTeam(event)).single;
    final moved = await repo.changeGate(
      event: event,
      actor: organizer,
      assignment: a,
      gate: 'Gate 4',
    );
    expect(moved.gate, 'Gate 4');
    expect((await doc('ev', 'vol'))['gate'], 'Gate 4');
    final note = (await all(FirestorePaths.notifications)).single;
    expect(note['title'], 'Your Gate Changed');
  });

  group('remove', () {
    late VolunteerAssignment a;
    setUp(() async => a = (await repo.fetchTeam(event)).single);

    test('canRevert: only duty → true; another live duty → false', () async {
      expect(await repo.canRevert(a), isTrue);
      await db
          .doc(FirestorePaths.volunteerAssignment('y', 'vol'))
          .set(
            assignment(eventId: 'y', start: nov(9), end: nov(9, 14)).toMap(),
          );
      expect(await repo.canRevert(a), isFalse);
    });

    test('remove + back to Student', () async {
      await repo.remove(actor: organizer, a: a, backToStudent: true);
      expect((await doc('ev', 'vol'))['isActive'], isFalse);
      expect((await user('vol')).role, UserRole.student);
      expect(
        (await all(FirestorePaths.auditLogs)).single['newValue'],
        'student',
      );
      final note = (await all(FirestorePaths.notifications)).single;
      expect(note['type'], NotificationTypes.volunteerRemoved);
      expect(note['body'], contains('Student account again'));
    });

    test('remove only keeps the role', () async {
      await repo.remove(actor: organizer, a: a, backToStudent: false);
      expect((await user('vol')).role, UserRole.volunteer);
      expect(await all(FirestorePaths.auditLogs), isEmpty);
    });
  });

  test('sendMessage: checked text → notification', () async {
    final a = (await repo.fetchTeam(event)).single;
    await expectLater(
      repo.sendMessage(actor: organizer, a: a, text: '  '),
      fails('Write a message'),
    );
    await repo.sendMessage(actor: organizer, a: a, text: ' Go to Gate 2 ');
    final note = (await all(FirestorePaths.notifications)).single;
    expect(note['type'], NotificationTypes.organizerMessage);
    expect(note['body'], 'Go to Gate 2');
    expect(note['title'], 'CS Society · TechFest 26');
  });
}

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/repositories/attendance_repository.dart';
import 'package:unievent_360/data/repositories/volunteer_repository.dart';
import 'package:unievent_360/features/attendance/logic/attendance_logic.dart';
import 'package:unievent_360/providers/attendance_provider.dart';

import '../helpers/attendance_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/scan_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  final now = DateTime.now();

  AttendanceProvider make({bool repos = true}) {
    final p = AttendanceProvider(
      auth: FakeAuth()..signIn(volunteer),
      volunteers: repos
          ? VolunteerRepository(firestore: db, clock: () => now)
          : null,
      repo: repos ? AttendanceRepository(firestore: db) : null,
      clock: () => now,
    );
    addTearDown(p.dispose);
    return p;
  }

  Future<void> flush() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  test('no repositories → unavailable, nothing loads', () async {
    db = FakeFirebaseFirestore();
    final p = make(repos: false);
    await p.start();
    expect((p.isAvailable, p.loading, p.selected), (false, false, null));
  });

  test('picks the live event; listeners only while visible', () async {
    db = await seedAttendance(now, scans: 20);
    final p = make();
    await p.start();
    expect(p.assignments.map((a) => a.eventId), ['ev', 'old']);
    expect(p.selected?.eventId, 'ev');
    expect(p.phase, AttendancePhase.live);
    expect((p.listening, p.feedLoading), (false, true));

    p.setVisible(true);
    await flush();
    expect(p.listening, isTrue);
    final s = p.summary;
    expect(
      (s.entered, s.total, s.pending, s.rejected, s.walkIns),
      (5, 10, 5, 1, 1),
    );
    expect(p.scans.length, AttendanceLogic.pageSize);
    expect(p.hasMore, isTrue);
    expect(p.isNew(p.scans.first), isFalse);
    expect(p.gates.map((g) => (g.gate, g.scans, g.mine, g.open)), [
      ('Gate 1', 2, false, true),
      ('Gate 2', 2, true, true),
      ('Gate 3', 1, false, false),
    ]);

    p.setVisible(false);
    expect(p.listening, isFalse);
  });

  test('a new scan arrives live and is marked NEW', () async {
    db = await seedAttendance(now);
    final p = make();
    await p.start();
    p.setVisible(true);
    await flush();
    expect(p.scans.length, 6);
    expect(p.hasMore, isFalse);
    await db
        .collection(FirestorePaths.scans)
        .doc('fresh')
        .set(liveScan(now.add(const Duration(seconds: 30)), 0, holder: 'Ali'));
    await db.doc(FirestorePaths.eventLiveStats('ev')).update({'valid': 6});
    await flush();
    expect(p.scans.first.id, 'fresh');
    expect(p.isNew(p.scans.first), isTrue);
    expect(p.isNew(p.scans[1]), isFalse);
    expect(p.summary.entered, 6);
  });

  test('load more appends older scans until the end', () async {
    db = await seedAttendance(now, scans: 20);
    final p = make();
    await p.start();
    p.setVisible(true);
    await flush();
    await p.loadMore();
    expect(p.scans.length, 20);
    expect(p.scans.last.id, 's19');
    expect(p.hasMore, isFalse);
    expect(p.isNew(p.scans.first), isFalse);
  });

  test('gate filter narrows the feed; tapping again clears it', () async {
    db = await seedAttendance(now, scans: 20);
    final p = make();
    await p.start();
    p.setVisible(true);
    await flush();
    p.filterGate('Gate 1');
    expect(p.gateFilter, 'Gate 1');
    await flush();
    expect(p.scans.every((s) => s.gate == 'Gate 1'), isTrue);
    expect(p.scans.length, 7);
    p.filterGate('Gate 1');
    await flush();
    expect(p.gateFilter, isNull);
    expect(p.scans.length, AttendanceLogic.pageSize);
  });

  test('switching event resets the figures', () async {
    db = await seedAttendance(now);
    final p = make();
    await p.start();
    p.setVisible(true);
    await flush();
    p.select(p.assignments[1]);
    await flush();
    expect(p.selected?.eventId, 'old');
    expect(p.phase, AttendancePhase.ended);
    expect((p.summary.entered, p.summary.total), (0, 0));
    expect(p.scans, isEmpty);
    expect(p.gates.single.gate, 'Gate 2');
  });
}

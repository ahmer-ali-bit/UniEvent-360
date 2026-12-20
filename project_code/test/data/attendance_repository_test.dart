import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/repositories/attendance_repository.dart';
import 'package:unievent_360/features/attendance/logic/attendance_logic.dart';

import '../helpers/attendance_fakes.dart';

void main() {
  final now = DateTime.now();
  late FakeFirebaseFirestore db;
  late AttendanceRepository repo;

  setUp(() async {
    db = await seedAttendance(now, scans: 20);
    repo = AttendanceRepository(firestore: db);
  });

  test('live stats + sold, and zeros before the first scan', () async {
    final s = await repo.watchLive('ev').first;
    expect((s.valid, s.rejected, s.walkIns), (5, 1, 1));
    expect(s.gateCounts['Gate 3'], 1);
    expect(await repo.watchSold('ev').first, 10);
    final none = await repo.watchLive('none').first;
    expect(none.valid, 0);
    expect(await repo.watchSold('none').first, 0);
  });

  test('recent: newest 15 of the event, optional gate filter', () async {
    final all = await repo.watchRecent('ev').first;
    expect(all.length, AttendanceLogic.pageSize);
    expect(all.first.id, 's0');
    expect(all[1].walkIn, isTrue);
    final g1 = await repo.watchRecent('ev', gate: 'Gate 1').first;
    expect(g1.map((s) => s.id), ['s0', 's3', 's6', 's9', 's12', 's15', 's18']);
  });

  test('older page starts right after the given time', () async {
    final head = await repo.watchRecent('ev').first;
    final older = await repo.olderScans('ev', before: head.last.at);
    expect(older.map((s) => s.id), ['s15', 's16', 's17', 's18', 's19']);
    final g2 = await repo.olderScans(
      'ev',
      before: now.subtract(const Duration(minutes: 15)),
      gate: 'Gate 2',
    );
    expect(g2.map((s) => s.id), ['s16', 's17', 's19']);
  });

  test('live stream follows new scans', () async {
    final stream = repo.watchRecent('ev');
    final seen = <String>[];
    final sub = stream.listen((l) => seen.add(l.first.id));
    await Future<void>.delayed(Duration.zero);
    await db
        .collection(FirestorePaths.scans)
        .doc('fresh')
        .set(liveScan(now.add(const Duration(minutes: 1)), 0));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await sub.cancel();
    expect(seen.last, 'fresh');
  });

  test('staffed gates = active teammates', () async {
    expect(await repo.staffedGates('ev'), {'Gate 1', 'Gate 2'});
    await db.doc('${FirestorePaths.volunteerAssignments}/ev_vol2').update({
      'isActive': false,
    });
    expect(await repo.staffedGates('ev'), {'Gate 2'});
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/features/attendance/logic/attendance_logic.dart';

import '../../helpers/attendance_fakes.dart';

void main() {
  final now = DateTime.utc(2026, 11, 5, 6);

  ScanModel scan(
    String id,
    int minsAgo, {
    ScanResult result = ScanResult.valid,
    bool walkIn = false,
    String? holder = 'Ayesha Khan',
  }) => ScanModel(
    id: id,
    eventId: 'ev',
    volunteerId: 'vol',
    volunteerName: 'Zainab Fatima',
    gate: 'Gate 2',
    result: result,
    holderName: holder,
    walkIn: walkIn,
    at: now.subtract(Duration(minutes: minsAgo)),
  );

  test('phase: upcoming until start − 1 h, live until the end', () {
    final a = gateDuty(
      'ev',
      start: now.add(const Duration(hours: 3)),
      end: now.add(const Duration(hours: 6)),
    );
    expect(AttendanceLogic.phase(a, now), AttendancePhase.upcoming);
    expect(
      AttendanceLogic.phase(a, now.add(const Duration(hours: 1))),
      AttendancePhase.upcoming,
    );
    expect(
      AttendanceLogic.phase(a, now.add(const Duration(hours: 2))),
      AttendancePhase.live,
    );
    expect(
      AttendanceLogic.phase(a, now.add(const Duration(hours: 6))),
      AttendancePhase.ended,
    );
    expect(AttendanceLogic.note(a, now), contains('Gates open at'));
    expect(AttendanceLogic.note(a, now.add(const Duration(hours: 2))), isNull);
    expect(
      AttendanceLogic.note(a, now.add(const Duration(hours: 7))),
      contains('final figures'),
    );
  });

  test('summary: ring = valid / sold, pending never negative', () {
    final s = AttendanceLogic.summary(
      const LiveStatsModel(valid: 142, rejected: 4, walkIns: 12),
      182,
    );
    expect((s.entered, s.total, s.pending, s.percent), (142, 182, 40, 78));
    final over = AttendanceLogic.summary(const LiveStatsModel(valid: 5), 3);
    expect((over.pending, over.ratio), (0, 1.0));
    final none = AttendanceLogic.summary(LiveStatsModel.empty, 0);
    expect((none.ratio, none.percent), (0.0, 0));
    expect(
      AttendanceLogic.totalSold(const [
        InventoryModel(tierId: 'a', name: 'A', sold: 8),
        InventoryModel(tierId: 'b', name: 'B', sold: 2),
      ]),
      10,
    );
  });

  test('gates: mine + scanned + staffed, by number; closed = no one', () {
    final rows = AttendanceLogic.gates(
      {'Gate 10': 1, 'Gate 1': 65, 'Gate 3': 4},
      'Gate 2',
      {'Gate 1', 'Gate 2', 'Gate 4'},
    );
    expect(rows.map((r) => r.gate), [
      'Gate 1',
      'Gate 2',
      'Gate 3',
      'Gate 4',
      'Gate 10',
    ]);
    expect(rows.map((r) => r.open), [true, true, false, true, false]);
    expect(rows.where((r) => r.mine).single.gate, 'Gate 2');
    expect(AttendanceLogic.barRatio(rows[0], rows), 1.0);
    expect(AttendanceLogic.barRatio(rows[3], rows), 0.0);
    // Team unknown → nothing is shown as closed.
    final unknown = AttendanceLogic.gates({'Gate 3': 4}, 'Gate 2', null);
    expect(unknown.every((r) => r.open), isTrue);
    expect(AttendanceLogic.barRatio(unknown[0], [unknown[0]]), 0.0);
  });

  test('merge: newest first, no duplicates, ties by id', () {
    final merged = AttendanceLogic.merge(
      [scan('a', 5), scan('b', 3)],
      [scan('c', 1), scan('b', 3), scan('d', 3)],
    );
    expect(merged.map((s) => s.id), ['c', 'd', 'b', 'a']);
  });

  test('feed chip + title + clock', () {
    expect(AttendanceLogic.kind(scan('a', 0)), FeedKind.valid);
    expect(AttendanceLogic.kind(scan('a', 0, walkIn: true)), FeedKind.walkIn);
    expect(
      AttendanceLogic.kind(scan('a', 0, result: ScanResult.alreadyScanned)),
      FeedKind.rejected,
    );
    expect(AttendanceLogic.title(scan('a', 0)), 'Ayesha Khan');
    expect(
      AttendanceLogic.title(
        scan('a', 0, result: ScanResult.fake, holder: null),
      ),
      'Fake ticket',
    );
    // 06:00 UTC = 11:00 AM PKT.
    expect(AttendanceLogic.clock(now), '11:00:00 AM');
  });
}

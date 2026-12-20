import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/date_utils.dart';

void main() {
  test('dayKey / monthKey use Pakistan time', () {
    final lateNightUtc = DateTime.utc(2025, 5, 31, 20); // 1 Jun 01:00 PKT
    expect(DateUtilsX.dayKey(lateNightUtc), '20250601');
    expect(DateUtilsX.monthKey(lateNightUtc), '202506');
  });

  test('dayKeys covers every PKT day of an overnight event', () {
    final start = DateUtilsX.fromPkt(2025, 5, 25, 22);
    final end = DateUtilsX.fromPkt(2025, 5, 26, 2);
    expect(DateUtilsX.dayKeys(start, end), ['20250525', '20250526']);
    expect(DateUtilsX.dayKeys(end, start), ['20250526']);
  });

  test('isEventCompleted (lazy completion)', () {
    final now = DateTime.utc(2026, 1, 1);
    final past = now.subtract(const Duration(hours: 1));
    expect(
      DateUtilsX.isEventCompleted(status: 'approved', endAt: past, now: now),
      isTrue,
    );
    expect(
      DateUtilsX.isEventCompleted(status: 'pending', endAt: past, now: now),
      isFalse,
    );
    expect(
      DateUtilsX.isEventCompleted(
        status: 'completed',
        endAt: now.add(const Duration(days: 1)),
        now: now,
      ),
      isTrue,
    );
  });
}

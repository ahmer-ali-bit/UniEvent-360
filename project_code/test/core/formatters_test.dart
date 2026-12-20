import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/formatters.dart';

void main() {
  group('currency', () {
    test('formats rupees', () {
      expect(Formatters.currency(1500), 'Rs. 1,500');
      expect(Formatters.currency(99.5), 'Rs. 99.5');
      expect(Formatters.currency(0), 'Rs. 0');
      expect(Formatters.currency(0, freeLabel: true), 'Free');
    });
  });

  group('compact', () {
    test('never over-reports', () {
      expect(Formatters.compact(999), '999');
      expect(Formatters.compact(1200), '1.2K');
      expect(Formatters.compact(1999), '1.9K');
      expect(Formatters.compact(1000), '1K');
      expect(Formatters.compact(1500000), '1.5M');
      expect(Formatters.compact(-2500), '-2.5K');
    });
  });

  group('dates are shown in PKT', () {
    // 2025-05-20 05:00 UTC == 10:00 AM PKT
    final instant = DateTime.utc(2025, 5, 20, 5);
    test('date / time', () {
      expect(Formatters.date(instant), 'May 20, 2025');
      expect(Formatters.time(instant), '10:00 AM');
      expect(Formatters.dateWithDay(instant), 'May 20, 2025 (Tue)');
    });
    test('late UTC evening is next day in PKT', () {
      expect(Formatters.date(DateTime.utc(2025, 5, 20, 20)), 'May 21, 2025');
    });
  });

  group('relative', () {
    final now = DateTime.utc(2025, 5, 20, 12);
    test('past', () {
      expect(
        Formatters.relative(
          now.subtract(const Duration(seconds: 10)),
          now: now,
        ),
        'just now',
      );
      expect(
        Formatters.relative(now.subtract(const Duration(minutes: 5)), now: now),
        '5 min ago',
      );
      expect(
        Formatters.relative(now.subtract(const Duration(hours: 3)), now: now),
        '3 hr ago',
      );
      expect(
        Formatters.relative(now.subtract(const Duration(days: 1)), now: now),
        'Yesterday',
      );
    });
    test('future', () {
      expect(
        Formatters.relative(
          now.add(const Duration(minutes: 5, seconds: 2)),
          now: now,
        ),
        'in 5 min',
      );
      expect(
        Formatters.relative(
          now.add(const Duration(days: 2, minutes: 1)),
          now: now,
        ),
        'in 2 days',
      );
    });
  });

  test('countdown', () {
    expect(
      Formatters.countdown(const Duration(hours: 2, minutes: 15, seconds: 9)),
      '02:15:09',
    );
    expect(
      Formatters.countdown(const Duration(days: 3, hours: 4, minutes: 10)),
      '3d 04:10:00',
    );
    expect(Formatters.countdown(const Duration(seconds: -5)), '00:00:00');
  });

  test('distance & duration', () {
    expect(Formatters.distance(850), '850 m');
    expect(Formatters.distance(1234), '1.2 km');
    expect(Formatters.duration(const Duration(minutes: 15)), '~15 min');
    expect(Formatters.duration(const Duration(minutes: 80)), '~1 hr 20 min');
  });
}

/// Keeps every dated test fixture "fresh" forever.
///
/// The fixtures were written around October/November 2026 (`nov5(10)`,
/// `certNow = 25 Oct 2026`…). Once the real clock passed those dates, whole
/// suites failed: "upcoming" events became past events, day keys no longer
/// matched and calendar rollups landed in other months.
///
/// [monthShift] slides the whole scenario forward by a whole number of
/// months AND a whole number of weeks, so day-of-month, month distance AND
/// weekdays all stay exactly as written while the fixtures sit ahead of the
/// real clock. `now`-based tests such as "next week" or "this month" keep
/// working forever without touching a single fixture date.
library;

/// Whole-month slide applied to every 2026 fixture date.
final Duration monthShift = _computeMonthShift();

/// Floor: the fixtures must stay at least this far ahead of the real clock.
const _margin = Duration(days: 10);

const List<int> _longMonths = [1, 3, 5, 7, 8, 10, 12];

DateTime get _fixtureStart => DateTime.utc(2026, 11, 1);

Duration _computeMonthShift() {
  final real = DateTime.now().toUtc();
  final limit = DateTime.utc(real.year, real.month, real.day).add(_margin);
  // The first 1st-of-a-31-day-month that is both safely ahead of the real
  // clock AND a whole number of weeks away, so weekdays never move either.
  for (var k = 1; k < 600; k++) {
    final d = DateTime.utc(2026, 11 + k, 1);
    if (!d.isAfter(limit)) continue;
    final days = d.difference(_fixtureStart).inDays;
    if (days % 7 != 0) continue;
    return Duration(days: days);
  }
  return const Duration(days: 7 * 52);
}

/// PKT instant of [month]/[day] 2026 at [hour], moved by [monthShift].
DateTime shiftPkt(int month, int day, [int hour = 0]) =>
    DateTime.utc(2026, month, day, hour)
        .subtract(const Duration(hours: 5))
        .add(monthShift);

/// `yyyyMMdd` PKT day key of a shifted 2026 date.
String shiftDayKey(int month, int day) {
  final p = DateTime.utc(2026, month, day).add(monthShift);
  return '${p.year}${_two(p.month)}${_two(p.day)}';
}

/// `yyyyMM` PKT month key of a shifted 2026 date.
String shiftMonthKey(int month, [int day = 25]) =>
    shiftDayKey(month, day).substring(0, 6);

String _two(int v) => v.toString().padLeft(2, '0');

/// The analytics fixtures' "now" (25 Oct 2026, 12:00 PM PKT) after the shift.
DateTime get shiftedNow => DateTime.utc(2026, 10, 25, 7).add(monthShift);

/// `yyyyMM` of the month [n] months before the shifted now (0 = its month).
String shiftedMonthAgo(int n) {
  final p = shiftedNow;
  final d = DateTime.utc(p.year, p.month - n, 1);
  return '${d.year}${_two(d.month)}';
}

/// Plain calendar day (no timezone maths) of a shifted 2026 date — use it where
/// an API expects "a day" rather than an instant, e.g. custom ranges.
DateTime shiftDate(int month, int day) =>
    DateTime.utc(2026, month, day).add(monthShift);

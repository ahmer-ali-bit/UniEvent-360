/// Date helpers for Pakistan Standard Time (PKT = UTC+5, no daylight saving).
///
/// Firestore stores UTC `Timestamp`s. To show/compare in PKT we convert to a
/// "PKT wall-clock" [DateTime]: a UTC-flagged DateTime whose fields
/// (year, month, day, hour…) equal the time on a clock in Pakistan.
abstract final class DateUtilsX {
  static const Duration pktOffset = Duration(hours: 5);

  /// Any instant → PKT wall-clock DateTime.
  static DateTime toPkt(DateTime instant) => instant.toUtc().add(pktOffset);

  /// PKT wall-clock fields → real instant (UTC).
  static DateTime fromPkt(
    int year,
    int month,
    int day, [
    int hour = 0,
    int minute = 0,
  ]) => DateTime.utc(year, month, day, hour, minute).subtract(pktOffset);

  /// Current time as PKT wall-clock.
  static DateTime nowPkt([DateTime? now]) => toPkt(now ?? DateTime.now());

  /// Start of the PKT day (as a real instant) for [instant].
  static DateTime startOfDayPkt(DateTime instant) {
    final p = toPkt(instant);
    return fromPkt(p.year, p.month, p.day);
  }

  static bool isSamePktDay(DateTime a, DateTime b) {
    final x = toPkt(a), y = toPkt(b);
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  static bool isToday(DateTime instant, {DateTime? now}) =>
      isSamePktDay(instant, now ?? DateTime.now());

  static bool isTomorrow(DateTime instant, {DateTime? now}) => isSamePktDay(
    instant,
    (now ?? DateTime.now()).add(const Duration(days: 1)),
  );

  /// True if [instant] falls in the current PKT week (Monday → Sunday).
  static bool isThisWeek(DateTime instant, {DateTime? now}) {
    final n = toPkt(now ?? DateTime.now());
    final weekStart = DateTime.utc(
      n.year,
      n.month,
      n.day,
    ).subtract(Duration(days: n.weekday - 1));
    final weekEnd = weekStart.add(const Duration(days: 7));
    final p = toPkt(instant);
    return !p.isBefore(weekStart) && p.isBefore(weekEnd);
  }

  static bool isThisMonth(DateTime instant, {DateTime? now}) {
    final n = toPkt(now ?? DateTime.now());
    final p = toPkt(instant);
    return n.year == p.year && n.month == p.month;
  }

  /// Half-open interval overlap: [aStart, aEnd) ∩ [bStart, bEnd) ≠ ∅.
  /// Touching ranges (aEnd == bStart) do NOT overlap.
  static bool overlaps(
    DateTime aStart,
    DateTime aEnd,
    DateTime bStart,
    DateTime bEnd,
  ) => aStart.isBefore(bEnd) && bStart.isBefore(aEnd);

  /// Whole days from today (PKT) until [instant]'s PKT date. Negative if past.
  static int daysUntil(DateTime instant, {DateTime? now}) {
    final a = toPkt(now ?? DateTime.now());
    final b = toPkt(instant);
    return DateTime.utc(
      b.year,
      b.month,
      b.day,
    ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// PKT calendar day key `yyyyMMdd` (used in doc ids like `stats/daily_20250525`).
  static String dayKey(DateTime instant) {
    final p = toPkt(instant);
    return '${p.year}${_two(p.month)}${_two(p.day)}';
  }

  /// PKT month key `yyyyMM`.
  static String monthKey(DateTime instant) {
    final p = toPkt(instant);
    return '${p.year}${_two(p.month)}';
  }

  /// Every PKT day touched by [start, end) (end exclusive), e.g. an event from
  /// 25 May 22:00 to 26 May 02:00 → ['20250525', '20250526'].
  static List<String> dayKeys(DateTime start, DateTime end) {
    if (!end.isAfter(start)) return [dayKey(start)];
    final keys = <String>[];
    var day = startOfDayPkt(start);
    while (day.isBefore(end)) {
      keys.add(dayKey(day));
      day = day.add(const Duration(days: 1));
    }
    return keys;
  }

  /// Event is completed when its status is `completed`, or it is
  /// approved/postponed and already ended (lazy completion — no server needed).
  static bool isEventCompleted({
    required String status,
    required DateTime endAt,
    DateTime? now,
  }) {
    if (status == 'completed') return true;
    final ended = !endAt.isAfter(now ?? DateTime.now());
    return ended && (status == 'approved' || status == 'postponed');
  }
}

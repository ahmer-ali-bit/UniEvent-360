/// Keeps every dated test fixture "fresh" forever.
///
/// The fixtures were written around October/November 2026 (`nov5(10)`,
/// `certNow = 25 Oct 2026`…). Once the real clock passed those dates,
/// "upcoming" events became "past" events and whole suites failed for no code
/// reason.
///
/// [testShiftFrom] returns a whole number of DAYS that moves a fixture's
/// anchor to *tomorrow*, so:
///   * "now" fixtures are always slightly ahead of the real clock,
///   * fixtures that are days in the past stay in the past,
///   * all relative distances inside a scenario are unchanged.
library;

/// Whole days that move [anchor] to tomorrow this run.
Duration testShiftFrom(DateTime anchor) {
  final real = DateTime.now().toUtc();
  final startOfToday = DateTime.utc(real.year, real.month, real.day);
  final anchorDay = DateTime.utc(anchor.year, anchor.month, anchor.day);
  final days = startOfToday.add(const Duration(days: 1)).difference(anchorDay).inDays;
  return Duration(days: days);
}

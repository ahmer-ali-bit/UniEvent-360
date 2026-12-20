import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/date_utils.dart';

void main() {
  test('toPkt / fromPkt round trip', () {
    final instant = DateUtilsX.fromPkt(2025, 5, 20, 10, 30);
    expect(instant, DateTime.utc(2025, 5, 20, 5, 30));
    final pkt = DateUtilsX.toPkt(instant);
    expect(
      [pkt.year, pkt.month, pkt.day, pkt.hour, pkt.minute],
      [2025, 5, 20, 10, 30],
    );
  });

  test('same PKT day across UTC midnight', () {
    // 19:30 UTC May 20 = 00:30 PKT May 21
    final a = DateTime.utc(2025, 5, 20, 19, 30);
    final b = DateTime.utc(2025, 5, 21, 10);
    expect(DateUtilsX.isSamePktDay(a, b), isTrue);
  });

  test('today / tomorrow', () {
    final now = DateUtilsX.fromPkt(2025, 5, 20, 23);
    expect(
      DateUtilsX.isToday(DateUtilsX.fromPkt(2025, 5, 20, 1), now: now),
      isTrue,
    );
    expect(
      DateUtilsX.isTomorrow(DateUtilsX.fromPkt(2025, 5, 21, 9), now: now),
      isTrue,
    );
    expect(
      DateUtilsX.isToday(DateUtilsX.fromPkt(2025, 5, 21, 0, 10), now: now),
      isFalse,
    );
  });

  test('this week is Monday to Sunday', () {
    final wed = DateUtilsX.fromPkt(2025, 5, 21, 12); // Wednesday
    expect(
      DateUtilsX.isThisWeek(DateUtilsX.fromPkt(2025, 5, 19), now: wed),
      isTrue,
    ); // Mon
    expect(
      DateUtilsX.isThisWeek(DateUtilsX.fromPkt(2025, 5, 25, 23), now: wed),
      isTrue,
    ); // Sun
    expect(
      DateUtilsX.isThisWeek(DateUtilsX.fromPkt(2025, 5, 26), now: wed),
      isFalse,
    ); // next Mon
  });

  test('overlaps is half-open', () {
    final s = DateTime.utc(2025, 1, 1, 10), e = DateTime.utc(2025, 1, 1, 12);
    expect(
      DateUtilsX.overlaps(
        s,
        e,
        DateTime.utc(2025, 1, 1, 11),
        DateTime.utc(2025, 1, 1, 13),
      ),
      isTrue,
    );
    expect(DateUtilsX.overlaps(s, e, e, DateTime.utc(2025, 1, 1, 14)), isFalse);
  });

  test('daysUntil', () {
    final now = DateUtilsX.fromPkt(2025, 5, 20, 23, 59);
    expect(
      DateUtilsX.daysUntil(DateUtilsX.fromPkt(2025, 5, 21, 0, 1), now: now),
      1,
    );
    expect(DateUtilsX.daysUntil(DateUtilsX.fromPkt(2025, 5, 18), now: now), -2);
  });
}

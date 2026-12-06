import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/features/duty/logic/duty_logic.dart';

import '../../helpers/discovery_fakes.dart';
import '../../helpers/volunteer_fakes.dart';

void main() {
  final live = assignment(start: nov(5, 10), end: nov(5, 18));
  final soon = assignment(eventId: 'b', start: nov(6, 9), end: nov(6, 12));
  final done = assignment(eventId: 'c', start: nov(3, 9), end: nov(3, 12));

  test('phase: upcoming → active → completed', () {
    expect(DutyLogic.phase(live, nov(5, 9)), DutyPhase.upcoming);
    expect(DutyLogic.phase(live, nov(5, 10)), DutyPhase.active);
    expect(DutyLogic.phase(live, nov(5, 18)), DutyPhase.completed);
  });

  test('window: opens 1 h before the start, closes at the end', () {
    expect(DutyLogic.window(nov(5, 10), nov(5, 18), nov(5, 9)).$1, isTrue);
    final (early, why) = DutyLogic.window(nov(5, 10), nov(5, 18), nov(5, 8));
    expect(early, isFalse);
    expect(why, contains('opens'));
    expect(why, isNot(contains(','))); // same day → time only
    expect(
      DutyLogic.window(nov(6, 10), nov(6, 18), nov(5, 8)).$2,
      contains(','),
    );
    expect(
      DutyLogic.window(nov(5, 10), nov(5, 18), nov(5, 18)).$2,
      'This event has ended.',
    );
  });

  test('canCheckIn: one open duty at a time', () {
    expect(DutyLogic.canCheckIn(live, nov(5, 12)).$1, isTrue);
    final open = dutyLog('d', nov(5, 11));
    expect(
      DutyLogic.canCheckIn(live, nov(5, 12), open: open).$2,
      'You are already checked in.',
    );
    expect(
      DutyLogic.canCheckIn(soon, nov(6, 8), open: open).$2,
      'Check out of your current duty first.',
    );
  });

  test('distance + verified radius', () {
    expect(DutyLogic.distanceMeters(29.379, 71.7647, 29.379, 71.7647), 0);
    final m = DutyLogic.distanceMeters(29.379, 71.7647, 29.3880, 71.7647);
    expect(m, inInclusiveRange(990, 1010));
    expect(DutyLogic.verified(300), isTrue);
    expect(DutyLogic.verified(301), isFalse);
    expect(DutyLogic.verified(null), isFalse);
    expect(DutyLogic.hasVenuePin(live), isFalse);
  });

  test('away message: distance or GPS problem', () {
    expect(
      DutyLogic.awayMessage(const DutyFix(meters: 1200)),
      contains('(1.2 km)'),
    );
    final msg = DutyLogic.awayMessage(
      DutyFix(problem: DutyLogic.locationProblem('location-off')),
    );
    expect(msg, startsWith('Location (GPS) is turned off.'));
    expect(DutyLogic.locationProblem('x'), 'Could not get your location.');
    expect(const DutyFix(meters: 120).verified, isTrue);
  });

  test('liveTimer: HH:MM:SS past 24 h, never negative', () {
    expect(
      DutyLogic.liveTimer(const Duration(hours: 2, minutes: 34, seconds: 15)),
      '02:34:15',
    );
    expect(DutyLogic.liveTimer(const Duration(hours: 26)), '26:00:00');
    expect(DutyLogic.liveTimer(const Duration(seconds: -5)), '00:00:00');
  });

  test('autoCloseDue: open + event ended more than 2 h ago', () {
    final open = dutyLog('d', nov(5, 14));
    expect(DutyLogic.autoCloseDue(open, nov(5, 18), nov(5, 20)), isFalse);
    expect(DutyLogic.autoCloseDue(open, nov(5, 18), nov(5, 21)), isTrue);
    expect(
      DutyLogic.autoCloseDue(
        dutyLog('d', nov(5, 14), nov(5, 15)),
        nov(5, 18),
        nov(5, 23),
      ),
      isFalse,
    );
    // Event moved before the check-in → leave it for a manual check-out.
    expect(DutyLogic.autoCloseDue(open, nov(5, 13), nov(5, 23)), isFalse);
  });

  test('sorted, next and eventsToday', () {
    final now = nov(5, 12);
    final list = DutyLogic.sorted([done, soon, live], now);
    expect(list.map((a) => a.eventId), ['ev', 'b', 'c']);
    expect(DutyLogic.next(list, now)?.eventId, 'ev');
    expect(DutyLogic.next(list, nov(5, 19))?.eventId, 'b');
    expect(DutyLogic.next([done], now), isNull);
    expect(DutyLogic.eventsToday(list, now), 1);
    expect(DutyLogic.sorted([live.copyWith(isActive: false)], now), isEmpty);
  });
}

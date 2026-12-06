import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/features/lifecycle/logic/lifecycle_logic.dart';

import '../../helpers/approval_fakes.dart';
import '../../helpers/event_fakes.dart';
import '../../helpers/test_clock.dart';

void main() {
  final live = testEvent('e1', status: EventStatus.approved);

  group('requestBlock', () {
    test('live event before the start can be changed', () {
      expect(LifecycleLogic.requestBlock(live, eventNow), isNull);
      expect(LifecycleLogic.canRequest(live, eventNow), isTrue);
    });

    test('closed, started or already asked events are blocked', () {
      expect(
        LifecycleLogic.requestBlock(
          live.copyWith(status: EventStatus.cancelled),
          eventNow,
        ),
        contains('cancelled'),
      );
      expect(
        LifecycleLogic.requestBlock(
          live.copyWith(status: EventStatus.pending),
          eventNow,
        ),
        contains('Only live events'),
      );
      expect(
        LifecycleLogic.requestBlock(live, nov5(10)),
        contains('already started'),
      );
      expect(
        LifecycleLogic.requestBlock(
          changeEvent('c', PendingChangeType.cancel),
          eventNow,
        ),
        contains('already waiting'),
      );
    });
  });

  test('canComplete only after the end of a live event', () {
    expect(LifecycleLogic.canComplete(live, nov5(12)), isFalse);
    expect(LifecycleLogic.canComplete(live, nov5(13)), isTrue);
    expect(
      LifecycleLogic.canComplete(
        live.copyWith(status: EventStatus.cancelled),
        nov5(20),
      ),
      isFalse,
    );
  });

  test('opt-out window is open only while postponed and in time', () {
    final p = EventModel.fromMap({
      ...live.toMap(),
      'status': 'postponed',
      'refundOptOutUntil': nov5(9),
    }, 'e1');
    expect(LifecycleLogic.isOptOutOpen(p, nov5(8)), isTrue);
    expect(LifecycleLogic.isOptOutOpen(p, nov5(9)), isFalse);
    expect(LifecycleLogic.isOptOutOpen(live, nov5(8)), isFalse);
    expect(
      LifecycleLogic.optOutUntil(eventNow, 48),
      eventNow.add(const Duration(hours: 48)),
    );
  });

  group('slots', () {
    test('minutesOf and daySpan use PKT', () {
      expect(LifecycleLogic.minutesOf(nov5(10)), 600);
      expect(LifecycleLogic.daySpan(nov5(22), nov5(23)), 0);
      expect(
        LifecycleLogic.daySpan(nov5(22), shiftPkt(11, 6, 2)),
        1,
      );
    });

    test('slot builds PKT instants and rolls overnight ends', () {
      final day = shiftDate(11, 7);
      final (s, e) = LifecycleLogic.slot(day, 600, 780);
      expect(s, shiftPkt(11, 7, 10));
      expect(e, shiftPkt(11, 7, 13));
      final (s2, e2) = LifecycleLogic.slot(day, 1320, 60);
      expect(e2.difference(s2), const Duration(hours: 3));
      final (_, e3) = LifecycleLogic.slot(day, 600, 780, extraDays: 1);
      expect(e3, shiftPkt(11, 8, 13));
    });

    test('slotLabel marks later end days', () {
      expect(
        LifecycleLogic.slotLabel(nov5(10), nov5(13)),
        isNot(contains('+')),
      );
      expect(
        LifecycleLogic.slotLabel(nov5(22), shiftPkt(11, 6, 2)),
        endsWith('(+1 day)'),
      );
    });
  });

  group('validation', () {
    test('isSame compares date, time and venue', () {
      bool same({DateTime? start, String venue = 'v1'}) =>
          LifecycleLogic.isSame(
            event: live,
            start: start ?? live.startAt,
            end: live.endAt,
            venueId: venue,
          );
      expect(same(venue: live.venueId), isTrue);
      expect(same(venue: 'v9'), isFalse);
      expect(
        same(
          start: live.startAt.subtract(const Duration(hours: 1)),
          venue: live.venueId,
        ),
        isFalse,
      );
    });

    test('scheduleError needs a change and a valid future slot', () {
      expect(
        LifecycleLogic.scheduleError(
          event: live,
          start: live.startAt,
          end: live.endAt,
          venueId: live.venueId,
          now: eventNow,
        ),
        'Pick a new date, time or venue',
      );
      expect(
        LifecycleLogic.scheduleError(
          event: live,
          start: live.startAt,
          end: live.endAt,
          venueId: 'v2',
          now: eventNow,
        ),
        isNull,
      );
      expect(
        LifecycleLogic.scheduleError(
          event: live,
          start: nov5(12),
          end: nov5(11),
          venueId: live.venueId,
          now: eventNow,
        ),
        isNotNull,
      );
    });

    test('capacityError when the venue is too small', () {
      expect(
        LifecycleLogic.capacityError(
          capacity: 100,
          venueName: 'Lab 3',
          seats: 200,
        ),
        startsWith('Lab 3 holds 100'),
      );
      expect(
        LifecycleLogic.capacityError(capacity: 0, venueName: 'X', seats: 200),
        isNull,
      );
    });

    test('reasonError limits', () {
      expect(LifecycleLogic.reasonError(''), 'Please give a reason');
      expect(LifecycleLogic.reasonError('short'), contains('At least'));
      expect(LifecycleLogic.reasonError('x' * 251), contains('At most'));
      expect(LifecycleLogic.reasonError('Heavy rain is expected'), isNull);
    });

    test('cancelReasonError needs a listed reason; Other needs notes', () {
      expect(LifecycleLogic.cancelReasonError(null, ''), 'Choose a reason');
      expect(LifecycleLogic.cancelReasonError('Bored', ''), 'Choose a reason');
      expect(LifecycleLogic.cancelReasonError('Venue Issue', ''), isNull);
      expect(
        LifecycleLogic.cancelReasonError('Other', 'short'),
        contains('notes'),
      );
      expect(
        LifecycleLogic.cancelReasonError('Other', 'The plan changed today'),
        isNull,
      );
      expect(
        LifecycleLogic.cancelReasonError('Venue Issue', 'x' * 251),
        contains('at most'),
      );
    });

    test('confirmed needs the exact word', () {
      expect(LifecycleLogic.confirmed(' CANCEL '), isTrue);
      expect(LifecycleLogic.confirmed('cancel'), isFalse);
    });
  });

  test('impactText', () {
    expect(
      LifecycleLogic.impactText(
        const CancelImpact(bookings: 0, amount: 0, pending: 0),
      ),
      contains('nobody needs a refund'),
    );
    final t = LifecycleLogic.impactText(
      const CancelImpact(bookings: 2, amount: 1000, pending: 1),
    );
    expect(t, contains('2 bookings refunded'));
    expect(t, contains('1 payment under verification'));
  });

  test('RefundRun counts progress and grows its total', () {
    var r = const RefundRun(total: 2);
    expect(r.progress, 0);
    r = r.next(ok: true).next(ok: false);
    expect((r.done, r.failed, r.handled, r.progress), (1, 1, 2, 1.0));
    r = r.next(ok: true);
    expect(r.total, 3);
    expect(const RefundRun(total: 0).progress, 1);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/venue_slot.dart';
import 'package:unievent_360/features/events/logic/event_form_logic.dart';

void main() {
  DateTime pkt(int d, int h, [int m = 0]) =>
      DateUtilsX.fromPkt(2026, 11, d, h, m);

  VenueSlot slot(String id, DateTime s, DateTime e, [String title = 'Talk']) =>
      VenueSlot(eventId: id, title: title, startAt: s, endAt: e);

  group('step 1 validators', () {
    test('title / description', () {
      expect(EventFormLogic.titleError('  '), 'Event title is required');
      expect(EventFormLogic.titleError('Hey'), contains('at least 5'));
      expect(EventFormLogic.titleError('x' * 81), contains('at most 80'));
      expect(EventFormLogic.titleError('AI Summit'), isNull);
      expect(EventFormLogic.descriptionError(''), 'Description is required');
      expect(EventFormLogic.descriptionError('d' * 501), contains('max 500'));
      expect(EventFormLogic.descriptionError('Fine'), isNull);
    });

    test('start may be scheduled immediately; past times are invalid', () {
      final now = pkt(10, 9);
      expect(EventFormLogic.startError(pkt(10, 9), now), isNull);
      expect(EventFormLogic.startError(pkt(10, 9, 1), now), isNull);
      expect(EventFormLogic.startError(pkt(10, 8, 59), now), isNotNull);
      expect(EventFormLogic.endError(pkt(11, 10), pkt(11, 10)), isNotNull);
      expect(EventFormLogic.endError(pkt(11, 10), pkt(14, 11)), contains('3'));
      expect(EventFormLogic.endError(pkt(11, 10), pkt(11, 13)), isNull);
    });

    test('default schedule = tomorrow 10–1 PKT; moving start keeps length', () {
      final (s, e) = EventFormLogic.defaultSchedule(pkt(10, 23, 30));
      expect(s, pkt(11, 10));
      expect(e, pkt(11, 13));
      expect(EventFormLogic.shiftedEnd(s, e, pkt(12, 9)), pkt(12, 12));
      expect(EventFormLogic.shiftedEnd(e, s, pkt(12, 9)), pkt(12, 10));
    });
  });

  test('other place: detection, name, distance from campus', () {
    final none = EventModel(
      id: 'e',
      title: 'T',
      startAt: pkt(11, 10),
      endAt: pkt(11, 13),
    );
    expect(EventFormLogic.isCustomVenue(none), isFalse);
    expect(
      EventFormLogic.isCustomVenue(none.copyWith(venueName: 'Hotel One')),
      isTrue,
    );
    expect(
      EventFormLogic.isCustomVenue(
        none.copyWith(venueId: 'v1', venueName: 'Main Auditorium'),
      ),
      isFalse,
    );
    expect(EventFormLogic.placeNameError(' '), 'Enter the venue name');
    expect(EventFormLogic.placeNameError('A'), contains('at least 2'));
    expect(EventFormLogic.placeNameError('x' * 81), contains('at most 80'));
    expect(EventFormLogic.placeNameError('Hotel One'), isNull);
    expect(EventFormLogic.campusDistanceLabel(0.4), contains('On or near'));
    expect(
      EventFormLogic.campusDistanceLabel(8.36),
      '8.4 km from the IUB Baghdad campus',
    );
  });

  group('anti-clash', () {
    final slots = [
      slot('a', pkt(11, 10), pkt(11, 12), 'Tech Talk'),
      slot('me', pkt(11, 13), pkt(11, 15)),
    ];

    test('overlap with another event clashes; touching or own does not', () {
      expect(
        EventFormLogic.findClash(
          slots,
          eventId: 'me',
          start: pkt(11, 11),
          end: pkt(11, 14),
        )?.eventId,
        'a',
      );
      expect(
        EventFormLogic.findClash(
          slots,
          eventId: 'me',
          start: pkt(11, 12),
          end: pkt(11, 16),
        ),
        isNull,
      );
    });

    test('merge removes the old slot, adds the new one, sorted', () {
      final merged = EventFormLogic.mergeSlots(
        slots,
        'me',
        slot('me', pkt(11, 8), pkt(11, 9)),
      );
      expect(merged.map((s) => s.eventId), ['me', 'a']);
      expect(EventFormLogic.mergeSlots(slots, 'me').length, 1);
    });

    test('message shows the day only when it differs', () {
      final s = slots.first;
      expect(
        EventFormLogic.clashMessage(s, pkt(11, 18)),
        startsWith('Clash with "Tech Talk" 10:00'),
      );
      expect(EventFormLogic.clashMessage(s, pkt(12, 10)), contains(', '));
    });
  });

  group('tickets', () {
    final all = {
      for (final id in EventFormLogic.tierIds)
        id: EventFormLogic.presetTier(
          id,
        ).copyWith(studentPrice: 500, outsiderPrice: 800, capacity: 100),
    };

    test('simple keeps only General; free zeroes prices', () {
      final simple = EventFormLogic.finalTiers(
        all: all,
        enabled: {...EventFormLogic.tierIds},
        mode: TicketMode.simple,
        isFree: true,
        outsiders: true,
      );
      expect(simple.keys, [EventFormLogic.general]);
      expect(simple.values.single.studentPrice, 0);
      final tiers = EventFormLogic.finalTiers(
        all: all,
        enabled: {EventFormLogic.vip, EventFormLogic.general},
        mode: TicketMode.tiers,
        isFree: false,
        outsiders: true,
      );
      expect(tiers.keys, [EventFormLogic.vip, EventFormLogic.general]);
      expect(tiers[EventFormLogic.vip]!.outsiderPrice, 800);
      final onePrice = EventFormLogic.finalTiers(
        all: all,
        enabled: {...EventFormLogic.tierIds},
        mode: TicketMode.simple,
        isFree: false,
        outsiders: false,
      );
      expect(onePrice.values.single.outsiderPrice, 500);
    });

    test('check: seats, venue capacity, price, warnings', () {
      final ok = EventFormLogic.checkTiers(
        tiers: {'general': all['general']!},
        isFree: false,
        venueCapacity: 500,
        level: EventLevel.department,
      );
      expect(ok.ok, isTrue);
      expect(ok.total, 100);

      final over = EventFormLogic.checkTiers(
        tiers: all,
        isFree: false,
        venueCapacity: 250,
        level: EventLevel.department,
      );
      expect(over.formError, contains('more than the venue capacity'));

      final bad = EventFormLogic.checkTiers(
        tiers: {
          'vip': all['vip']!.copyWith(capacity: 0),
          'general': all['general']!.copyWith(outsiderPrice: 100),
        },
        isFree: false,
        venueCapacity: 0,
        level: EventLevel.department,
      );
      expect(bad.errors['vip'], 'Add the number of seats');
      expect(
        bad.warnings.single,
        'General: other departments pay less than this department',
      );

      final noPrice = EventFormLogic.checkTiers(
        tiers: {
          'general': EventFormLogic.presetTier(
            'general',
          ).copyWith(capacity: 10),
        },
        isFree: false,
        venueCapacity: 0,
        level: EventLevel.department,
      );
      expect(noPrice.formError, contains('mark the event as free'));
      expect(
        EventFormLogic.checkTiers(
          tiers: {},
          isFree: true,
          venueCapacity: 0,
          level: EventLevel.department,
        ).formError,
        contains('at least one'),
      );
    });
  });

  test('speaker links', () {
    expect(EventFormLogic.speakerNameError(' A '), isNotNull);
    expect(EventFormLogic.normalizeUrl(''), isNull);
    expect(
      EventFormLogic.normalizeUrl('linkedin.com/in/x'),
      'https://linkedin.com/in/x',
    );
    expect(EventFormLogic.urlError('not a link'), 'Enter a valid link');
    expect(EventFormLogic.urlError('https://x.com/ahmer'), isNull);
  });

  test('draft progress, resume step and edit mode', () {
    expect(EventFormLogic.progress(2), 0.5);
    expect(EventFormLogic.progressLabel(1), '1 of 4 steps completed');
    expect(EventFormLogic.resumeStep(4), 3);
    final now = pkt(10, 9);
    EventModel e(EventStatus s, DateTime end) => EventModel(
      id: 'e',
      title: 'T',
      startAt: end.subtract(const Duration(hours: 2)),
      endAt: end,
      status: s,
    );
    expect(
      EventFormLogic.editMode(e(EventStatus.rejected, pkt(12, 9)), now),
      EventEditMode.full,
    );
    expect(
      EventFormLogic.editMode(e(EventStatus.approved, pkt(12, 9)), now),
      EventEditMode.minor,
    );
    expect(
      EventFormLogic.editMode(e(EventStatus.approved, pkt(9, 9)), now),
      EventEditMode.locked,
    );
    expect(
      EventFormLogic.editMode(e(EventStatus.cancelled, pkt(12, 9)), now),
      EventEditMode.locked,
    );
  });

  test('dashboard tabs map to queries', () {
    expect(OrganizerTab.active.orderField, 'endAt');
    expect(OrganizerTab.active.descending, isFalse);
    expect(OrganizerTab.pending.orderField, 'startAt');
    expect(OrganizerTab.rejected.descending, isTrue);
    expect(OrganizerTab.completed.descending, isTrue);
  });

  test('FAQ answers follow the settings', () {
    final e = EventModel(
      id: 'e',
      title: 'T',
      startAt: pkt(12, 10),
      endAt: pkt(12, 12),
      level: EventLevel.department,
      departmentCode: 'IT',
      allowOutsiders: false,
      isFree: true,
      bookingMode: BookingMode.physical,
    );
    final faq = EventFaq.of(e);
    expect(
      faq.any(
        (q) => q.$2.contains(
          'Only students of Department of Information Technology',
        ),
      ),
      isTrue,
    );
    expect(faq.any((q) => q.$2.contains('sold at the venue')), isTrue);
    expect(faq.any((q) => q.$1 == 'Can I get a refund?'), isFalse);
  });

  test('audience: university has no outsiders', () {
    EventModel ev(EventLevel level, {bool outsiders = true}) => EventModel(
      id: 'e',
      title: 'T',
      startAt: pkt(12, 10),
      endAt: pkt(12, 12),
      level: level,
      facultyCode: 'FOC',
      departmentCode: 'IT',
      allowOutsiders: outsiders,
    );
    final uni = ev(EventLevel.university);
    expect(EventFormLogic.outsidersOn(uni), isFalse);
    expect(EventFormLogic.priceLabels(EventLevel.university).$2, isNull);
    expect(EventFormLogic.audienceLine(uni), 'Open to all IUB students');
    expect(EventFaq.of(uni)[1].$2, startsWith('All IUB students'));
    expect(
      EventFormLogic.audienceLine(ev(EventLevel.faculty)),
      'Faculty of Computing + other faculties',
    );
    expect(
      EventFormLogic.audienceLine(ev(EventLevel.department, outsiders: false)),
      'Only Department of Information Technology',
    );
    expect(EventFormLogic.outsidersOn(ev(EventLevel.department)), isTrue);
  });
}

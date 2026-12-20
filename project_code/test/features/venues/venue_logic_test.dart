import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/features/venues/logic/venue_logic.dart';

import '../../helpers/venue_fakes.dart';

void main() {
  group('VenueLogic', () {
    test('cleanName / searchKey', () {
      expect(VenueLogic.cleanName('  Main   Hall '), 'Main Hall');
      expect(VenueLogic.searchKey(' Main  HALL'), 'main hall');
    });

    test('nameError', () {
      expect(VenueLogic.nameError('  '), 'Venue name is required');
      expect(VenueLogic.nameError('A'), 'At least 2 characters');
      expect(VenueLogic.nameError('x' * 61), 'At most 60 characters');
      expect(VenueLogic.nameError('Lab'), isNull);
    });

    test('capacityError + stepCapacity', () {
      expect(VenueLogic.capacityError(''), 'Capacity is required');
      expect(VenueLogic.capacityError('0'), 'Enter a number above 0');
      expect(VenueLogic.capacityError('20001'), startsWith('Max'));
      expect(VenueLogic.capacityError('250'), isNull);
      expect(VenueLogic.stepCapacity(null, 1), 1);
      expect(VenueLogic.stepCapacity(1, -1), 1);
      expect(VenueLogic.stepCapacity(19995, 10), 20000);
    });

    test('labels', () {
      expect(VenueLogic.campusLabel('Abbasia Campus'), 'IUB Abbasia Campus');
      expect(VenueLogic.seatsLabel(1), '1 seat');
      expect(VenueLogic.seatsLabel(1200), '1,200 seats');
      expect(VenueLogic.holdingTitle(2), '2 upcoming events use this venue');
    });

    test('status, matches, sorted, summary', () {
      final [hall, lab, old] = venueWorld;
      expect(VenueLogic.statusOf(hall), VenueStatus.active);
      expect(VenueLogic.statusOf(lab), VenueStatus.maintenance);
      expect(VenueLogic.statusOf(old), VenueStatus.inactive);

      expect(VenueLogic.matches(lab, query: 'backup lab'), isTrue);
      expect(VenueLogic.matches(lab, query: 'stage'), isFalse);
      expect(VenueLogic.matches(old, campus: 'Abbasia Campus'), isTrue);
      expect(VenueLogic.matches(old, status: VenueStatus.active), isFalse);

      expect(VenueLogic.sorted(venueWorld).map((v) => v.id), [
        'v2',
        'v1',
        'v3',
      ]);
      final s = VenueLogic.summary(venueWorld);
      expect((s.total, s.active, s.maintenance, s.inactive), (3, 1, 1, 1));
    });

    test('isDuplicate ignores itself and other campuses', () {
      final hall = venueWorld.first;
      expect(VenueLogic.isDuplicate([hall], campus: hall.campus), isTrue);
      expect(
        VenueLogic.isDuplicate([hall], campus: hall.campus, exceptId: 'v1'),
        isFalse,
      );
      expect(VenueLogic.isDuplicate([hall], campus: 'Abbasia Campus'), isFalse);
    });

    test('holdingEvents: holding statuses, not over, soonest first', () {
      final now = DateTime(2026, 10, 19, 12);
      EventModel e(String id, int day, EventStatus s, {int hours = 3}) =>
          EventModel(
            id: id,
            title: id,
            startAt: DateTime(2026, 10, day, 10),
            endAt: DateTime(2026, 10, day, 10 + hours),
            status: s,
          );
      final list = VenueLogic.holdingEvents([
        e('later', 25, EventStatus.approved),
        e('soon', 20, EventStatus.pending),
        e('over', 19, EventStatus.approved, hours: 1),
        e('running', 19, EventStatus.approved),
        e('cancelled', 21, EventStatus.cancelled),
      ], now);
      expect(list.map((x) => x.id), ['running', 'soon', 'later']);
    });

    test('changes lists only edited fields; losesBooking', () {
      final hall = venueWorld.first;
      final edited = hall.copyWith(
        capacity: 450,
        facilities: const ['Wi-Fi', 'AC', 'Stage'],
      );
      expect(VenueLogic.changes(hall, edited).keys, ['capacity', 'facilities']);
      expect(VenueLogic.changes(hall, hall), isEmpty);
      expect(
        VenueLogic.losesBooking(hall, hall.copyWith(isActive: false)),
        isTrue,
      );
      expect(VenueLogic.losesBooking(null, hall), isFalse);
    });

    test('seed: 6 valid, unique venues on the main campus', () {
      final list = VenueLogic.seed('ad');
      expect(list, hasLength(6));
      expect(list.map((v) => v.searchName).toSet(), hasLength(6));
      for (final v in list) {
        expect(VenueLogic.nameError(v.name), isNull);
        expect(VenueCatalog.types, contains(v.type));
        expect(v.facilities.every(VenueCatalog.facilities.contains), isTrue);
        expect(v.hasLocation, isTrue);
        expect(v.createdBy, 'ad');
      }
    });
  });
}

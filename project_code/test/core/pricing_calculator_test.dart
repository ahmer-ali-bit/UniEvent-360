import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/utils/pricing_calculator.dart';
import 'package:unievent_360/data/models/models.dart';

void main() {
  final now = DateTime.utc(2026, 10, 1);
  final event = EventModel(
    id: 'e1',
    title: 'Tech Fest',
    startAt: now.add(const Duration(days: 3)),
    endAt: now.add(const Duration(days: 3, hours: 4)),
    level: EventLevel.department,
    departmentCode: 'IT',
    facultyCode: 'FOC',
    status: EventStatus.approved,
  );
  const student = UserModel(
    uid: 'u1',
    name: 'Ahmer Ali',
    email: 'a@iub.edu.pk',
    rollNumber: 'S23BINFT1M01017',
    departmentCode: 'IT',
    facultyCode: 'FOC',
  );
  const otherDept = UserModel(
    uid: 'u2',
    name: 'Sara',
    email: 's@iub.edu.pk',
    rollNumber: 'S23BSCS1M00001',
    departmentCode: 'CS',
    facultyCode: 'FOC',
  );
  const staff = UserModel(uid: 's', name: 'Staff', email: 'st@gmail.com');

  group('resolvePricingType', () {
    test('department event', () {
      expect(
        PricingCalculator.resolvePricingType(student, event),
        PricingType.student,
      );
      expect(
        PricingCalculator.resolvePricingType(otherDept, event),
        PricingType.outsider,
      );
      expect(
        PricingCalculator.resolvePricingType(staff, event),
        PricingType.outsider,
      );
      expect(
        PricingCalculator.resolvePricingType(null, event),
        PricingType.outsider,
      );
    });
    test('faculty event: same faculty is insider', () {
      final e = EventModel(
        id: 'e',
        title: 't',
        startAt: event.startAt,
        endAt: event.endAt,
        level: EventLevel.faculty,
        facultyCode: 'FOC',
      );
      expect(
        PricingCalculator.resolvePricingType(otherDept, e),
        PricingType.student,
      );
    });
    test('university event: no outsiders, one price', () {
      final e = EventModel(
        id: 'e',
        title: 't',
        startAt: event.startAt,
        endAt: event.endAt,
      );
      expect(
        PricingCalculator.resolvePricingType(otherDept, e),
        PricingType.student,
      );
      expect(
        PricingCalculator.resolvePricingType(staff, e),
        PricingType.student,
      );
    });
  });

  group('canBook', () {
    test('ok for approved future event', () {
      expect(PricingCalculator.canBook(student, event, now: now), (true, null));
    });
    test('only IUB students can book', () {
      expect(PricingCalculator.canBook(staff, event, now: now), (
        false,
        'Only IUB students can book tickets.',
      ));
      expect(PricingCalculator.canBook(null, event, now: now).$1, isFalse);
    });
    test(
      'blocked when not approved, started, venue-only, suspended or outsiders not allowed',
      () {
        EventModel copy({
          EventStatus? status,
          DateTime? start,
          BookingMode? mode,
          bool outsiders = true,
        }) => EventModel(
          id: 'e',
          title: 't',
          startAt: start ?? event.startAt,
          endAt: event.endAt,
          level: EventLevel.department,
          departmentCode: 'IT',
          status: status ?? EventStatus.approved,
          bookingMode: mode ?? BookingMode.both,
          allowOutsiders: outsiders,
        );
        expect(
          PricingCalculator.canBook(
            student,
            copy(status: EventStatus.pending),
            now: now,
          ).$1,
          isFalse,
        );
        expect(
          PricingCalculator.canBook(student, copy(start: now), now: now).$1,
          isFalse,
        );
        expect(
          PricingCalculator.canBook(
            student,
            copy(mode: BookingMode.physical),
            now: now,
          ).$1,
          isFalse,
        );
        const suspended = UserModel(
          uid: 'x',
          name: 'X',
          email: 'x@x.com',
          isActive: false,
        );
        expect(
          PricingCalculator.canBook(suspended, copy(), now: now).$1,
          isFalse,
        );
        final (ok, reason) = PricingCalculator.canBook(
          otherDept,
          copy(outsiders: false),
          now: now,
        );
        expect(ok, isFalse);
        expect(reason, contains('department'));
      },
    );
  });

  group('money', () {
    const tier = TicketTier(
      id: 't1',
      name: 'Regular',
      studentPrice: 300,
      outsiderPrice: 500,
    );

    test('unit price by type and free events', () {
      expect(PricingCalculator.unitPrice(tier, PricingType.student), 300);
      expect(PricingCalculator.unitPrice(tier, PricingType.outsider), 500);
      expect(
        PricingCalculator.unitPrice(
          tier,
          PricingType.outsider,
          eventIsFree: true,
        ),
        0,
      );
    });

    test('total = unit price x quantity, never negative', () {
      expect(PricingCalculator.total(unitPrice: 300, quantity: 3), 900);
      expect(PricingCalculator.total(unitPrice: 0, quantity: 2), 0);
      expect(PricingCalculator.total(unitPrice: 100, quantity: -1), 0);
    });
  });
}

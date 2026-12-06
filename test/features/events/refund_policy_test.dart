import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/features/events/logic/refund_policy.dart';

import '../../helpers/booking_fakes.dart';

void main() {
  group('RefundPolicy', () {
    test('window text', () {
      expect(RefundPolicy.window(1), '1 hour');
      expect(RefundPolicy.window(6), '6 hours');
      expect(RefundPolicy.window(24), '1 day');
      expect(RefundPolicy.window(72), '3 days');
      expect(RefundPolicy.cutoffOptions, contains(24));
    });

    test('closes the cutoff before the start', () {
      final e = bookableEvent().copyWith(
        refundAllowed: true,
        refundCutoffHours: 48,
      );
      expect(
        RefundPolicy.closesAt(e),
        e.startAt.subtract(const Duration(hours: 48)),
      );
      expect(RefundPolicy.summary(e), contains('until 2 days before'));
    });

    test('non-refundable, free and the organizer note', () {
      final off = bookableEvent().copyWith(
        refundAllowed: false,
        refundNote: 'Ignored',
      );
      expect(RefundPolicy.summary(off), contains('non-refundable'));
      expect(RefundPolicy.note(off), isNull);
      final on = off.copyWith(refundAllowed: true, refundNote: '  Bring ID  ');
      expect(RefundPolicy.note(on), 'Bring ID');
      final free = bookableEvent(free: true);
      expect(RefundPolicy.summary(free), isNull);
      expect(RefundPolicy.note(free), isNull);
    });
  });
}

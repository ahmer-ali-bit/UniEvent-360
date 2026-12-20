import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/services/payment_gateway.dart';
import 'package:unievent_360/data/services/qr_crypto_service.dart';
import 'package:unievent_360/features/booking/logic/booking_logic.dart';

import '../../helpers/booking_fakes.dart';
import '../../helpers/discovery_fakes.dart';

void main() {
  group('BookingLogic', () {
    test('ids and the TID lock key', () {
      expect(BookingLogic.bookingId('ai', 'stu'), 'ai_stu');
      expect(BookingLogic.ticketId('o1', 2), 'o1_2');
      expect(
        BookingLogic.paymentRefKey(PaymentMethod.easypaisa, 'AB12CD'),
        'easypaisa_AB12CD',
      );
    });

    test('hold minutes and max quantity are clamped', () {
      expect(BookingLogic.holdMinutes(1), 5);
      expect(BookingLogic.holdMinutes(10), 10);
      expect(BookingLogic.holdMinutes(90), 30);
      expect(BookingLogic.maxQuantity(3), 1);
      expect(BookingLogic.maxQuantity(1), 1);
      expect(BookingLogic.maxQuantity(0), 0);
    });

    test('ticket holder facts come from the roll number (#4 / #5)', () {
      final h = BookingLogic.holder(paidBooking());
      expect(h.name, 'Ahmer Ali');
      expect(h.roll, 'S23BINFT1M01017');
      expect(h.department, 'Department of Information Technology');
      expect(h.batch, 'Spring 2023');
      expect(h.email, 's23binft1m01017@iub.edu.pk');
      final guest = BookingLogic.holder(paidBooking(holderRoll: 'GUEST-1'));
      expect(guest.roll, 'GUEST-1');
      expect((guest.department, guest.batch, guest.email), (null, null, null));
    });

    test('only students may reserve', () {
      final e = bookableEvent();
      expect(BookingLogic.canReserve(student(), e, now: discoNow).$1, isTrue);
      final organizer = student().copyWith(role: UserRole.organizer);
      final (ok, why) = BookingLogic.canReserve(organizer, e, now: discoNow);
      expect(ok, isFalse);
      expect(why, contains('student'));
    });

    test('quote: own department = student price; other = outsider', () {
      final e = bookableEvent();
      final tier = e.tiers['general']!;
      final mine = BookingLogic.quote(student(), e, tier, 2);
      expect(mine.type, PricingType.student);
      expect(mine.total, 1000);
      final other = BookingLogic.quote(student(dept: 'CS'), e, tier, 2);
      expect(other.type, PricingType.outsider);
      expect(other.total, 1600);
      final free = bookableEvent(free: true);
      expect(
        BookingLogic.quote(student(), free, free.tiers['general']!, 1).isFree,
        isTrue,
      );
    });

    test('stage follows the booking', () {
      final later = discoNow.add(const Duration(minutes: 11));
      expect(BookingLogic.stage(paidBooking(), discoNow), PaymentStage.holding);
      expect(BookingLogic.stage(paidBooking(), later), PaymentStage.expired);
      expect(
        BookingLogic.stage(paidBooking(status: BookingStatus.pending), later),
        PaymentStage.verifying,
      );
      expect(
        BookingLogic.stage(paidBooking(status: BookingStatus.rejected), later),
        PaymentStage.rejected,
      );
      expect(
        BookingLogic.stage(paidBooking(status: BookingStatus.refunded), later),
        PaymentStage.cancelled,
      );
    });

    test('calendar link, share text and reason clamp', () {
      final url = BookingLogic.googleCalendarUrl(
        title: 'AI',
        start: DateTime.utc(2026, 11, 5, 10),
        end: DateTime.utc(2026, 11, 5, 13),
        location: 'Auditorium',
        details: 'x',
      );
      expect(url.host, 'calendar.google.com');
      expect(url.queryParameters['dates'], '20261105T100000Z/20261105T130000Z');
      expect(
        BookingLogic.shareText(paidBooking()),
        contains('AI for Tomorrow'),
      );
      expect(BookingLogic.clampReason('  ok reason  '), 'ok reason');
      expect(BookingLogic.clampReason('y' * 300).length, 200);
    });
  });

  group('PaymentValidators', () {
    test('wallet / name / account', () {
      expect(PaymentValidators.wallet('0300-1234567'), isNull);
      expect(PaymentValidators.wallet('0400 1234567'), isNotNull);
      expect(PaymentValidators.name('Al'), isNotNull);
      expect(PaymentValidators.name('Ali Khan'), isNull);
      expect(PaymentValidators.account('123'), isNotNull);
      expect(PaymentValidators.account('PK36 SCBL 0000'), isNull);
    });

    test('card: Luhn, expiry (valid through its month), CVV', () {
      expect(PaymentValidators.card('4242 4242 4242 4242'), isNull);
      expect(PaymentValidators.card('4242 4242 4242 4241'), isNotNull);
      final now = DateTime(2026, 10, 22);
      expect(PaymentValidators.expiry('10/26', now: now), isNull);
      expect(PaymentValidators.expiry('09/26', now: now), 'Card expired');
      expect(PaymentValidators.expiry('13/27', now: now), 'Invalid month');
      expect(PaymentValidators.expiry('1227', now: now), 'MM/YY');
      expect(PaymentValidators.cvv('12'), isNotNull);
      expect(PaymentValidators.cvv('123'), isNull);
    });

    test('TID, IBAN and PIN', () {
      expect(PaymentValidators.normalizeReference(' ab-12 cd34 '), 'AB12CD34');
      expect(PaymentValidators.reference('ab12'), isNotNull);
      expect(PaymentValidators.reference('8f3k2l9q1z'), isNull);
      expect(PaymentValidators.iban('pk36 scbl 0000 0011 2345 6702'), isNull);
      expect(PaymentValidators.iban('PK36SCBL000'), isNotNull);
      expect(PaymentValidators.pin('1234', 4), isNull);
      expect(PaymentValidators.pin('12345', 4), isNotNull);
    });
  });

  group('SandboxPaymentGateway', () {
    const gateway = SandboxPaymentGateway(delay: Duration.zero);
    PaymentRequest req(String account) => PaymentRequest(
      bookingId: 'b',
      amount: 1000,
      method: PaymentMethod.jazzcash,
      account: account,
    );

    test('test numbers decide the outcome', () async {
      expect((await gateway.pay(req('03001234567'))).success, isTrue);
      expect(
        (await gateway.pay(req('03001230000'))).failure,
        PaymentFailure.insufficientBalance,
      );
      expect(
        (await gateway.pay(req('4242 4242 4242 1111'))).failure,
        PaymentFailure.timeout,
      );
      expect(
        PaymentFailure.fromCode('INSUFFICIENT_BALANCE'),
        PaymentFailure.insufficientBalance,
      );
      expect(PaymentFailure.fromCode('nope'), isNull);
    });
  });

  group('QrCryptoService', () {
    final qr = QrCryptoService(
      aesKey: '0123456789abcdef0123456789abcdef',
      hmacKey: 'hmac-secret',
    );

    test('round trip with a fresh IV each time', () {
      final a = qr.encode('o1_1', 'ai');
      final b = qr.encode('o1_1', 'ai');
      expect(a, startsWith(QrCryptoService.prefix));
      expect(a, isNot(b));
      final r = qr.decode(a);
      expect(r.isOk, isTrue);
      expect(r.payload?.ticketId, 'o1_1');
      expect(r.payload?.eventId, 'ai');
    });

    test('edited, foreign or junk codes fail', () {
      final code = qr.encode('o1_1', 'ai');
      // Flip one character to something it definitely is not. Hard-coding 'A'
      // made this flaky: base64 padding/random bytes produce 'A' often enough
      // that the "edit" was sometimes a no-op and the code still verified.
      const at = 10;
      final replacement = code[at] == 'A' ? 'B' : 'A';
      final tampered = '${code.substring(0, at)}$replacement'
          '${code.substring(at + 1)}';
      expect(tampered, isNot(code));
      expect(qr.decode(tampered).isOk, isFalse);
      final other = QrCryptoService(
        aesKey: 'ffffffffffffffffffffffffffffffff',
        hmacKey: 'other',
      );
      expect(other.decode(code).status, QrStatus.badSignature);
      expect(qr.decode('hello').status, QrStatus.invalidFormat);
    });
  });
}

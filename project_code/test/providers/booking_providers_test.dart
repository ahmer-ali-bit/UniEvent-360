import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/app_settings.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/repositories/booking_repository.dart';
import 'package:unievent_360/data/repositories/payout_repository.dart';
import 'package:unievent_360/data/services/payment_gateway.dart';
import 'package:unievent_360/data/services/qr_crypto_service.dart';
import 'package:unievent_360/features/booking/logic/booking_logic.dart';
import 'package:unievent_360/providers/booking_flow_provider.dart';
import 'package:unievent_360/providers/booking_view_provider.dart';
import 'package:unievent_360/providers/payment_provider.dart';
import 'package:unievent_360/providers/payment_verification_provider.dart';
import 'package:unievent_360/providers/payout_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/event_details_fakes.dart';
import '../helpers/notification_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late BookingRepository bookings;
  late PayoutRepository payouts;
  late FakeEventDetailsRepository details;
  late FakeAuth auth;
  var settings = const AppSettings();

  FakeAuth signedIn(UserModel u) => FakeAuth()..signIn(u);

  Future<void> seedPayout() => payouts.save(payoutAll);

  setUp(() async {
    settings = const AppSettings();
    db = await seedBookingDb();
    bookings = BookingRepository(
      firestore: db,
      cloudinary: FakeCloudinary(),
      clock: () => discoNow,
    );
    payouts = PayoutRepository(firestore: db);
    details = FakeEventDetailsRepository()
      ..event(bookableEvent())
      ..inventory({'general': seats('general'), 'vip': seats('vip')})
      ..booking(null);
    auth = signedIn(student());
  });

  BookingFlowProvider flow({FakeAuth? as}) => BookingFlowProvider(
    eventId: 'ai',
    auth: as ?? auth,
    details: details,
    bookings: bookings,
    payouts: payouts,
    settings: () => settings,
    clock: () => discoNow,
  )..start();

  group('BookingFlowProvider', () {
    test('picks the first tier, quotes and reserves', () async {
      final p = flow();
      await pumpEventQueue();
      expect(p.selected?.tier.id, 'general');
      expect(p.maxQuantity, 1);
      expect(p.quote?.total, 500);
      expect(p.canProceed, isTrue);
      final r = await p.proceed();
      expect(r, ('ai_stu', false));
      final saved = await db.doc(FirestorePaths.booking('ai_stu')).get();
      expect(saved.data()?['quantity'], 1);
      p.dispose();
    });

    test('changing tier re-quotes one ticket', () async {
      final p = flow();
      await pumpEventQueue();
      p.selectTier('vip');
      expect(p.selected?.tier.id, 'vip');
      expect(p.quote?.total, 1500);
      p.dispose();
    });

    test('non-students are blocked', () async {
      final p = flow(
        as: signedIn(student().copyWith(role: UserRole.organizer)),
      );
      await pumpEventQueue();
      expect(p.blocker, contains('student'));
      expect(p.canProceed, isFalse);
      p.dispose();
    });

    test('live mode needs the organizer payout accounts', () async {
      settings = const AppSettings(paymentMode: PaymentMode.live);
      final p = flow();
      await pumpEventQueue();
      expect(p.blocker, contains('payment accounts'));
      p.dispose();
      await seedPayout();
      final ok = flow();
      await pumpEventQueue();
      expect(ok.blocker, isNull);
      expect(ok.canProceed, isTrue);
      ok.dispose();
    });

    test('a running hold blocks, an expired one does not', () async {
      details.booking(paidBooking());
      final p = flow();
      await pumpEventQueue();
      expect(p.hasActiveBooking, isTrue);
      expect(p.canProceed, isFalse);
      details.booking(
        paidBooking(
          reservedUntil: discoNow.subtract(const Duration(minutes: 1)),
        ),
      );
      await pumpEventQueue();
      expect(p.hasActiveBooking, isFalse);
      expect(p.canProceed, isTrue);
      p.dispose();
    });

    test('free tickets are confirmed straight away', () async {
      db = await seedBookingDb(event: bookableEvent(free: true));
      bookings = BookingRepository(firestore: db, clock: () => discoNow);
      details.event(bookableEvent(free: true));
      final p = flow();
      await pumpEventQueue();
      expect(p.quote?.isFree, isTrue);
      expect(await p.proceed(), ('ai_stu', true));
      final saved = await db.doc(FirestorePaths.booking('ai_stu')).get();
      expect(saved.data()?['status'], 'confirmed');
      p.dispose();
    });
  });

  group('PaymentProvider', () {
    Future<PaymentProvider> pay({PaymentGateway? gateway}) async {
      await bookings.reserve(
        event: bookableEvent(),
        user: student(),
        tierId: 'general',
        quantity: 1,
      );
      final p = PaymentProvider(
        bookingId: 'ai_stu',
        bookings: bookings,
        details: details,
        payouts: payouts,
        settings: () => settings,
        gateway: gateway ?? InstantGateway(),
        clock: () => discoNow,
      )..start();
      await pumpEventQueue();
      return p;
    }

    test('sandbox success confirms the booking', () async {
      final p = await pay();
      expect(p.stage, PaymentStage.holding);
      expect(p.methods, BookingLogic.sandboxMethods);
      expect(p.method, PaymentMethod.jazzcash);
      final r = await p.paySandbox('03001234567');
      expect(r?.success, isTrue);
      await pumpEventQueue();
      expect(p.stage, PaymentStage.confirmed);
      expect(p.unconfirmed, isNull);
      p.dispose();
    });

    test('a failed test payment keeps the hold', () async {
      final p = await pay(
        gateway: InstantGateway(failure: PaymentFailure.insufficientBalance),
      );
      final r = await p.paySandbox('03001230000');
      expect(r?.failure, PaymentFailure.insufficientBalance);
      await pumpEventQueue();
      expect(p.stage, PaymentStage.holding);
      p.dispose();
    });

    test('live: payout methods + proof → under review', () async {
      settings = const AppSettings(paymentMode: PaymentMode.live);
      await seedPayout();
      final p = await pay();
      await pumpEventQueue();
      expect(p.isLive, isTrue);
      expect(p.methods, [PaymentMethod.jazzcash, PaymentMethod.bank]);
      p.selectMethod(PaymentMethod.bank);
      await p.submitProof(
        payerName: 'Ahmer Ali',
        payerAccount: 'PK36SCBL0000001123456702',
        reference: 'IBFT998877',
        receipt: XFile('r.jpg'),
      );
      await pumpEventQueue();
      expect(p.stage, PaymentStage.verifying);
      expect(p.booking?.paymentMethod, PaymentMethod.bank);
      p.dispose();
    });

    test('cancel releases the hold', () async {
      final p = await pay();
      await p.cancel();
      await pumpEventQueue();
      expect(p.stage, PaymentStage.cancelled);
      p.dispose();
    });
  });

  group('Organizer side', () {
    Future<void> pendingProof() async {
      await bookings.reserve(
        event: bookableEvent(),
        user: student(),
        tierId: 'general',
        quantity: 1,
      );
      await bookings.submitProof(
        bookingId: 'ai_stu',
        method: PaymentMethod.jazzcash,
        payerName: 'Ahmer Ali',
        payerAccount: '03001234567',
        reference: 'TID55555',
        receipt: XFile('r.jpg'),
      );
    }

    final organizer = student(uid: 'org').copyWith(role: UserRole.organizer);

    test('verification queue → approve → history', () async {
      await pendingProof();
      final q = PaymentVerificationProvider(
        auth: signedIn(organizer),
        bookings: bookings,
        payouts: payouts,
      )..start();
      await pumpEventQueue();
      expect(q.queue.single.id, 'ai_stu');
      expect(q.payoutLoaded, isTrue);
      expect(q.payout, isNull);
      await q.approve(q.queue.single);
      await pumpEventQueue();
      expect(q.queue, isEmpty);
      await q.loadHistory(refresh: true);
      expect(q.history.single.isConfirmed, isTrue);
      q.dispose();
    });

    test('reject from the queue', () async {
      await pendingProof();
      final q = PaymentVerificationProvider(
        auth: signedIn(organizer),
        bookings: bookings,
        payouts: payouts,
      )..start();
      await pumpEventQueue();
      await q.reject(q.queue.single, 'No money received');
      await pumpEventQueue();
      expect(q.queue, isEmpty);
      final saved = await db.doc(FirestorePaths.booking('ai_stu')).get();
      expect(saved.data()?['rejectionReason'], 'No money received');
      q.dispose();
    });

    test('payout accounts load and save', () async {
      final p = PayoutProvider(auth: signedIn(organizer), repository: payouts);
      await p.load();
      expect(p.loaded, isTrue);
      expect(p.accounts, isNull);
      await p.save(jazzcash: payoutAll.jazzcash);
      expect(p.accounts?.methods, [PaymentMethod.jazzcash]);
      expect((await payouts.fetch('org'))?.jazzcash, payoutAll.jazzcash);
      p.dispose();
    });
  });

  test('BookingViewProvider: tickets + QR, also by ticket id', () async {
    await bookings.reserve(
      event: bookableEvent(),
      user: student(),
      tierId: 'general',
      quantity: 1,
    );
    final b = await bookings.confirmSandbox(
      'ai_stu',
      method: PaymentMethod.card,
      transactionId: 'TXN_1',
    );
    final qr = QrCryptoService(
      aesKey: '0123456789abcdef0123456789abcdef',
      hmacKey: 'k',
    );
    final v = BookingViewProvider(
      bookings: bookings,
      details: details,
      ticketId: BookingLogic.ticketId(b.orderId, 1),
      qr: qr,
    );
    await v.start();
    await pumpEventQueue();
    expect(v.booking?.isConfirmed, isTrue);
    expect(v.ticketsReady, isTrue);
    expect(v.tickets.map((t) => t.seat), [1]);
    final code = v.qrFor(v.tickets.first)!;
    expect(qr.decode(code).payload?.ticketId, v.tickets.first.ticketId);
    expect(v.qrFor(v.tickets.first), code);
    v.dispose();
  });
}

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/payment_models.dart';
import 'package:unievent_360/data/repositories/booking_repository.dart';
import 'package:unievent_360/data/repositories/payout_repository.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late BookingRepository repo;
  late FakeCloudinary cloud;
  late DateTime now;

  Future<Map<String, dynamic>> doc(String path) async =>
      (await db.doc(path).get()).data() ?? const {};

  Future<int> sold([String tier = 'general']) async =>
      ((await doc(FirestorePaths.inventoryTier('ai', tier)))['sold'] as num)
          .toInt();

  Future<String> reserve({int quantity = 1, String uid = 'stu'}) =>
      repo.reserve(
        event: bookableEvent(),
        user: student(uid: uid),
        tierId: 'general',
        quantity: quantity,
      );

  Future<void> submit({String tid = 'tid-12345'}) => repo.submitProof(
    bookingId: 'ai_stu',
    method: PaymentMethod.jazzcash,
    payerName: 'Ahmer Ali',
    payerAccount: '0300 1234567',
    reference: tid,
    receipt: XFile('receipt.jpg'),
  );

  setUp(() async {
    db = await seedBookingDb();
    cloud = FakeCloudinary();
    now = discoNow;
    repo = BookingRepository(
      firestore: db,
      cloudinary: cloud,
      clock: () => now,
    );
  });

  group('reserve', () {
    test('holds seats: booking + hold + inventory', () async {
      final id = await reserve();
      expect(id, 'ai_stu');
      final b = BookingModel.fromMap(await doc(FirestorePaths.booking(id)), id);
      expect(b.status, BookingStatus.reserved);
      expect(b.total, 500);
      expect(b.organizerId, 'org');
      expect(b.holderRoll, 'S23BINFT1M01017');
      expect(
        b.reservedUntil!.isAtSameMomentAs(
          discoNow.add(const Duration(minutes: 10)),
        ),
        isTrue,
      );
      final hold = await doc(FirestorePaths.hold('ai', 'stu'));
      expect(hold['quantity'], 1);
      expect(hold['verifying'], false);
      expect(await sold(), 1);
    });

    test('a second reserve while holding is refused', () async {
      await reserve();
      await expectLater(
        reserve(),
        throwsA(
          isA<AppException>().having((e) => e.message, 'm', contains('hold')),
        ),
      );
      expect(await sold(), 1);
    });

    test('more than one ticket per student is refused', () async {
      await expectLater(reserve(quantity: 2), throwsA(isA<AppException>()));
      expect(await sold(), 0);
    });

    test('sold out tier is refused', () async {
      db = await seedBookingDb(sold: {'general': 100});
      repo = BookingRepository(firestore: db, clock: () => now);
      await expectLater(
        reserve(quantity: 1),
        throwsA(
          isA<AppException>().having((e) => e.message, 'm', contains('sold')),
        ),
      );
    });

    test('an expired hold is freed, then booking again works', () async {
      await reserve();
      now = now.add(const Duration(minutes: 11));
      await reserve(quantity: 1);
      expect(await sold(), 1);
      final hold = await doc(FirestorePaths.hold('ai', 'stu'));
      expect(hold['quantity'], 1);
    });
  });

  group('sandbox confirm', () {
    test('confirms, issues the ticket and counts', () async {
      await reserve();
      final b = await repo.confirmSandbox(
        'ai_stu',
        method: PaymentMethod.jazzcash,
        transactionId: 'TXN_1',
      );
      expect(b.isConfirmed, isTrue);
      final saved = await doc(FirestorePaths.booking('ai_stu'));
      expect(saved['status'], 'confirmed');
      expect(saved['paymentMode'], 'sandbox');
      expect(saved['transactionId'], 'TXN_1');
      expect(
        (await db.doc(FirestorePaths.hold('ai', 'stu')).get()).exists,
        isFalse,
      );
      final tickets = await db
          .collection(FirestorePaths.tickets)
          .where('bookingId', isEqualTo: 'ai_stu')
          .get();
      expect(tickets.docs.map((d) => d.data()['seat']).toSet(), {1});
      final event = await doc(FirestorePaths.event('ai'));
      expect((event['counters'] as Map)['bookings'], 57);
      final notes = await db.collection('notifications').get();
      expect(notes.docs, hasLength(1));
    });

    test('again is a no-op (idempotent)', () async {
      await reserve();
      await repo.confirmSandbox(
        'ai_stu',
        method: PaymentMethod.card,
        transactionId: 'TXN_1',
      );
      await repo.confirmSandbox(
        'ai_stu',
        method: PaymentMethod.card,
        transactionId: 'TXN_1',
      );
      final tickets = await db.collection(FirestorePaths.tickets).get();
      expect(tickets.docs, hasLength(1));
    });

    test('after the hold ran out → expired error', () async {
      await reserve();
      now = now.add(const Duration(minutes: 10));
      await expectLater(
        repo.confirmSandbox(
          'ai_stu',
          method: PaymentMethod.card,
          transactionId: 'TXN_1',
        ),
        throwsA(isA<AppException>().having((e) => e.code, 'code', 'expired')),
      );
    });

    test('free event confirms offline without a gateway', () async {
      db = await seedBookingDb(event: bookableEvent(free: true));
      repo = BookingRepository(firestore: db, clock: () => now);
      await reserve(quantity: 1);
      await expectLater(
        repo.confirmSandbox(
          'ai_stu',
          method: PaymentMethod.card,
          transactionId: 'X',
        ),
        throwsA(isA<AppException>()),
      );
      await repo.confirmFree('ai_stu');
      final saved = await doc(FirestorePaths.booking('ai_stu'));
      expect(saved['status'], 'confirmed');
      expect(saved['paymentMode'], 'offline');
      expect(saved['total'], 0);
    });
  });

  group('cancel / expire', () {
    test('cancel gives the seats back', () async {
      await reserve();
      await repo.cancel('ai_stu');
      expect(
        (await doc(FirestorePaths.booking('ai_stu')))['status'],
        'cancelled',
      );
      expect(await sold(), 0);
      expect(
        (await db.doc(FirestorePaths.hold('ai', 'stu')).get()).exists,
        isFalse,
      );
    });

    test('expire waits for the timer', () async {
      await reserve();
      await repo.expire('ai_stu');
      expect(
        (await doc(FirestorePaths.booking('ai_stu')))['status'],
        'reserved',
      );
      now = now.add(const Duration(minutes: 10));
      await repo.expire('ai_stu');
      expect(
        (await doc(FirestorePaths.booking('ai_stu')))['status'],
        'expired',
      );
      expect(await sold(), 0);
    });
  });

  group('live: proof → approve / reject', () {
    test('proof makes it pending, locks the TID and keeps seats', () async {
      await reserve();
      await submit();
      final saved = await doc(FirestorePaths.booking('ai_stu'));
      expect(saved['status'], 'pending');
      expect(saved['paymentMode'], 'live');
      final pay = saved['payment'] as Map;
      expect(pay['reference'], 'TID12345');
      expect(pay['payerAccount'], '03001234567');
      expect(pay['proofUrl'], contains('payments'));
      final hold = await doc(FirestorePaths.hold('ai', 'stu'));
      expect(hold['verifying'], isTrue);
      expect(
        (await db.doc(FirestorePaths.paymentRef('jazzcash_TID12345')).get())
            .exists,
        isTrue,
      );
      expect(await sold(), 1);
      expect(cloud.uploads, 1);
    });

    test('the same TID cannot be used twice', () async {
      await reserve();
      await submit();
      now = now.add(const Duration(minutes: 1));
      await reserve(uid: 'other');
      await expectLater(
        repo.submitProof(
          bookingId: 'ai_other',
          method: PaymentMethod.jazzcash,
          payerName: 'Someone',
          payerAccount: '03007654321',
          reference: 'TID12345',
          receipt: XFile('r.jpg'),
        ),
        throwsA(
          isA<AppException>().having((e) => e.message, 'm', contains('used')),
        ),
      );
      expect(cloud.uploads, 1);
    });

    test('verification queue lists pending proofs of the organizer', () async {
      await reserve();
      await submit();
      final queue = await repo.watchVerificationQueue('org').first;
      expect(queue.map((b) => b.id), ['ai_stu']);
      expect(await repo.watchVerificationQueue('x').first, isEmpty);
    });

    test('approve → confirmed with tickets and verifier', () async {
      await reserve();
      await submit();
      await repo.approve('ai_stu', verifierId: 'org');
      final saved = await doc(FirestorePaths.booking('ai_stu'));
      expect(saved['status'], 'confirmed');
      expect(saved['verifiedBy'], 'org');
      final tickets = await db.collection(FirestorePaths.tickets).get();
      expect(tickets.docs, hasLength(1));
      final page = await repo.fetchVerified('org');
      expect(page.items.single.isConfirmed, isTrue);
    });

    test('reject → seats back + reason (max 200)', () async {
      await reserve();
      await submit();
      await repo.reject('ai_stu', verifierId: 'org', reason: 'x' * 260);
      final saved = await doc(FirestorePaths.booking('ai_stu'));
      expect(saved['status'], 'rejected');
      expect((saved['rejectionReason'] as String).length, 200);
      expect(await sold(), 0);
      await expectLater(
        repo.approve('ai_stu', verifierId: 'org'),
        throwsA(isA<AppException>()),
      );
    });
  });

  test('payout accounts round trip', () async {
    final payouts = PayoutRepository(firestore: db);
    expect(await payouts.fetch('org'), isNull);
    await payouts.save(payoutAll);
    final back = await payouts.fetch('org');
    expect(back?.methods, [PaymentMethod.jazzcash, PaymentMethod.bank]);
    expect(back?.receiver(PaymentMethod.bank)?.$2, payoutAll.bank!.iban);
    expect(back, isA<PayoutAccounts>());
  });
}

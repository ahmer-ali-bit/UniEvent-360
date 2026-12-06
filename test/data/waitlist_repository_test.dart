import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/data/repositories/booking_repository.dart';
import 'package:unievent_360/data/repositories/waitlist_repository.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/waitlist_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late WaitlistRepository repo;
  late BookingRepository bookings;

  Future<WaitlistEntry> entry(String uid) async {
    final s = await db.doc(FirestorePaths.waitlistEntry('ai', uid)).get();
    return WaitlistEntry.fromMap(s.data()!, s.id);
  }

  Future<InventoryModel> inv() async {
    final s = await db.doc(FirestorePaths.inventoryTier('ai', 'general')).get();
    return InventoryModel.fromMap(s.data()!, s.id);
  }

  Future<void> join(String uid, {int quantity = 1}) => repo.join(
    event: bookableEvent(),
    user: student(uid: uid),
    tierId: 'general',
    quantity: quantity,
  );

  Future<void> setUpDb({int sold = 100}) async {
    db = await seedBookingDb(sold: {'general': sold});
    repo = WaitlistRepository(firestore: db, clock: () => discoNow);
    bookings = BookingRepository(
      firestore: db,
      waitlist: repo,
      clock: () => discoNow,
    );
  }

  setUp(setUpDb);

  group('join / leave', () {
    test('joins as waiting with the tier and seats', () async {
      await join('stu');
      final e = await entry('stu');
      expect(e.status, WaitlistStatus.waiting);
      expect((e.tierName, e.quantity), ('General', 1));
    });

    test('twice, more than 1 seat or with tickets → refused', () async {
      await join('stu');
      await expectLater(join('stu'), throwsA(isA<AppException>()));
      await expectLater(join('b', quantity: 2), throwsA(isA<AppException>()));
      final b = paidBooking(status: BookingStatus.confirmed);
      await db.doc(FirestorePaths.booking('ai_c')).set({
        ...b.toMap(),
        'userId': 'c',
      });
      await expectLater(join('c'), throwsA(isA<AppException>()));
    });

    test('leave, then join again', () async {
      await join('stu');
      await repo.leave('ai', 'stu');
      expect((await entry('stu')).status, WaitlistStatus.left);
      await join('stu');
      expect((await entry('stu')).status, WaitlistStatus.waiting);
    });
  });

  test('position counts earlier waiting places of the same tier', () async {
    await seedEntry(db, waitEntry(uid: 'a', ago: const Duration(hours: 3)));
    await seedEntry(db, waitEntry(uid: 'b', ago: const Duration(hours: 2)));
    await seedEntry(
      db,
      waitEntry(uid: 'c', status: WaitlistStatus.left, ago: Duration.zero),
    );
    await seedEntry(db, waitEntry(uid: 'v', tierId: 'vip'));
    await seedEntry(db, waitEntry());
    expect(await repo.position(waitEntry()), 3);
  });

  group('offers', () {
    test('a free seat goes to the oldest entry that fits', () async {
      await setUpDb(sold: 99);
      await seedEntry(
        db,
        waitEntry(uid: 'a', quantity: 2, ago: const Duration(hours: 3)),
      );
      await seedEntry(db, waitEntry(uid: 'b'));
      expect(await repo.offerNext('ai', 'general', by: 'x'), 1);
      final b = await entry('b');
      expect(b.status, WaitlistStatus.offered);
      final end = discoNow.add(const Duration(minutes: 10));
      expect(b.offerExpiresAt!.isAtSameMomentAs(end), isTrue);
      expect((await inv()).heldForWaitlist, 1);
      expect((await entry('a')).status, WaitlistStatus.waiting);
      final notes = await db
          .collection('notifications')
          .where('userId', isEqualTo: 'b')
          .get();
      expect(notes.docs.single.data()['route'], '/waitlist');
      expect(await repo.offerNext('ai', 'general'), 0);
    });

    test('a timed-out offer expires and passes to the next', () async {
      await setUpDb(sold: 99);
      await seedEntry(db, waitEntry(uid: 'a', offerLeft: -Duration.zero));
      await seedEntry(db, waitEntry(uid: 'b'));
      await holdSeats(db, 1);
      await repo.refresh('ai', by: 'x');
      expect((await entry('a')).status, WaitlistStatus.expired);
      expect((await entry('b')).status, WaitlistStatus.offered);
      expect((await inv()).heldForWaitlist, 1);
    });

    test('leaving an offer hands the seat on', () async {
      await setUpDb(sold: 99);
      await seedEntry(db, waitEntry(offerLeft: const Duration(minutes: 5)));
      await seedEntry(db, waitEntry(uid: 'b'));
      await holdSeats(db, 1);
      await repo.leave('ai', 'stu');
      expect((await entry('stu')).status, WaitlistStatus.left);
      expect((await entry('b')).status, WaitlistStatus.offered);
    });

    test('a cancelled seat hold is offered to the queue', () async {
      await setUpDb(sold: 99);
      await bookings.reserve(
        event: bookableEvent(),
        user: student(uid: 'x'),
        tierId: 'general',
        quantity: 1,
      );
      await seedEntry(db, waitEntry());
      await bookings.cancel('ai_x');
      expect((await entry('stu')).status, WaitlistStatus.offered);
    });
  });

  group('Book Now', () {
    test('offer → seat hold from the waitlist seats', () async {
      await setUpDb(sold: 99);
      await seedEntry(db, waitEntry(offerLeft: const Duration(minutes: 5)));
      await holdSeats(db, 1);
      final (id, confirmed) = await bookings.claimOffer(
        event: bookableEvent(),
        user: student(),
        entry: waitEntry(offerLeft: const Duration(minutes: 5)),
      );
      expect((id, confirmed), ('ai_stu', false));
      expect((await entry('stu')).status, WaitlistStatus.converted);
      final i = await inv();
      expect((i.sold, i.heldForWaitlist), (100, 0));
      final b = await db.doc(FirestorePaths.booking(id)).get();
      expect(BookingModel.fromMap(b.data()!, id).fromWaitlist, isTrue);
    });

    test('an expired offer cannot be claimed', () async {
      final late = waitEntry(offerLeft: -const Duration(seconds: 1));
      await seedEntry(db, late);
      await holdSeats(db, 1);
      await expectLater(
        bookings.claimOffer(
          event: bookableEvent(),
          user: student(),
          entry: late,
        ),
        throwsA(isA<AppException>().having((e) => e.code, 'code', 'expired')),
      );
    });
  });

  test('watchMine: own open places across events, newest first', () async {
    await seedEntry(db, waitEntry(ago: const Duration(hours: 2)));
    await seedEntry(db, waitEntry(eventId: 'ml'));
    await seedEntry(db, waitEntry(uid: 'b'));
    await seedEntry(db, waitEntry(eventId: 'old', status: WaitlistStatus.left));
    final list = await repo.watchMine('stu').first;
    expect(list.map((e) => e.eventId), ['ml', 'ai']);
  });
}

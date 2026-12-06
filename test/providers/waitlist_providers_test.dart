import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/event_sub_models.dart';
import 'package:unievent_360/data/repositories/booking_repository.dart';
import 'package:unievent_360/data/repositories/waitlist_repository.dart';
import 'package:unievent_360/features/event_details/logic/event_details_logic.dart';
import 'package:unievent_360/features/waitlist/logic/waitlist_logic.dart';
import 'package:unievent_360/providers/event_details_provider.dart';
import 'package:unievent_360/providers/my_waitlist_provider.dart';

import '../helpers/booking_fakes.dart';
import '../helpers/discovery_fakes.dart';
import '../helpers/event_details_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/waitlist_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late WaitlistRepository repo;
  late BookingRepository bookings;
  late FakeAuth auth;

  Future<WaitlistStatus> status(String uid, [String event = 'ai']) async {
    final s = await db.doc(FirestorePaths.waitlistEntry(event, uid)).get();
    return WaitlistEntry.fromMap(s.data()!, s.id).status;
  }

  setUp(() async {
    db = await seedBookingDb(sold: {'general': 99});
    await holdSeats(db, 1);
    repo = WaitlistRepository(firestore: db, clock: () => discoNow);
    bookings = BookingRepository(
      firestore: db,
      waitlist: repo,
      clock: () => discoNow,
    );
    auth = FakeAuth()..signIn(student());
  });

  group('EventDetailsProvider waitlist', () {
    late FakeEventDetailsRepository details;

    EventDetailsProvider make({bool withBookings = false}) =>
        EventDetailsProvider(
          eventId: 'ai',
          auth: auth,
          repository: details,
          waitlistRepo: repo,
          bookings: withBookings ? bookings : null,
          clock: () => discoNow,
        )..start();

    setUp(() {
      details = FakeEventDetailsRepository()
        ..event(bookableEvent())
        ..inventory({
          'general': seats('general', sold: 100),
          'vip': seats('vip', capacity: 20, sold: 20),
        });
    });

    test('sold out → join → my place #1 → leave', () async {
      final p = make();
      await pumpEventQueue();
      expect(p.cta?.kind, CtaKind.waitlist);
      expect(WaitlistLogic.joinable(p.stocks), hasLength(2));
      await p.joinWaitlist('general', 1);
      await pumpEventQueue();
      expect(p.waitlist?.quantity, 1);
      expect(p.position, 1);
      expect(p.cta?.label, "You're #1 in queue");
      await p.leaveWaitlist();
      await pumpEventQueue();
      expect(p.waitlist, isNull);
      expect(p.cta?.kind, CtaKind.waitlist);
      p.dispose();
    });

    test('an offer shows Book Now and claims the held seat', () async {
      await seedEntry(db, waitEntry(offerLeft: const Duration(minutes: 5)));
      final p = make(withBookings: true);
      await pumpEventQueue();
      expect(p.cta?.kind, CtaKind.claimOffer);
      final r = await p.claimOffer();
      expect(r, ('ai_stu', false));
      expect(await status('stu'), WaitlistStatus.converted);
      p.dispose();
    });
  });

  group('MyWaitlistProvider', () {
    MyWaitlistProvider make() => MyWaitlistProvider(
      auth: auth,
      repo: repo,
      bookings: bookings,
      clock: () => discoNow,
    )..start();

    Future<void> seedEvent(String id) async {
      await db.doc(FirestorePaths.event(id)).set(bookableEvent(id: id).toMap());
    }

    setUp(() async {
      await seedEvent('ml');
      await seedEvent('ux');
      await seedEntry(db, waitEntry(offerLeft: const Duration(minutes: 5)));
      await seedEntry(db, waitEntry(eventId: 'ml'));
      await seedEntry(
        db,
        waitEntry(eventId: 'ux', status: WaitlistStatus.expired),
      );
    });

    test('offered first, then waiting (with place), then expired', () async {
      final p = make();
      expect(p.loading, isTrue);
      await pumpEventQueue();
      expect(p.loading, isFalse);
      expect(p.items.map((i) => i.event.id), ['ai', 'ml', 'ux']);
      expect(p.items[1].position, 1);
      expect(p.items.first.inventory?.heldForWaitlist, 1);
      expect(p.offers, 1);
      p.dispose();
    });

    // fake_cloud_firestore does not re-emit collection-group queries, so
    // each step re-opens the list (real Firestore updates it live).
    test('leave, join again and Book Now', () async {
      var p = make();
      await pumpEventQueue();
      await p.leave(p.items[1]);
      expect(await status('stu', 'ml'), WaitlistStatus.left);
      expect(p.busyKey, isNull);
      await p.rejoin(p.items[2]);
      expect(await status('stu', 'ux'), WaitlistStatus.waiting);
      final r = await p.claim(p.items.first);
      expect(r, ('ai_stu', false));
      p.dispose();
      p = make();
      await pumpEventQueue();
      expect(p.items.map((i) => i.event.id), ['ux']);
      p.dispose();
    });
  });
}

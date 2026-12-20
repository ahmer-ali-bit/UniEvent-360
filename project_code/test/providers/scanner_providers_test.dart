import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/scan_repository.dart';
import 'package:unievent_360/data/repositories/volunteer_repository.dart';
import 'package:unievent_360/features/scanner/logic/scan_logic.dart';
import 'package:unievent_360/providers/scan_history_provider.dart';
import 'package:unievent_360/providers/scanner_provider.dart';
import 'package:unievent_360/providers/volunteer_home_provider.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/scan_fakes.dart';
import '../helpers/volunteer_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async => db = await seedGate());

  FakeAuth signedIn([String uid = 'vol']) =>
      FakeAuth()..signIn(uid == 'vol' ? volunteer : student(uid: uid));

  group('ScannerProvider', () {
    ScannerProvider make({
      DateTime? at,
      String uid = 'vol',
      bool online = true,
    }) {
      final now = at ?? nov(5, 15);
      final p = ScannerProvider(
        auth: signedIn(uid),
        volunteers: VolunteerRepository(firestore: db, clock: () => now),
        scans: ScanRepository(
          firestore: db,
          crypto: testQr,
          hasInternet: () async => online,
          clock: () => now,
        ),
        eventId: 'ev',
        clock: () => now,
      );
      addTearDown(p.dispose);
      return p;
    }

    test('opens for the assigned volunteer while the event is live', () async {
      final p = make();
      await p.start();
      expect((p.loading, p.error, p.ready), (false, null, true));
      expect(p.assignment?.gate, 'Gate 1');
      expect(p.canDecode, isTrue);
    });

    test('not on the team → error; before the window → locked', () async {
      final other = make(uid: 'stu');
      await other.start();
      expect(other.error?.message, contains('not on the volunteer team'));

      final early = make(at: nov(5, 6));
      await early.start();
      expect(early.ready, isFalse);
      expect(early.window.$2, contains('Scanning opens at'));
      expect(await early.submitRaw(testQr.encode('order1_1', 'ev')), isNull);
    });

    test('camera reads: verdict, lock while shown, debounce', () async {
      final p = make();
      await p.start();
      final qr = testQr.encode('order1_1', 'ev');
      final v = await p.submitRaw(qr);
      expect(v?.outcome, ScanOutcome.valid);
      expect(p.verdict, v);
      expect(await p.submitRaw(testQr.encode('order1_2', 'ev')), isNull);
      p.dismiss();
      expect(p.verdict, isNull);
      expect(await p.submitRaw(qr), isNull, reason: 'same QR < 3 s');
      final again = await p.submitRaw(testQr.encode('order1_2', 'ev'));
      expect(again?.outcome, ScanOutcome.alreadyScanned);
      expect((p.validCount, p.rejectedCount, p.session.length), (1, 1, 2));
      expect(p.busy, isFalse);
    });

    test('manual entry: picker list, single match, errors', () async {
      final p = make();
      await p.start();
      final (none, many) = await p.manual('UE2510254789');
      expect(none, isNull);
      expect(many.map((t) => t.seat), [1, 2, 3]);

      final (one, _) = await p.manual('#UE2510254789-3');
      expect(one?.outcome, ScanOutcome.cancelled);

      final picked = await p.submitTicket(many.first);
      expect(picked?.outcome, ScanOutcome.valid);

      final (qr, _) = await p.manual(testQr.encode('order1_1', 'ev'));
      expect(qr?.outcome, ScanOutcome.alreadyScanned);

      await expectLater(
        p.manual('junk'),
        throwsA(isA<AppException>().having((e) => e.code, 'c', 'validation')),
      );
      await expectLater(
        p.manual('nope_1'),
        throwsA(isA<AppException>().having((e) => e.code, 'c', 'not-found')),
      );
    });

    test('offline → OFFLINE verdict, not counted', () async {
      final p = make(online: false);
      await p.start();
      final v = await p.submitRaw(testQr.encode('order1_1', 'ev'));
      expect(v?.outcome, ScanOutcome.offline);
      expect(p.rejectedCount, 0);
    });

    test('no repositories → unavailable', () async {
      final p = ScannerProvider(
        auth: signedIn(),
        volunteers: null,
        scans: null,
        eventId: 'ev',
      );
      addTearDown(p.dispose);
      await p.start();
      expect((p.isAvailable, p.loading, p.ready), (false, false, false));
    });
  });

  group('VolunteerHomeProvider', () {
    VolunteerHomeProvider make(DateTime now) {
      final p = VolunteerHomeProvider(
        auth: signedIn(),
        volunteers: VolunteerRepository(firestore: db, clock: () => now),
        scans: ScanRepository(firestore: db, crypto: testQr, clock: () => now),
        clock: () => now,
      );
      addTearDown(p.dispose);
      return p;
    }

    test('loads the duty, today figures, open duty and recent', () async {
      final p = make(nov(5, 15));
      await p.start();
      expect(p.selected?.eventId, 'ev');
      expect(p.event?.title, 'TechFest 26');
      expect((p.today.total, p.today.valid), (3, 2));
      expect(p.duty?.id, 'd1');
      expect(p.recent.map((s) => s.id), ['s2', 's1', 's0']);
      expect(p.scan, (true, null));
    });

    test('switch to a later duty → Start Scanning waits', () async {
      final later = teamEvent(id: 'ev2', start: nov(9, 10), end: nov(9, 12));
      await db.doc(FirestorePaths.event('ev2')).set(later.toMap());
      final a2 = assignment(eventId: 'ev2', start: nov(9, 10), end: nov(9, 12));
      await db
          .doc('${FirestorePaths.volunteerAssignments}/${a2.id}')
          .set(a2.toMap());
      final p = make(nov(5, 15));
      await p.start();
      expect(p.duties.map((d) => d.eventId), ['ev', 'ev2']);
      await p.select(p.duties.last);
      expect(p.event?.id, 'ev2');
      expect(p.scan.$1, isFalse);
      expect(p.scan.$2, contains('Scanning opens at'));
      expect(p.loadingEvent, isFalse);
    });

    test('ended duties are hidden', () async {
      final p = make(nov(6, 10));
      await p.start();
      expect(p.duties, isEmpty);
      expect((p.selected, p.event), (null, null));
    });
  });

  group('ScanHistoryProvider', () {
    test('filters, range and totals', () async {
      final now = nov(5, 15);
      final p = ScanHistoryProvider(
        auth: signedIn(),
        scans: ScanRepository(firestore: db, crypto: testQr, clock: () => now),
        clock: () => now,
      );
      addTearDown(p.dispose);
      await p.start();
      expect(p.visible, hasLength(3));
      expect((p.totals.total, p.totals.valid, p.totals.rejected), (3, 2, 1));
      expect(p.groups.first.label, 'Today, 1 PM');
      p.setFilter(ScanFilter.rejected);
      expect(p.visible.single.id, 's2');
      expect(p.totals.total, 3, reason: 'totals ignore the chip');
      p.setRange(ScanRange.recent);
      expect(p.range, ScanRange.recent);
    });

    test('next day: Today is empty, Last 50 keeps them', () async {
      final now = nov(6, 12);
      final p = ScanHistoryProvider(
        auth: signedIn(),
        scans: ScanRepository(firestore: db, crypto: testQr, clock: () => now),
        clock: () => now,
      );
      addTearDown(p.dispose);
      await p.start();
      expect(p.visible, isEmpty);
      p.setRange(ScanRange.recent);
      expect(p.groups.first.label, 'Yesterday, 1 PM');
    });
  });
}

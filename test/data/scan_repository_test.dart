import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/repositories/scan_repository.dart';
import 'package:unievent_360/features/scanner/logic/scan_logic.dart';

import '../helpers/discovery_fakes.dart';
import '../helpers/scan_fakes.dart';
import '../helpers/volunteer_fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late ScanRepository repo;
  final a = assignment();
  final now = nov(5, 15);

  setUp(() async {
    db = await seedGate();
    await db
        .doc(FirestorePaths.event('other'))
        .set(disco('other', title: 'Expo').toMap());
    repo = ScanRepository(firestore: db, crypto: testQr, clock: () => now);
  });

  Future<Map<String, dynamic>> doc(String path) async =>
      (await db.doc(path).get()).data() ?? {};

  Future<List<ScanModel>> logs() async {
    final s = await db.collection(FirestorePaths.scans).get();
    return [
      for (final d in s.docs)
        if (!['s0', 's1', 's2'].contains(d.id))
          ScanModel.fromMap(d.data(), d.id),
    ];
  }

  Future<ScanVerdict> scan(String raw) =>
      repo.verify(raw: raw, assignment: a, me: volunteer);

  test('valid QR → one transaction updates every counter', () async {
    final v = await scan(testQr.encode('order1_1', 'ev'));
    expect(v.outcome, ScanOutcome.valid);
    expect(v.ticket?.holderName, 'Musa Abbas');

    final t = TicketModel.fromMap(
      await doc(FirestorePaths.ticket('order1_1')),
      'order1_1',
    );
    expect(
      (t.status, t.usedBy, t.usedGate),
      (TicketStatus.used, 'vol', 'Gate 1'),
    );
    expect(t.usedAt, isNotNull);

    final log = ScanModel.fromMap(
      await doc('${FirestorePaths.scans}/order1_1'),
      'order1_1',
    );
    expect(
      (log.result, log.ticketCode, log.gate, log.organizerId),
      (ScanResult.valid, 'UE2510254789-1', 'Gate 1', 'org'),
    );

    final asg = await doc('${FirestorePaths.volunteerAssignments}/ev_vol');
    expect((asg['scanCount'], asg['lastTicketId']), (1, 'order1_1'));
    final live = await doc(FirestorePaths.eventLiveStats('ev'));
    expect(live['valid'], 1);
    expect(live['scanned'], 1);
    expect(live['gateCounts'], {'Gate 1': 1});
    expect(live['hourly'], {'15': 1});
    final event = await doc(FirestorePaths.event('ev'));
    expect((event['counters'] as Map)['scanned'], 1);
    expect((await doc(FirestorePaths.user('stu')))['eventsAttended'], 1);
  });

  test('same ticket again → ALREADY SCANNED, logged as rejected', () async {
    final qr = testQr.encode('order1_1', 'ev');
    await scan(qr);
    final v = await scan(qr);
    expect(v.outcome, ScanOutcome.alreadyScanned);
    expect(v.note, startsWith('Already used at Gate 1'));
    final live = await doc(FirestorePaths.eventLiveStats('ev'));
    expect((live['scanned'], live['valid'], live['rejected']), (2, 1, 1));
    expect(
      (await logs()).map((s) => s.result),
      containsAll([ScanResult.valid, ScanResult.alreadyScanned]),
    );
  });

  test('ticket used at another gate shows where', () async {
    final v = await scan(testQr.encode('order1_2', 'ev'));
    expect(v.outcome, ScanOutcome.alreadyScanned);
    expect(v.message, startsWith('Already used at Gate 2'));
  });

  test('tampered, fake and wrong-event QRs', () async {
    final qr = testQr.encode('order1_1', 'ev');
    final bad = '${qr.substring(0, qr.lastIndexOf('.'))}.0000000000000000';
    expect((await scan(bad)).outcome, ScanOutcome.tampered);
    expect((await scan('hello')).outcome, ScanOutcome.fake);
    final wrong = await scan(testQr.encode('x_1', 'other'));
    expect(wrong.outcome, ScanOutcome.wrongEvent);
    expect(wrong.message, 'Ticket is for Expo');
    final results = (await logs()).map((s) => s.result).toList();
    expect(results, hasLength(3));
    expect(results, containsAll([ScanResult.tampered, ScanResult.fake]));
    final t = await doc(FirestorePaths.ticket('order1_1'));
    expect(t['status'], 'active');
  });

  test('manual ticket: refunded → CANCELLED, missing → FAKE', () async {
    final c = await repo.verifyTicket(
      ticketId: 'order1_3',
      assignment: a,
      me: volunteer,
    );
    expect(c.outcome, ScanOutcome.cancelled);
    final f = await repo.verifyTicket(
      ticketId: 'nope_1',
      assignment: a,
      me: volunteer,
    );
    expect(f.outcome, ScanOutcome.fake);
  });

  test('guest ticket admits without a user counter', () async {
    final g = gateTicket(4, userId: null);
    await db.doc(FirestorePaths.ticket(g.ticketId)).set(g.toMap());
    final v = await repo.verifyTicket(
      ticketId: g.ticketId,
      assignment: a,
      me: volunteer,
    );
    expect(v.outcome, ScanOutcome.valid);
    expect((await doc(FirestorePaths.user('stu')))['eventsAttended'], 0);
  });

  test('offline → OFFLINE and nothing is written', () async {
    final off = ScanRepository(
      firestore: db,
      crypto: testQr,
      hasInternet: () async => false,
    );
    final v = await off.verify(
      raw: testQr.encode('order1_1', 'ev'),
      assignment: a,
      me: volunteer,
    );
    expect(v.outcome, ScanOutcome.offline);
    expect(await logs(), isEmpty);
    expect((await doc(FirestorePaths.ticket('order1_1')))['status'], 'active');
  });

  test('missing QR keys → config error', () async {
    final noKeys = ScanRepository(firestore: db, crypto: null);
    expect(noKeys.canDecode, isFalse);
    await expectLater(
      noKeys.verify(raw: 'x', assignment: a, me: volunteer),
      throwsA(isA<AppException>().having((e) => e.code, 'code', 'config')),
    );
  });

  test('findTickets by booking code / seat / ticket id', () async {
    final all = await repo.findTickets(
      ScanLogic.parseManual('UE2510254789')!,
      'ev',
    );
    expect(all.map((t) => t.seat), [1, 2, 3]);
    final one = await repo.findTickets(
      ScanLogic.parseManual('UE2510254789-2')!,
      'ev',
    );
    expect(one.single.ticketId, 'order1_2');
    final byId = await repo.findTickets(
      ScanLogic.parseManual('order1_3')!,
      'ev',
    );
    expect(byId.single.status, TicketStatus.refunded);
    expect(
      await repo.findTickets(ScanLogic.parseManual('nope_1')!, 'ev'),
      isEmpty,
    );
  });

  test('recent, today and open duty', () async {
    final r = await repo.recent('vol', limit: 2);
    expect(r.map((s) => s.id), ['s2', 's1']);
    final t = await repo.today(a);
    expect((t.total, t.valid), (3, 2));
    expect((await repo.openDuty(a))?.id, 'd1');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/models/booking_models.dart';
import 'package:unievent_360/data/services/qr_crypto_service.dart';
import 'package:unievent_360/features/scanner/logic/scan_logic.dart';

import '../../helpers/discovery_fakes.dart';
import '../../helpers/scan_fakes.dart';
import '../../helpers/volunteer_fakes.dart';

ScanModel scan(String id, ScanResult r, DateTime at) => ScanModel(
  id: id,
  eventId: 'ev',
  volunteerId: 'vol',
  volunteerName: 'Zainab Fatima',
  gate: 'Gate 1',
  result: r,
  at: at,
);

void main() {
  group('canScan', () {
    final e = teamEvent();

    test('opens 2 h before the start, closes at the end', () {
      expect(ScanLogic.canScan(e, nov(5, 7)).$1, isFalse);
      expect(ScanLogic.canScan(e, nov(5, 7)).$2, contains('Scanning opens at'));
      expect(ScanLogic.canScan(e, nov(5, 8)), (true, null));
      expect(ScanLogic.canScan(e, nov(5, 17)), (true, null));
      expect(ScanLogic.canScan(e, nov(5, 18)), (
        false,
        'This event has ended.',
      ));
    });

    test('cancelled / pending events are closed', () {
      expect(
        ScanLogic.canScan(
          e.copyWith(status: EventStatus.cancelled),
          nov(5, 12),
        ).$2,
        'This event was cancelled.',
      );
      expect(
        ScanLogic.canScan(e.copyWith(status: EventStatus.pending), nov(5, 12)),
        (false, 'This event is not live.'),
      );
      expect(
        ScanLogic.canScan(
          e.copyWith(status: EventStatus.postponed),
          nov(5, 12),
        ).$1,
        isTrue,
      );
    });
  });

  test('decide follows the ticket read in the transaction', () {
    expect(ScanLogic.decide(null, 'ev'), ScanOutcome.fake);
    expect(ScanLogic.decide(gateTicket(1), 'other'), ScanOutcome.wrongEvent);
    expect(ScanLogic.decide(gateTicket(1), 'ev'), ScanOutcome.valid);
    expect(
      ScanLogic.decide(gateTicket(1, status: TicketStatus.used), 'ev'),
      ScanOutcome.alreadyScanned,
    );
    expect(
      ScanLogic.decide(gateTicket(1, status: TicketStatus.refunded), 'ev'),
      ScanOutcome.cancelled,
    );
    expect(
      ScanLogic.decodeFailure(QrStatus.badSignature),
      ScanOutcome.tampered,
    );
    expect(ScanLogic.decodeFailure(QrStatus.invalidFormat), ScanOutcome.fake);
  });

  test('outcome → stored result', () {
    expect(ScanOutcome.valid.result, ScanResult.valid);
    expect(ScanOutcome.cancelled.result, ScanResult.cancelled);
    expect(ScanOutcome.offline.result, isNull);
  });

  test('verdict messages', () {
    final at = nov(5, 12);
    expect(
      ScanVerdict(ScanOutcome.valid, at: at, ticket: gateTicket(1)).message,
      'Valid Entry – Musa Abbas – General Tier',
    );
    expect(
      ScanVerdict(ScanOutcome.alreadyScanned, at: at, note: 'Used').message,
      'Used',
    );
    expect(
      ScanVerdict(
        ScanOutcome.cancelled,
        at: at,
        ticket: gateTicket(1, status: TicketStatus.refunded),
      ).message,
      'Musa Abbas’s ticket was refunded',
    );
    expect(
      ScanVerdict(ScanOutcome.fake, at: at).message,
      'Fake Ticket Detected',
    );
  });

  test('notes, codes and hour keys', () {
    final used = gateTicket(
      2,
      status: TicketStatus.used,
      usedAt: nov(5, 15),
      usedGate: 'Gate 2',
    );
    expect(
      ScanLogic.usedNote(used),
      startsWith('Already used at Gate 2 – 3:00'),
    );
    expect(
      ScanLogic.usedNote(gateTicket(2, status: TicketStatus.used)),
      'Already used at another gate',
    );
    expect(ScanLogic.wrongEventNote(null), 'Ticket is for another event');
    expect(ScanLogic.wrongEventNote('Expo'), 'Ticket is for Expo');
    expect(ScanLogic.ticketCode(used), 'UE2510254789-2');
    expect(ScanLogic.hourKey(nov(5, 9)), '09');
    expect(ScanLogic.hourKey(nov(5, 15)), '15');
  });

  group('parseManual', () {
    test('booking codes with or without # and seat', () {
      final a = ScanLogic.parseManual(' #ue2510254789 ')!;
      expect(
        (a.kind, a.value, a.seat),
        (ManualKind.bookingCode, 'UE2510254789', null),
      );
      final b = ScanLogic.parseManual('UE2510254789-2')!;
      expect((b.value, b.seat), ('UE2510254789', 2));
      expect(ScanLogic.parseManual('UE2510254789-0'), isNull);
    });

    test('ticket ids, QR text and junk', () {
      expect(ScanLogic.parseManual('order1_2')?.kind, ManualKind.ticketId);
      expect(
        ScanLogic.parseManual(testQr.encode('order1_1', 'ev'))?.kind,
        ManualKind.qr,
      );
      expect(ScanLogic.parseManual(''), isNull);
      expect(ScanLogic.parseManual('hello world'), isNull);
      expect(ScanLogic.parseManual('UE123'), isNull);
    });
  });

  test('upcoming hides ended / removed duties, soonest first', () {
    final now = nov(5, 12);
    final list = ScanLogic.upcoming([
      assignment(eventId: 'late', start: nov(9, 10), end: nov(9, 12)),
      assignment(eventId: 'old', start: nov(1, 10), end: nov(1, 12)),
      assignment(),
      assignment(eventId: 'gone').copyWith(isActive: false),
    ], now);
    expect(list.map((a) => a.eventId), ['ev', 'late']);
  });

  group('history', () {
    final now = nov(5, 15);
    final all = [
      scan('a', ScanResult.valid, nov(5, 14)),
      scan('b', ScanResult.fake, nov(5, 14)),
      scan('c', ScanResult.valid, nov(5, 11)),
      scan('d', ScanResult.alreadyScanned, nov(4, 13)),
      scan('e', ScanResult.valid, nov(2, 13)),
    ];

    test('filter by result + range', () {
      expect(
        ScanLogic.filter(all, ScanFilter.all, ScanRange.today, now).length,
        3,
      );
      expect(
        ScanLogic.filter(
          all,
          ScanFilter.rejected,
          ScanRange.recent,
          now,
        ).map((s) => s.id),
        ['b', 'd'],
      );
      expect(
        ScanLogic.filter(all, ScanFilter.valid, ScanRange.recent, now).length,
        3,
      );
    });

    test('totals', () {
      final t = ScanLogic.totals(all);
      expect((t.total, t.valid, t.rejected), (5, 3, 2));
    });

    test('grouped by PKT hour with friendly labels', () {
      final g = ScanLogic.groupByHour(all, now);
      final older = DateUtilsX.toPkt(now).subtract(const Duration(days: 3));
      expect(g.map((x) => x.label), [
        'Today, 2 PM',
        'Today, 11 AM',
        'Yesterday, 1 PM',
        '${DateFormat('MMM d').format(older)}, 1 PM',
      ]);
      expect(g.first.scans.map((s) => s.id), ['a', 'b']);
    });

    test('chips', () {
      expect(ScanLogic.chip(ScanResult.valid), 'Valid Entry');
      expect(ScanLogic.chip(ScanResult.wrongEvent), 'Wrong Event');
    });
  });

  test('debouncer ignores the same QR for 3 s', () {
    final d = ScanDebouncer();
    final t0 = nov(5, 12);
    expect(d.accept('A', t0), isTrue);
    expect(d.accept('A', t0.add(const Duration(seconds: 1))), isFalse);
    expect(d.accept('B', t0.add(const Duration(seconds: 1))), isTrue);
    expect(d.accept('B', t0.add(const Duration(seconds: 5))), isTrue);
  });
}

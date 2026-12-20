import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/features/certificates/logic/certificate_art.dart';
import 'package:unievent_360/features/certificates/logic/certificate_logic.dart';

import '../../helpers/certificate_fakes.dart';

/// M14 — certificate rules (pure).
void main() {
  group('code', () {
    test('UE360-{yyyy}-{event6}-{ticket6}, uppercase, PKT year', () {
      expect(
        CertificateLogic.code(
          'ai-2025xyz',
          'ord_7f3b9a_1',
          DateTime.utc(2025, 12, 31, 20),
        ),
        'UE360-2026-AI2025-ORD7F3',
      );
      expect(
        CertificateLogic.code('ab', 'c1', DateTime.utc(2025, 5, 1)),
        'UE360-2025-AB-C1',
      );
    });
  });

  group('pick', () {
    test('lowest used seat, then id; none used → null', () {
      final e = certEvent('ai');
      final a = certTicket('o_2', e, seat: 2);
      final b = certTicket('o_1', e, seat: 1);
      final c = certTicket('n_1', e, seat: 1);
      final off = certTicket('z_0', e, seat: 0, status: TicketStatus.active);
      expect(CertificateLogic.pick([a, b, c, off])?.ticketId, 'n_1');
      expect(CertificateLogic.pick([off]), isNull);
    });
  });

  group('build', () {
    test('one per completed event, newest first, my name', () {
      final done = certEvent('ai', title: 'AI', daysAgo: 5);
      final lazy = certEvent(
        'web',
        title: 'Web',
        daysAgo: 1,
        status: EventStatus.approved,
      );
      final live = certEvent('live', daysAgo: -1, status: EventStatus.approved);
      final list = CertificateLogic.build(
        tickets: [
          certTicket('a_2', done, seat: 2),
          certTicket('a_1', done),
          certTicket('w_1', lazy, holder: 'Old Name'),
          certTicket('l_1', live),
          certTicket('x_1', certEvent('gone')),
          certTicket('c_1', certEvent('cx'), status: TicketStatus.cancelled),
        ],
        events: {
          'ai': done,
          'web': lazy,
          'live': live,
          'gone': null,
          'cx': certEvent('cx'),
        },
        holderName: '  Ahmer Ali ',
        now: certNow,
      );
      expect(list.map((c) => c.eventId), ['web', 'ai']);
      expect(list.last.ticketId, 'a_1');
      expect(list.first.holderName, 'Ahmer Ali');
      expect(list.first.issuer, 'Department of Information Technology');
      expect(list.first.organizerName, 'Ali Organizer');
    });

    test('empty profile name falls back to the ticket holder', () {
      final e = certEvent('ai');
      final c = CertificateLogic.of(certTicket('a_1', e), e, ' ');
      expect(c.holderName, 'Ahmer Ali');
      expect(c.date, e.endAt);
    });

    test('university and faculty events name the right issuer', () {
      final e = certEvent('ai');
      expect(
        CertificateLogic.issuer(e.copyWith(level: EventLevel.university)),
        CertificateLogic.university,
      );
      expect(
        CertificateLogic.issuer(
          e.copyWith(level: EventLevel.faculty, facultyCode: 'nope'),
        ),
        CertificateLogic.university,
      );
    });
  });

  group('search', () {
    test('title, organizer, issuer or ID; blank keeps all', () {
      final e = certEvent('ai', title: 'Design Thinking');
      final c = CertificateLogic.of(certTicket('a_1', e), e, 'Ahmer');
      expect(CertificateLogic.search([c], ''), [c]);
      expect(CertificateLogic.search([c], 'design'), [c]);
      expect(CertificateLogic.search([c], 'ali org'), [c]);
      expect(CertificateLogic.search([c], c.code.toLowerCase()), [c]);
      expect(CertificateLogic.search([c], 'quantum'), isEmpty);
    });
  });

  group('block', () {
    final e = certEvent('ai');
    test('missing, not mine, not scanned, not completed, ok', () {
      CertificateBlock? b(ticket, event) => CertificateLogic.block(
        ticket: ticket,
        event: event,
        uid: 'stu',
        now: certNow,
      );
      expect(b(null, e), CertificateBlock.notFound);
      expect(b(certTicket('t', e, uid: 'x'), e), CertificateBlock.notYours);
      expect(
        b(certTicket('t', e, status: TicketStatus.active), e),
        CertificateBlock.notAttended,
      );
      expect(b(certTicket('t', e), null), CertificateBlock.notFound);
      final soon = certEvent('s', daysAgo: -2, status: EventStatus.approved);
      expect(b(certTicket('t', soon), soon), CertificateBlock.notCompleted);
      expect(b(certTicket('t', e), e), isNull);
      for (final x in CertificateBlock.values) {
        expect(CertificateLogic.message(x).$1, isNotEmpty);
      }
    });
  });

  group('labels', () {
    test('dates, counts, file name, share text', () {
      final d = DateTime.utc(2025, 10, 20, 21);
      expect(CertificateLogic.longDate(d), 'October 21, 2025');
      expect(CertificateLogic.earned(d), 'Earned on Oct 21, 2025');
      expect(CertificateLogic.countLabel(7), '7 certificates earned');
      expect(CertificateLogic.countLabel(1), '1 certificate earned');
      expect(CertificateLogic.countLabel(0), '0 certificates earned');
      expect(
        CertificateLogic.countLabel(20, more: true),
        '20+ certificates earned',
      );
      final e = certEvent('ai');
      final c = CertificateLogic.of(certTicket('a_1', e), e, 'Ahmer');
      expect(
        CertificateLogic.fileName(c),
        'UniEvent360-Certificate-${c.code}.pdf',
      );
      expect(CertificateLogic.shareText(c), contains(c.code));
    });

    test('LinkedIn add-certification link is pre-filled', () {
      final e = certEvent('ai', title: 'AI Day');
      final c = CertificateLogic.of(certTicket('a_1', e), e, 'Ahmer');
      final u = CertificateLogic.linkedIn(c);
      expect(u.host, 'www.linkedin.com');
      expect(u.path, '/profile/add');
      expect(u.queryParameters['startTask'], 'CERTIFICATION_NAME');
      expect(u.queryParameters['name'], contains('AI Day'));
      expect(u.queryParameters['organizationName'], 'UniEvent 360 – IUB');
      expect(
        u.queryParameters['issueYear'],
        '${DateUtilsX.toPkt(certNow).year}',
      );
      expect(
        u.queryParameters['issueMonth'],
        '${DateUtilsX.toPkt(certNow).month}',
      );
      expect(u.queryParameters['certId'], c.code);
    });
  });

  group('art', () {
    test('A4 layout carries every field; long titles shrink', () {
      final e = certEvent('ai', title: 'AI for Everyone');
      final c = CertificateLogic.of(certTicket('a_1', e), e, 'Ahmer Ali');
      final l = CertificateArt.layout(c);
      expect((l.width, l.height), (595.0, 842.0));
      final texts = l.texts.map((t) => t.text).toList();
      expect(texts, contains('Ahmer Ali'));
      expect(texts, contains('AI for Everyone'));
      expect(texts, contains('Ali Organizer'));
      expect(texts.any((t) => t.contains(c.code)), isTrue);
      expect(l.glyphs.map((g) => g.char).join(), contains('UNIEVENT'));
      expect(l.shapes, isNotEmpty);
      expect(CertificateArt.titleSize('Short'), 24);
      expect(CertificateArt.titleSize('x' * 50), 20);
      expect(CertificateArt.titleSize('x' * 90), 15);
      final thumb = CertificateArt.thumb(c);
      expect(thumb.width / thumb.height, greaterThan(1));
      expect(thumb.texts.map((t) => t.text), contains('Ahmer Ali'));
    });
  });
}

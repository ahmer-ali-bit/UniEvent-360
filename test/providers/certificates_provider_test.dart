import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/features/certificates/logic/certificate_logic.dart';
import 'package:unievent_360/providers/certificate_provider.dart';
import 'package:unievent_360/providers/certificates_provider.dart';

import '../helpers/certificate_fakes.dart';
import '../helpers/notification_fakes.dart';

/// M14 — list + preview providers.
void main() {
  FakeAuth signedIn() => FakeAuth()..signIn(certStudent);

  group('CertificatesProvider', () {
    test('loads, skips unfinished events, syncs the count once', () async {
      final done = certEvent('ai', daysAgo: 4);
      final web = certEvent('web', title: 'Web Dev Bootcamp', daysAgo: 2);
      final soon = certEvent('soon', daysAgo: -3, status: EventStatus.approved);
      final db = await seedCertificates(
        events: [done, web, soon],
        tickets: [
          certTicket('ai_1', done),
          certTicket('ai_2', done, seat: 2),
          certTicket('web_1', web),
          certTicket('soon_1', soon),
        ],
      );
      final p = CertificatesProvider(
        auth: signedIn(),
        repo: certRepo(db),
        pdf: FakeCertificatePdf(),
        clock: () => certNow,
      );
      expect(p.loading, isTrue);
      await p.refresh();
      expect(p.loading, isFalse);
      expect(p.all.map((c) => c.eventId), ['web', 'ai']);
      expect(p.hasMore, isFalse);
      expect(p.countLabel, '2 certificates earned');
      await Future<void>.delayed(Duration.zero);
      final u = await db.doc(FirestorePaths.user('stu')).get();
      expect(u.data()?['certificatesCount'], 2);
      p.search('bootcamp');
      expect(p.shown.single.eventId, 'web');
      p.dispose();
    });

    test('pages until enough certificates, then loads more', () async {
      final events = [
        for (var i = 0; i < 45; i++) certEvent('e$i', daysAgo: 60 - i),
      ];
      final db = await seedCertificates(
        events: events,
        tickets: [for (final e in events) certTicket('${e.id}_1', e)],
      );
      final p = CertificatesProvider(
        auth: signedIn(),
        repo: certRepo(db),
        pdf: FakeCertificatePdf(),
        clock: () => certNow,
      );
      await p.refresh();
      expect(p.all, hasLength(20));
      expect(p.countLabel, '20+ certificates earned');
      await p.loadMore();
      expect(p.all, hasLength(40));
      await p.loadMore();
      expect(p.all, hasLength(45));
      expect(p.hasMore, isFalse);
      p.dispose();
    });

    test('no repository / signed out → empty, no error', () async {
      final p = CertificatesProvider(auth: FakeAuth(), repo: null);
      await p.refresh();
      expect(p.loading, isFalse);
      expect(p.all, isEmpty);
      expect(p.error, isNull);
      expect(p.hasMore, isFalse);
      p.dispose();
    });

    test('pdf: built once, busy guard, failure → AppException', () async {
      final e = certEvent('ai');
      final db = await seedCertificates(
        events: [e],
        tickets: [certTicket('ai_1', e)],
      );
      final pdf = FakeCertificatePdf();
      final p = CertificatesProvider(
        auth: signedIn(),
        repo: certRepo(db),
        pdf: pdf,
        clock: () => certNow,
      );
      await p.refresh();
      final c = p.all.single;
      final first = p.pdf(c);
      expect(p.busyCode, c.code);
      expect(await p.pdf(c), isNull);
      expect(await first, isNotNull);
      expect(p.busyCode, isNull);
      await p.pdf(c);
      expect(pdf.built, [c.code]);
      await p.save((await p.pdf(c))!, c);
      expect(pdf.saved, [c.code]);

      final bad = FakeCertificatePdf(fail: true);
      final q = CertificatesProvider(
        auth: signedIn(),
        repo: certRepo(db),
        pdf: bad,
        clock: () => certNow,
      );
      await q.refresh();
      await expectLater(q.pdf(q.all.single), throwsA(isA<AppException>()));
      expect(q.busyCode, isNull);
      p.dispose();
      q.dispose();
    });
  });

  group('CertificateProvider', () {
    Future<CertificateProvider> open(
      String ticketId, {
      FakeCertificatePdf? pdf,
    }) async {
      final done = certEvent('ai');
      final soon = certEvent('soon', daysAgo: -3, status: EventStatus.approved);
      final db = await seedCertificates(
        events: [done, soon],
        tickets: [
          certTicket('ai_2', done, seat: 2),
          certTicket('ai_1', done),
          certTicket('ai_3', done, seat: 3, status: TicketStatus.active),
          certTicket('soon_1', soon),
          certTicket('x_1', done, uid: 'other'),
        ],
      );
      final p = CertificateProvider(
        auth: signedIn(),
        repo: certRepo(db),
        ticketId: ticketId,
        pdf: pdf ?? FakeCertificatePdf(),
        clock: () => certNow,
      );
      await p.load();
      return p;
    }

    test('any used ticket opens the same certificate', () async {
      final a = await open('ai_2');
      final b = await open('ai_1');
      expect(a.certificate?.ticketId, 'ai_1');
      expect(a.certificate, b.certificate);
      expect(a.certificate?.holderName, 'Ahmer Ali');
      expect(a.block, isNull);
      a.dispose();
      b.dispose();
    });

    test('blocks: missing, not mine, not scanned, not completed', () async {
      final cases = {
        'nope': CertificateBlock.notFound,
        'x_1': CertificateBlock.notYours,
        'ai_3': CertificateBlock.notAttended,
        'soon_1': CertificateBlock.notCompleted,
      };
      for (final MapEntry(key: id, value: why) in cases.entries) {
        final p = await open(id);
        expect(p.block, why, reason: id);
        expect(p.certificate, isNull);
        p.dispose();
      }
    });

    test('run: one action at a time, PDF prebuilt once', () async {
      final pdf = FakeCertificatePdf();
      final p = await open('ai_1', pdf: pdf);
      final used = <CertificateAction>[];
      final first = p.run(CertificateAction.download, (bytes, c) async {
        used.add(CertificateAction.download);
        await p.save(bytes, c);
      });
      expect(p.busy, CertificateAction.download);
      expect(
        await p.run(CertificateAction.share, (_, _) async {
          used.add(CertificateAction.share);
        }),
        isFalse,
      );
      expect(await first, isTrue);
      expect(p.busy, isNull);
      expect(used, [CertificateAction.download]);
      expect(pdf.built, hasLength(1));
      expect(pdf.saved, hasLength(1));
      p.dispose();
    });

    test('a failed PDF can be retried', () async {
      final pdf = FakeCertificatePdf(fail: true);
      final p = await open('ai_1', pdf: pdf);
      await expectLater(
        p.run(CertificateAction.download, (_, _) async {}),
        throwsA(isA<AppException>()),
      );
      expect(p.busy, isNull);
      pdf.fail = false;
      expect(await p.run(CertificateAction.download, (_, _) async {}), isTrue);
      p.dispose();
    });
  });
}

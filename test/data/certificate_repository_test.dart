import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/constants/app_constants.dart';

import '../helpers/certificate_fakes.dart';

/// M14 — reads for certificates (used tickets → events).
void main() {
  test('fetchUsed: only my used tickets, newest event first, paged', () async {
    final events = [
      for (var i = 0; i < 22; i++) certEvent('e$i', daysAgo: 30 - i),
    ];
    final db = await seedCertificates(
      events: events,
      tickets: [
        for (final e in events) certTicket('${e.id}_1', e),
        certTicket('x_1', events.first, uid: 'other'),
        certTicket('a_1', events.first, status: TicketStatus.active),
      ],
    );
    final repo = certRepo(db);
    final first = await repo.fetchUsed('stu');
    expect(first.items, hasLength(AppConstants.pageSize));
    expect(first.items.first.eventId, 'e21');
    expect(first.hasMore, isTrue);
    final next = await repo.fetchUsed('stu', startAfter: first.lastDoc);
    expect(next.items.map((t) => t.eventId), ['e1', 'e0']);
    expect(next.hasMore, isFalse);
  });

  test('fetchEvents: cached, missing → null, clearCache reads again', () async {
    final db = await seedCertificates(events: [certEvent('ai')]);
    final repo = certRepo(db);
    final m = await repo.fetchEvents(['ai', 'gone', '']);
    expect(m['ai']?.title, 'AI for Everyone');
    expect(m.containsKey('gone'), isTrue);
    expect(m['gone'], isNull);
    await db.doc(FirestorePaths.event('ai')).update({'title': 'Renamed'});
    expect((await repo.fetchEvents(['ai']))['ai']?.title, 'AI for Everyone');
    repo.clearCache();
    expect((await repo.fetchEvents(['ai']))['ai']?.title, 'Renamed');
  });

  test('ticket + usedOf', () async {
    final e = certEvent('ai');
    final db = await seedCertificates(
      events: [e],
      tickets: [
        certTicket('ai_1', e),
        certTicket('ai_2', e, seat: 2),
        certTicket('ai_3', e, seat: 3, status: TicketStatus.active),
      ],
    );
    final repo = certRepo(db);
    expect((await repo.ticket('ai_2'))?.seat, 2);
    expect(await repo.ticket('none'), isNull);
    final used = await repo.usedOf('stu', 'ai');
    expect(used.map((t) => t.ticketId).toSet(), {'ai_1', 'ai_2'});
  });

  test('syncCount writes the profile stat', () async {
    final db = await seedCertificates();
    await certRepo(db).syncCount('stu', 4);
    final u = await db.doc(FirestorePaths.user('stu')).get();
    expect(u.data()?['certificatesCount'], 4);
  });
}

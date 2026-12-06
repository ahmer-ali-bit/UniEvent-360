import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/notification_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/features/notifications/logic/notification_logic.dart';

NotificationModel item(
  String id, {
  NotificationCategory category = NotificationCategory.system,
  String type = 'general',
  bool read = false,
  DateTime? at,
}) => NotificationModel(
  id: id,
  userId: 'u1',
  title: 'T',
  body: 'B',
  type: type,
  category: category,
  isRead: read,
  createdAt: at ?? DateTime(2026, 10, 18, 10),
);

void main() {
  group('clip', () {
    test('keeps short text, trims spaces', () {
      expect(NotificationLogic.clip('  Hi  ', 80), 'Hi');
    });
    test('cuts long text with an ellipsis at the limit', () {
      final s = NotificationLogic.clip('a' * 100, 80);
      expect(s.length, 80);
      expect(s.endsWith('…'), isTrue);
    });
  });

  group('stableId', () {
    test('same key → same id, positive 31-bit', () {
      final a = NotificationLogic.stableId('e1|reminder|60');
      expect(a, NotificationLogic.stableId('e1|reminder|60'));
      expect(a, inInclusiveRange(0, 0x7fffffff));
    });
    test('different keys → different ids', () {
      expect(
        NotificationLogic.stableId('e1|reminder|60'),
        isNot(NotificationLogic.stableId('e1|reminder|1440')),
      );
    });
  });

  test('filter: null = all, otherwise one category', () {
    final list = [
      item('a', category: NotificationCategory.bookings),
      item('b', category: NotificationCategory.reminders),
      item('c', category: NotificationCategory.bookings),
    ];
    expect(NotificationLogic.filter(list, null), hasLength(3));
    expect(
      NotificationLogic.filter(
        list,
        NotificationCategory.bookings,
      ).map((n) => n.id),
      ['a', 'c'],
    );
    expect(
      NotificationLogic.filter(list, NotificationCategory.events),
      isEmpty,
    );
  });

  test('unread counts only unread', () {
    expect(
      NotificationLogic.unread([item('a'), item('b', read: true), item('c')]),
      2,
    );
  });

  test('fresh: unread, newer than the mark, not shown yet', () {
    final mark = DateTime(2026, 10, 18, 10);
    final list = [
      item('new', at: mark.add(const Duration(minutes: 1))),
      item('shown', at: mark.add(const Duration(minutes: 2))),
      item('read', read: true, at: mark.add(const Duration(minutes: 3))),
      item('old', at: mark.subtract(const Duration(minutes: 1))),
    ];
    expect(NotificationLogic.fresh(list, mark, {'shown'}).map((n) => n.id), [
      'new',
    ]);
  });

  group('allowsPopup follows Settings switches', () {
    const off = NotificationPrefs(
      eventReminders: false,
      bookingUpdates: false,
      leaveNow: false,
    );
    test('all on by default', () {
      for (final c in NotificationCategory.values) {
        expect(
          NotificationLogic.allowsPopup(
            item('x', category: c),
            const NotificationPrefs(),
          ),
          isTrue,
        );
      }
    });
    test('switches off → no popup (system always pops up)', () {
      expect(
        NotificationLogic.allowsPopup(
          item('x', category: NotificationCategory.reminders),
          off,
        ),
        isFalse,
      );
      expect(
        NotificationLogic.allowsPopup(
          item('x', category: NotificationCategory.bookings),
          off,
        ),
        isFalse,
      );
      expect(
        NotificationLogic.allowsPopup(
          item('x', category: NotificationCategory.system),
          off,
        ),
        isTrue,
      );
    });
    test('Leave Now has its own switch', () {
      final leave = item(
        'x',
        category: NotificationCategory.reminders,
        type: NotificationTypes.leaveNow,
      );
      expect(
        NotificationLogic.allowsPopup(
          leave,
          const NotificationPrefs(eventReminders: false),
        ),
        isTrue,
      );
      expect(
        NotificationLogic.allowsPopup(
          leave,
          const NotificationPrefs(leaveNow: false),
        ),
        isFalse,
      );
    });
  });

  group('reminderSlots', () {
    final now = DateTime(2026, 10, 18, 10);
    test('24 h + 1 h when the event is far away', () {
      final start = now.add(const Duration(days: 2));
      expect(NotificationLogic.reminderSlots(start, now), [
        (const Duration(hours: 24), start.subtract(const Duration(hours: 24))),
        (const Duration(hours: 1), start.subtract(const Duration(hours: 1))),
      ]);
    });
    test('only 1 h when it starts in 5 hours', () {
      final start = now.add(const Duration(hours: 5));
      expect(NotificationLogic.reminderSlots(start, now).map((s) => s.$1), [
        const Duration(hours: 1),
      ]);
    });
    test('none when it starts in 30 minutes', () {
      expect(
        NotificationLogic.reminderSlots(
          now.add(const Duration(minutes: 30)),
          now,
        ),
        isEmpty,
      );
    });
  });

  test('safeRoute allows only in-app paths', () {
    expect(NotificationLogic.safeRoute('/ticket/1'), '/ticket/1');
    expect(NotificationLogic.safeRoute(null), isNull);
    expect(NotificationLogic.safeRoute('https://evil.com'), isNull);
    expect(NotificationLogic.safeRoute('//evil.com'), isNull);
  });

  group('NotificationFactory', () {
    test('booking confirmed opens the ticket', () {
      final d = NotificationFactory.bookingConfirmed(
        eventTitle: 'AI Workshop',
        ticketId: 't1',
      );
      expect(d.title, 'Booking Confirmed');
      expect(d.body, "Your ticket for 'AI Workshop' is ready");
      expect(d.category, NotificationCategory.bookings);
      expect(d.route, '/ticket/t1');
    });
    test('reminder wording by time left', () {
      String body(Duration d) => NotificationFactory.eventReminder(
        eventTitle: 'Code Fest',
        eventId: 'e1',
        before: d,
      ).body;
      expect(body(const Duration(hours: 24)), 'Code Fest starts tomorrow');
      expect(body(const Duration(hours: 1)), 'Code Fest starts in 1 hour');
      expect(body(const Duration(hours: 3)), 'Code Fest starts in 3 hours');
      expect(body(const Duration(minutes: 30)), 'Code Fest starts in 30 min');
    });
    test('long titles are cut to the rule limits', () {
      final d = NotificationFactory.eventApproved(
        eventTitle: 'x' * 400,
        eventId: 'e1',
      );
      expect(d.body.length, NotificationLogic.bodyMax);
      expect(d.title.length, lessThanOrEqualTo(NotificationLogic.titleMax));
    });
    test('role change uses the right article', () {
      expect(
        NotificationFactory.roleChanged(UserRole.admin).body,
        startsWith('You are now an Admin'),
      );
      expect(
        NotificationFactory.roleChanged(UserRole.volunteer).body,
        startsWith('You are now a Volunteer'),
      );
    });
  });

  group('day sections', () {
    // 2026-11-03 10:00 PKT
    final now = DateTime.utc(2026, 11, 3, 5);

    test('dayGroup uses Pakistan calendar days', () {
      expect(NotificationLogic.dayGroup(now, now), 'Today');
      // 00:30 PKT same day (19:30 UTC the day before) → still Today
      expect(
        NotificationLogic.dayGroup(DateTime.utc(2026, 11, 2, 19, 30), now),
        'Today',
      );
      expect(
        NotificationLogic.dayGroup(DateTime.utc(2026, 11, 2, 18), now),
        'Yesterday',
      );
      expect(
        NotificationLogic.dayGroup(DateTime.utc(2026, 10, 29), now),
        'This week',
      );
      expect(
        NotificationLogic.dayGroup(DateTime.utc(2026, 10, 20), now),
        'Earlier',
      );
    });

    test('withDayHeaders puts one title before each group', () {
      final rows = NotificationLogic.withDayHeaders([
        item('a', at: now),
        item('b', at: now.subtract(const Duration(hours: 1))),
        item('c', at: DateTime.utc(2026, 11, 2, 10)),
        item('d', at: DateTime.utc(2026, 10, 1)),
      ], now);
      expect(rows.map((r) => r is NotificationModel ? r.id : r).toList(), [
        'Today',
        'a',
        'b',
        'Yesterday',
        'c',
        'Earlier',
        'd',
      ]);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/utils/date_utils.dart';
import 'package:unievent_360/data/models/support_models.dart';
import 'package:unievent_360/features/support/logic/support_logic.dart';

SupportMessage msg(
  String id, {
  bool staff = false,
  required DateTime at,
  SupportMessageType type = SupportMessageType.text,
  bool pending = false,
}) => SupportMessage(
  id: id,
  senderId: staff ? 'admin' : 'u1',
  senderName: staff ? 'Sara' : 'Ahmer',
  fromStaff: staff,
  type: type,
  text: 'hello $id',
  createdAt: at,
  pending: pending,
);

void main() {
  group('text rules', () {
    test('validateMessage', () {
      expect(SupportLogic.validateMessage('   '), isNotNull);
      expect(SupportLogic.validateMessage('Hi'), isNull);
      expect(SupportLogic.validateMessage('a' * 1001), contains('too long'));
    });

    test('validateReport needs 15+ characters', () {
      expect(SupportLogic.validateReport(''), 'Please describe the problem');
      expect(SupportLogic.validateReport('too short'), contains('detail'));
      expect(SupportLogic.validateReport('The payment page froze'), isNull);
    });

    test('clean trims and squeezes blank lines', () {
      expect(SupportLogic.clean('  a\n\n\n\nb  '), 'a\n\nb');
    });

    test('previewOf per type and cut at 120 chars', () {
      expect(SupportLogic.previewOf(SupportMessageType.image, ''), '📷 Photo');
      expect(
        SupportLogic.previewOf(SupportMessageType.location, 'x'),
        '📍 Location',
      );
      expect(
        SupportLogic.previewOf(
          SupportMessageType.report,
          'Page froze',
          category: IssueCategory.payment,
        ),
        '🐞 Issue · Payment: Page froze',
      );
      final long = SupportLogic.previewOf(SupportMessageType.text, 'a' * 300);
      expect(long.length, SupportLogic.previewLength);
      expect(long.endsWith('…'), isTrue);
    });

    test('firstName + unreadLabel', () {
      expect(SupportLogic.firstName('Ahmer Ali'), 'Ahmer');
      expect(SupportLogic.firstName('  '), 'there');
      expect(SupportLogic.unreadLabel(3), '3');
      expect(SupportLogic.unreadLabel(12), '9+');
    });
  });

  group('desk hours (PKT)', () {
    // 2026-10-19 is a Monday.
    DateTime pkt(int day, int hour) => DateUtilsX.fromPkt(2026, 10, day, hour);

    test('online Mon–Sat 9–17 only', () {
      expect(SupportLogic.isOnline(pkt(19, 10)), isTrue); // Mon 10 AM
      expect(SupportLogic.isOnline(pkt(19, 8)), isFalse); // Mon 8 AM
      expect(SupportLogic.isOnline(pkt(19, 17)), isFalse); // Mon 5 PM
      expect(SupportLogic.isOnline(pkt(24, 12)), isTrue); // Sat noon
      expect(SupportLogic.isOnline(pkt(18, 12)), isFalse); // Sunday
    });

    test('away text says when we are back', () {
      expect(SupportLogic.availability(pkt(19, 10)).title, "We're Online");
      expect(
        SupportLogic.availability(pkt(19, 7)).subtitle,
        contains('today at 9 AM'),
      );
      expect(
        SupportLogic.availability(pkt(19, 20)).subtitle,
        contains('tomorrow at 9 AM'),
      );
      // Saturday evening → Monday (Sunday closed).
      expect(
        SupportLogic.availability(pkt(24, 19)).subtitle,
        contains('Monday at 9 AM'),
      );
    });
  });

  group('timeline', () {
    final now = DateUtilsX.fromPkt(2026, 10, 19, 12);

    test('day labels', () {
      expect(SupportLogic.dayLabel(now, now: now), 'Today');
      expect(
        SupportLogic.dayLabel(now.subtract(const Duration(days: 1)), now: now),
        'Yesterday',
      );
      expect(
        SupportLogic.dayLabel(now.subtract(const Duration(days: 3)), now: now),
        'Friday',
      );
      expect(
        SupportLogic.dayLabel(now.subtract(const Duration(days: 30)), now: now),
        '19 Sep 2026',
      );
    });

    test('shortAgo', () {
      expect(SupportLogic.shortAgo(now, now: now), 'now');
      expect(
        SupportLogic.shortAgo(
          now.subtract(const Duration(minutes: 5)),
          now: now,
        ),
        '5m',
      );
      expect(
        SupportLogic.shortAgo(now.subtract(const Duration(hours: 2)), now: now),
        '2h',
      );
      expect(SupportLogic.shortAgo(null), '');
    });

    test('groups same-side messages within 5 minutes + day separators', () {
      final items = SupportLogic.buildTimeline([
        msg('a', at: now.subtract(const Duration(days: 1))),
        msg('b', at: now),
        msg('c', at: now.add(const Duration(minutes: 1))),
        msg('d', staff: true, at: now.add(const Duration(minutes: 2))),
        msg('e', at: now.add(const Duration(minutes: 20))),
      ], now: now);
      expect(items.whereType<ChatDayItem>().map((d) => d.label), [
        'Yesterday',
        'Today',
      ]);
      final m = items.whereType<ChatMessageItem>().toList();
      expect(m[1].firstInGroup, isTrue); // b starts a group
      expect(m[2].firstInGroup, isFalse); // c joins b
      expect(m[3].firstInGroup, isTrue); // staff switches side
      expect(m[4].firstInGroup, isTrue); // 20 min gap
    });

    test('seenIds: all mine except the last N unread', () {
      final list = [
        msg('1', at: now),
        msg('2', staff: true, at: now),
        msg('3', at: now),
        msg('4', at: now),
        msg('5', at: now, pending: true),
      ];
      expect(SupportLogic.seenIds(list, iAmStaff: false, unreadByOther: 1), {
        '1',
        '3',
      });
      expect(
        SupportLogic.seenIds(list, iAmStaff: false, unreadByOther: 9),
        isEmpty,
      );
      expect(SupportLogic.seenIds(list, iAmStaff: true, unreadByOther: 0), {
        '2',
      });
    });

    test('mapUri uses a free maps link', () {
      expect(
        SupportLogic.mapUri(29.3956, 71.6836).toString(),
        'https://www.google.com/maps/search/?api=1&query=29.395600,71.683600',
      );
    });
  });

  group('FAQ', () {
    test('role-specific lists', () {
      expect(
        SupportLogic.faqsFor(UserRole.student).first.question,
        'How do I book an event?',
      );
      expect(
        SupportLogic.faqsFor(UserRole.volunteer).first.question,
        contains('scan'),
      );
      expect(
        SupportLogic.faqsFor(UserRole.organizer).first.question,
        contains('create'),
      );
      // No points/rewards anywhere (removed from the app).
      for (final r in UserRole.values) {
        for (final f in SupportLogic.faqsFor(r)) {
          expect(f.question.toLowerCase(), isNot(contains('reward')));
        }
      }
    });

    test('search matches question, answer and keywords', () {
      final all = SupportLogic.faqsFor(UserRole.student);
      expect(SupportLogic.searchFaqs(all, ''), all);
      expect(
        SupportLogic.searchFaqs(all, 'REFUND').single.question,
        'Can I get a refund?',
      );
      expect(SupportLogic.searchFaqs(all, 'forgot').length, 1);
      expect(SupportLogic.searchFaqs(all, 'zzz'), isEmpty);
    });

    test('demo auto-reply picks the FAQ answer', () {
      expect(
        SupportLogic.autoReplyFor('I want my money back, refund please'),
        contains('refunded'),
      );
      expect(SupportLogic.autoReplyFor('hello'), contains('support team'));
    });
  });
}

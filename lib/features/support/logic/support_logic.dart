import 'package:material_ui/material_ui.dart' show IconData, Icons;
import 'package:intl/intl.dart';

import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/support_models.dart';

/// One Frequently Asked Question.
class Faq {
  const Faq(this.question, this.answer, this.icon, {this.keywords = const []});
  final String question;
  final String answer;
  final IconData icon;

  /// Extra words for search / the demo auto-reply.
  final List<String> keywords;
}

/// Support office status shown in the chat header.
class SupportAvailability {
  const SupportAvailability({
    required this.online,
    required this.title,
    required this.subtitle,
  });
  final bool online;
  final String title;
  final String subtitle;
}

/// One row of the chat timeline: a day separator OR a message.
sealed class ChatItem {
  const ChatItem();
}

class ChatDayItem extends ChatItem {
  const ChatDayItem(this.label);
  final String label;
}

class ChatMessageItem extends ChatItem {
  const ChatMessageItem(this.message, {required this.firstInGroup});
  final SupportMessage message;

  /// First bubble of a run from the same side (corner shape, gap and
  /// sender name only there).
  final bool firstInGroup;
}

/// Module M02 — pure Help & Support rules (no Flutter UI, unit-tested).
abstract final class SupportLogic {
  static const int maxMessageLength = 1000;
  static const int minReportLength = 15;
  static const int previewLength = 120;

  /// Messages loaded at first; "load earlier" adds this many more.
  static const int pageSize = 30;

  /// Conversations in the admin inbox (newest first).
  static const int inboxLimit = 60;

  /// Bubbles from the same side within this gap form one group.
  static const Duration groupGap = Duration(minutes: 5);

  /// Support desk hours (PKT): Monday–Saturday, 9:00 AM – 5:00 PM.
  static const int openHour = 9;
  static const int closeHour = 17;

  // ───────────────────────── Text ─────────────────────────

  /// Trims, and squeezes 3+ blank lines into one empty line.
  static String clean(String input) =>
      input.trim().replaceAll(RegExp(r'\n{3,}'), '\n\n');

  /// Null = OK to send.
  static String? validateMessage(String input) {
    final t = clean(input);
    if (t.isEmpty) return 'Type a message first.';
    if (t.length > maxMessageLength) {
      return 'Message is too long (max $maxMessageLength characters).';
    }
    return null;
  }

  static String? validateReport(String input) {
    final t = clean(input);
    if (t.isEmpty) return 'Please describe the problem';
    if (t.length < minReportLength) {
      return 'A little more detail please (at least $minReportLength '
          'characters)';
    }
    if (t.length > maxMessageLength) {
      return 'Too long (max $maxMessageLength characters)';
    }
    return null;
  }

  /// One-line preview stored on the chat doc (inbox / help screen).
  static String previewOf(
    SupportMessageType type,
    String text, {
    IssueCategory? category,
  }) {
    final t = clean(text).replaceAll(RegExp(r'\s+'), ' ');
    String cut(String s) => s.length <= previewLength
        ? s
        : '${s.substring(0, previewLength - 1).trimRight()}…';
    return switch (type) {
      SupportMessageType.image => t.isEmpty ? '📷 Photo' : cut('📷 $t'),
      SupportMessageType.location => '📍 Location',
      SupportMessageType.report => cut(
        '🐞 Issue · ${(category ?? IssueCategory.other).label}: $t',
      ),
      _ => cut(t),
    };
  }

  /// "Ahmer Ali" → "Ahmer" (greeting).
  static String firstName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty || parts.first.isEmpty ? 'there' : parts.first;
  }

  /// Badge text: 1…9, then "9+".
  static String unreadLabel(int n) => n > 9 ? '9+' : '$n';

  // ───────────────────────── Time ─────────────────────────

  /// Is the support desk open right now (PKT)?
  static bool isOnline(DateTime now) {
    final p = DateUtilsX.toPkt(now);
    final workday = p.weekday != DateTime.sunday;
    return workday && p.hour >= openHour && p.hour < closeHour;
  }

  /// Header text — honest: "online" only during desk hours.
  static SupportAvailability availability(DateTime now) {
    if (isOnline(now)) {
      return const SupportAvailability(
        online: true,
        title: "We're Online",
        subtitle: 'Replying in a few minutes',
      );
    }
    final p = DateUtilsX.toPkt(now);
    // Next opening: today 9 AM (early morning) or the next working day.
    var next = DateTime.utc(p.year, p.month, p.day, openHour);
    if (p.hour >= openHour) next = next.add(const Duration(days: 1));
    if (next.weekday == DateTime.sunday) {
      next = next.add(const Duration(days: 1));
    }
    final sameDay = next.day == p.day;
    final tomorrow =
        next.difference(DateTime.utc(p.year, p.month, p.day)).inDays == 1;
    final when = sameDay
        ? 'today at 9 AM'
        : tomorrow
        ? 'tomorrow at 9 AM'
        : '${DateFormat('EEEE').format(next)} at 9 AM';
    return SupportAvailability(
      online: false,
      title: "We're away",
      subtitle: 'Leave a message — we reply $when',
    );
  }

  /// `10:30 AM` (PKT).
  static String timeLabel(DateTime d) => Formatters.time(d);

  /// Day separator: Today / Yesterday / Monday / 12 Mar 2026.
  static String dayLabel(DateTime d, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final today = DateUtilsX.startOfDayPkt(n);
    final day = DateUtilsX.startOfDayPkt(d);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return DateFormat('EEEE').format(DateUtilsX.toPkt(d));
    return DateFormat('d MMM y').format(DateUtilsX.toPkt(d));
  }

  /// Inbox time: `now`, `5m`, `3h`, `Yesterday`, `12 Mar`.
  static String shortAgo(DateTime? d, {DateTime? now}) {
    if (d == null) return '';
    final n = now ?? DateTime.now();
    final diff = n.difference(d);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (DateUtilsX.isSamePktDay(d, n)) return '${diff.inHours}h';
    if (dayLabel(d, now: n) == 'Yesterday') return 'Yesterday';
    return DateFormat('d MMM').format(DateUtilsX.toPkt(d));
  }

  // ───────────────────────── Timeline ─────────────────────────

  /// Oldest → newest messages → day separators + grouped bubbles.
  static List<ChatItem> buildTimeline(
    List<SupportMessage> messages, {
    DateTime? now,
  }) {
    final items = <ChatItem>[];
    String? lastDay;
    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      final day = dayLabel(m.createdAt, now: now);
      final prev = i > 0 ? messages[i - 1] : null;
      if (day != lastDay) {
        items.add(ChatDayItem(day));
        lastDay = day;
      }
      bool joins(SupportMessage a, SupportMessage b) =>
          a.type != SupportMessageType.system &&
          b.type != SupportMessageType.system &&
          a.fromStaff == b.fromStaff &&
          DateUtilsX.isSamePktDay(a.createdAt, b.createdAt) &&
          b.createdAt.difference(a.createdAt).abs() <= groupGap;
      items.add(
        ChatMessageItem(m, firstInGroup: !(prev != null && joins(prev, m))),
      );
    }
    return items;
  }

  /// Ids of MY messages the other side has already seen.
  ///
  /// The chat doc counts how many of my messages are still unread by the
  /// other side ([unreadByOther]) → all my messages except the last N are
  /// "seen" (✓✓). No extra reads/writes per message.
  static Set<String> seenIds(
    List<SupportMessage> messages, {
    required bool iAmStaff,
    required int unreadByOther,
  }) {
    final mine = [
      for (final m in messages)
        if (m.fromStaff == iAmStaff &&
            m.type != SupportMessageType.system &&
            !m.pending)
          m,
    ];
    final seenCount = (mine.length - unreadByOther).clamp(0, mine.length);
    return {for (final m in mine.take(seenCount)) m.id};
  }

  /// Opens in Google Maps (web) or the maps app (phones) — no API key.
  static Uri mapUri(double lat, double lng) => Uri.parse(
    'https://www.google.com/maps/search/?api=1&query='
    '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
  );

  static String coordsLabel(double lat, double lng) =>
      '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';

  // ───────────────────────── FAQ ─────────────────────────

  static const Faq _book = Faq(
    'How do I book an event?',
    'Open any event from Home or Explore and tap "Book Ticket". Choose a '
        'ticket type and quantity, then complete payment. Your QR ticket '
        'appears instantly in My Tickets — show it at the entrance.',
    Icons.confirmation_number_outlined,
    keywords: ['book', 'booking', 'ticket', 'register', 'seat'],
  );
  static const Faq _refund = Faq(
    'Can I get a refund?',
    'If an event is cancelled, every booking is refunded automatically. '
        'For other cases, open the booking in My Tickets and contact us '
        'with your booking ID — the organizer decides based on the event '
        'refund policy.',
    Icons.currency_exchange_rounded,
    keywords: ['refund', 'money', 'cancel', 'payment', 'paid', 'failed'],
  );
  static const Faq _profile = Faq(
    'How to update my profile?',
    'Go to Profile → Edit Profile. You can change your name, phone number '
        'and photo. Your roll number and department come from your '
        'university email, so they cannot be edited.',
    Icons.manage_accounts_outlined,
    keywords: ['profile', 'name', 'photo', 'phone', 'picture'],
  );
  static const Faq _password = Faq(
    'How to reset my password?',
    'Signed in: Profile → Settings → Change Password. Forgot it: on the '
        'login screen tap "Forgot password?" and we will email you a reset '
        'link.',
    Icons.lock_reset_rounded,
    keywords: ['password', 'reset', 'forgot', 'login', 'sign in'],
  );
  static const Faq _certificate = Faq(
    'How do I get my certificate?',
    'Attend the event and get your ticket scanned at the entrance. Once '
        'the organizer issues certificates, yours appears in Profile → '
        'Certificates, ready to download as a PDF.',
    Icons.workspace_premium_outlined,
    keywords: ['certificate', 'attend', 'pdf'],
  );
  static const Faq _notifications = Faq(
    'Why am I not getting reminders?',
    'Check Profile → Settings → Notifications and make sure Event '
        'Reminders are on. Also allow notifications for UniEvent 360 in '
        'your phone settings.',
    Icons.notifications_active_outlined,
    keywords: ['notification', 'reminder', 'alert'],
  );
  static const Faq _createEvent = Faq(
    'How do I create an event?',
    'Open Create Event, fill in the details, tickets and venue, then '
        'submit it for approval. An admin reviews it — you can follow the '
        'status in your dashboard.',
    Icons.add_circle_outline_rounded,
    keywords: ['create', 'event', 'organize', 'approval'],
  );
  static const Faq _approval = Faq(
    'How long does approval take?',
    'Admins usually review new events within one working day. If changes '
        'are needed you will get a note explaining what to fix.',
    Icons.hourglass_top_rounded,
    keywords: ['approval', 'approve', 'review', 'pending', 'rejected'],
  );
  static const Faq _scan = Faq(
    'How do I scan tickets?',
    'Open the Scanner tab, pick your assigned event and point the camera '
        'at the QR code. Green = valid, red = already used or invalid.',
    Icons.qr_code_scanner_rounded,
    keywords: ['scan', 'scanner', 'qr', 'camera'],
  );
  static const Faq _duty = Faq(
    'How do duty check-in and check-out work?',
    'On the Duty tab tap Check In when you arrive at the venue and Check '
        'Out when you leave. Your hours are saved automatically.',
    Icons.badge_outlined,
    keywords: ['duty', 'check in', 'check out', 'hours'],
  );
  static const Faq _inbox = Faq(
    'Where do user support chats go?',
    'Every Live Chat and issue report lands in Support Inbox (System menu). '
        'Reply there and mark the chat as resolved when you are done.',
    Icons.inbox_outlined,
    keywords: ['inbox', 'support', 'chat'],
  );

  /// Most useful questions first, per role.
  static List<Faq> faqsFor(UserRole role) => switch (role) {
    UserRole.student => const [
      _book,
      _certificate,
      _refund,
      _profile,
      _password,
      _notifications,
    ],
    UserRole.volunteer => const [
      _scan,
      _duty,
      _profile,
      _password,
      _notifications,
    ],
    UserRole.organizer => const [
      _createEvent,
      _approval,
      _refund,
      _profile,
      _password,
    ],
    UserRole.admin ||
    UserRole.superAdmin => const [_inbox, _approval, _profile, _password],
  };

  /// Case-insensitive search in question, answer and keywords.
  static List<Faq> searchFaqs(List<Faq> faqs, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return faqs;
    final words = q.split(RegExp(r'\s+'));
    return [
      for (final f in faqs)
        if (words.every(
          (w) =>
              f.question.toLowerCase().contains(w) ||
              f.answer.toLowerCase().contains(w) ||
              f.keywords.any((k) => k.contains(w)),
        ))
          f,
    ];
  }

  /// Ready-made openers shown in an empty chat (one tap → sent).
  static const List<String> quickTopics = [
    'I have a booking problem',
    'My payment failed',
    'I want a refund',
    'I need help with my account',
  ];

  /// Staff quick replies in the inbox composer.
  static const List<String> staffQuickReplies = [
    'Thanks for reaching out! Let me check that for you.',
    'Could you share the event name and your booking ID?',
    'This is fixed now — please try again.',
    'Glad we could help! Marking this as resolved.',
  ];

  /// Debug-preview agent: answers from the role's FAQs by keyword.
  static String autoReplyFor(String text, {UserRole role = UserRole.student}) {
    final t = text.toLowerCase();
    for (final f in faqsFor(role)) {
      if (f.keywords.any(t.contains)) return f.answer;
    }
    return 'Thanks! A support team member will look into this shortly. '
        'Could you share a few more details (event name, booking ID or a '
        'screenshot)?';
  }
}

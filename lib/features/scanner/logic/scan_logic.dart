import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/volunteer_models.dart';
import '../../../data/services/qr_crypto_service.dart';

/// M15 — what the gate shows after one scan.
enum ScanOutcome {
  valid('SUCCESS', 'Valid Entry'),
  fake('FAKE', 'Fake Ticket Detected'),
  tampered('TAMPERED', 'Tampered QR Code'),
  wrongEvent('WRONG EVENT', 'Wrong Event'),
  alreadyScanned('ALREADY SCANNED', 'Already Scanned'),
  cancelled('CANCELLED', 'Ticket Cancelled'),
  offline('OFFLINE', 'Internet required for scanning');

  const ScanOutcome(this.headline, this.title);

  final String headline;
  final String title;

  bool get isValid => this == valid;

  /// Stored result (`scans.result`). Offline scans are never stored.
  ScanResult? get result => switch (this) {
    valid => ScanResult.valid,
    fake => ScanResult.fake,
    tampered => ScanResult.tampered,
    wrongEvent => ScanResult.wrongEvent,
    alreadyScanned => ScanResult.alreadyScanned,
    cancelled => ScanResult.cancelled,
    offline => null,
  };
}

/// The result card of one scan.
class ScanVerdict {
  const ScanVerdict(this.outcome, {required this.at, this.ticket, this.note});

  final ScanOutcome outcome;
  final DateTime at;
  final TicketModel? ticket;

  /// "Already used at Gate 1 – 3:12 PM", "Ticket is for …".
  final String? note;

  /// "Valid Entry – Ahmer Ali – General Tier".
  String get message {
    final t = ticket;
    return switch (outcome) {
      ScanOutcome.valid when t != null =>
        'Valid Entry – ${t.holderName} – ${t.tierName} Tier',
      ScanOutcome.alreadyScanned ||
      ScanOutcome.wrongEvent when note != null => note!,
      ScanOutcome.cancelled when t != null =>
        '${t.holderName}’s ticket was ${t.status.label.toLowerCase()}',
      _ => outcome.title,
    };
  }
}

/// What the volunteer typed in Manual Entry.
enum ManualKind { bookingCode, ticketId, qr }

class ManualCode {
  const ManualCode(this.kind, this.value, {this.seat});

  final ManualKind kind;
  final String value;

  /// From `UE2510254789-2` → 2.
  final int? seat;
}

/// History filter chips.
enum ScanFilter {
  all('All'),
  valid('Valid'),
  rejected('Rejected');

  const ScanFilter(this.label);
  final String label;
}

/// History range dropdown.
enum ScanRange {
  today('Today'),
  recent('Last 50');

  const ScanRange(this.label);
  final String label;
}

/// One "Today, 3 PM" block of the history.
class ScanGroup {
  const ScanGroup(this.label, this.scans);

  final String label;
  final List<ScanModel> scans;
}

class ScanTotals {
  const ScanTotals({required this.total, required this.valid});

  final int total;
  final int valid;

  int get rejected => total - valid;
}

/// Ignores the same QR for [window] (the camera reads it many times a
/// second).
class ScanDebouncer {
  ScanDebouncer({this.window = ScanLogic.debounce});

  final Duration window;
  String? _last;
  DateTime? _at;

  bool accept(String raw, DateTime now) {
    final at = _at;
    if (raw == _last && at != null && now.difference(at) < window) {
      return false;
    }
    _last = raw;
    _at = now;
    return true;
  }
}

/// Pure rules of the gate scanner (unit-tested).
abstract final class ScanLogic {
  /// Scanning opens one hour before the event starts.
  static const Duration leadTime = Duration(hours: 1);
  static const Duration debounce = Duration(seconds: 3);
  static const Duration resultTime = Duration(milliseconds: 2500);
  static const int historyLimit = 50;
  static const int recentLimit = 5;
  static const int manualMatches = 10;

  static final RegExp _booking = RegExp(r'^(UE\d{10})(?:-(\d{1,2}))?$');
  static final RegExp _ticketId = RegExp(r'^[A-Za-z0-9-]{4,80}_\d{1,2}$');

  /// Start Scanning on/off + the reason when off.
  static (bool, String?) canScan(EventModel e, DateTime now) {
    switch (e.status) {
      case EventStatus.approved || EventStatus.postponed:
        break;
      case EventStatus.cancelled:
        return (false, 'This event was cancelled.');
      case EventStatus.completed:
        return (false, 'This event has ended.');
      default:
        return (false, 'This event is not live.');
    }
    final opens = e.startAt.subtract(leadTime);
    if (now.isBefore(opens)) {
      return (
        false,
        'Scanning opens at ${Formatters.time(opens)}, '
            '${Formatters.date(opens)}.',
      );
    }
    if (!now.isBefore(e.endAt)) return (false, 'This event has ended.');
    return (true, null);
  }

  /// A QR that failed to open.
  static ScanOutcome decodeFailure(QrStatus s) =>
      s == QrStatus.badSignature ? ScanOutcome.tampered : ScanOutcome.fake;

  /// The ticket read inside the transaction decides.
  static ScanOutcome decide(TicketModel? t, String eventId) {
    if (t == null) return ScanOutcome.fake;
    if (t.eventId != eventId) return ScanOutcome.wrongEvent;
    return switch (t.status) {
      TicketStatus.active => ScanOutcome.valid,
      TicketStatus.used => ScanOutcome.alreadyScanned,
      TicketStatus.cancelled || TicketStatus.refunded => ScanOutcome.cancelled,
    };
  }

  /// "Already used at Gate 1 – 3:12 PM".
  static String usedNote(TicketModel t) {
    final at = t.usedAt;
    final gate = t.usedGate ?? 'another gate';
    return at == null
        ? 'Already used at $gate'
        : 'Already used at $gate – ${Formatters.time(at)}';
  }

  static String wrongEventNote(String? title) => title == null || title.isEmpty
      ? 'Ticket is for another event'
      : 'Ticket is for $title';

  /// `UE2510254789-1`.
  static String ticketCode(TicketModel t) => '${t.bookingCode}-${t.seat}';

  /// PKT hour key of `stats/live.hourly` ("09", "14").
  static String hourKey(DateTime at) =>
      DateUtilsX.toPkt(at).hour.toString().padLeft(2, '0');

  /// Booking code (`#UE2510254789`, `UE2510254789-2`), a ticket id, or a
  /// pasted QR text. Null = not a valid code.
  static ManualCode? parseManual(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    if (text.startsWith(QrCryptoService.prefix)) {
      return ManualCode(ManualKind.qr, text);
    }
    final code = text.replaceFirst('#', '').toUpperCase();
    final m = _booking.firstMatch(code);
    if (m != null) {
      final seat = int.tryParse(m.group(2) ?? '');
      if (seat == 0) return null;
      return ManualCode(ManualKind.bookingCode, m.group(1)!, seat: seat);
    }
    if (_ticketId.hasMatch(text)) return ManualCode(ManualKind.ticketId, text);
    return null;
  }

  /// The duty to show on the dashboard: one running now (or opening
  /// within [leadTime]) first, else the soonest upcoming. Ended = hidden.
  static List<VolunteerAssignment> upcoming(
    Iterable<VolunteerAssignment> all,
    DateTime now,
  ) {
    final list = [
      for (final a in all)
        if (a.isActive && a.eventEndAt.isAfter(now)) a,
    ];
    list.sort((a, b) {
      final c = a.eventStartAt.compareTo(b.eventStartAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return list;
  }

  static List<ScanModel> filter(
    Iterable<ScanModel> scans,
    ScanFilter f,
    ScanRange r,
    DateTime now,
  ) => [
    for (final s in scans)
      if ((r == ScanRange.recent || DateUtilsX.isSamePktDay(s.at, now)) &&
          switch (f) {
            ScanFilter.all => true,
            ScanFilter.valid => s.result.isValid,
            ScanFilter.rejected => !s.result.isValid,
          })
        s,
  ];

  static ScanTotals totals(Iterable<ScanModel> scans) {
    var total = 0, valid = 0;
    for (final s in scans) {
      total++;
      if (s.result.isValid) valid++;
    }
    return ScanTotals(total: total, valid: valid);
  }

  /// Newest first, one block per PKT hour: "Today, 3 PM",
  /// "Yesterday, 2 PM", "Nov 3, 1 PM".
  static List<ScanGroup> groupByHour(List<ScanModel> scans, DateTime now) {
    final sorted = [...scans]
      ..sort((a, b) {
        final c = b.at.compareTo(a.at);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    final groups = <ScanGroup>[];
    String? key;
    for (final s in sorted) {
      final p = DateUtilsX.toPkt(s.at);
      final k = '${DateUtilsX.dayKey(s.at)}-${p.hour}';
      if (k != key) {
        key = k;
        groups.add(ScanGroup(_hourLabel(s.at, now), []));
      }
      groups.last.scans.add(s);
    }
    return groups;
  }

  static String _hourLabel(DateTime at, DateTime now) {
    final h = DateUtilsX.toPkt(at).hour;
    final hour = '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'AM' : 'PM'}';
    if (DateUtilsX.isSamePktDay(at, now)) return 'Today, $hour';
    if (DateUtilsX.isSamePktDay(at, now.subtract(const Duration(days: 1)))) {
      return 'Yesterday, $hour';
    }
    final d = Formatters.date(at);
    return '${d.substring(0, d.lastIndexOf(','))}, $hour';
  }

  /// Short chip text of a stored result.
  static String chip(ScanResult r) => switch (r) {
    ScanResult.valid => 'Valid Entry',
    ScanResult.alreadyScanned => 'Already Scanned',
    ScanResult.fake => 'Fake',
    ScanResult.tampered => 'Tampered',
    ScanResult.wrongEvent => 'Wrong Event',
    ScanResult.cancelled => 'Cancelled',
  };
}

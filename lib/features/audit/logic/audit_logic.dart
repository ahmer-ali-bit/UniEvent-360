import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:intl/intl.dart';

import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/audit_log_model.dart';
import '../../analytics/logic/analytics_logic.dart';

/// M30 — what kind of change a log is (icon, colour, "Action Type" pill).
enum AuditKind {
  promotion('Promotion'),
  demotion('Demotion'),
  scope('Scope'),
  approval('Approval'),
  rejection('Rejection'),
  refund('Refund'),
  cancellation('Cancellation'),
  deactivation('Deactivation'),
  reactivation('Reactivation'),
  account('Account'),
  venue('Venue'),
  settings('Settings'),
  completion('Completion');

  const AuditKind(this.label);
  final String label;
}

/// Date range filter of the timeline.
enum AuditSpan {
  today('Today', 'today'),
  last7('Last 7 days', 'in the last 7 days'),
  thisMonth('This month', 'this month'),
  last30('Last 30 days', 'in the last 30 days'),
  allTime('All time', 'in total'),
  custom('Custom range', 'in this range');

  const AuditSpan(this.label, this.phrase);
  final String label;

  /// "2,345 logged events [phrase]".
  final String phrase;
}

enum AuditSearchKind { none, name, id }

/// Search box text → name prefix (`targetNameLower`) or exact target id.
class AuditSearch {
  const AuditSearch(this.kind, this.value);

  final AuditSearchKind kind;
  final String value;

  static const none = AuditSearch(AuditSearchKind.none, '');

  static final _id = RegExp(r'^[A-Za-z0-9_-]{16,}$');

  factory AuditSearch.parse(String raw) {
    final q = raw.trim();
    if (q.isEmpty) return none;
    if (_id.hasMatch(q)) return AuditSearch(AuditSearchKind.id, q);
    return AuditSearch(AuditSearchKind.name, q.toLowerCase());
  }

  String get label => switch (kind) {
    AuditSearchKind.none => '',
    AuditSearchKind.name => 'Target name starts with "$value"',
    AuditSearchKind.id => 'Target ID is $value',
  };

  @override
  bool operator ==(Object other) =>
      other is AuditSearch && other.kind == kind && other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);
}

/// Action + actor + date range + search. Every part combines.
class AuditFilter {
  const AuditFilter({
    this.action,
    this.actor,
    this.span = AuditSpan.thisMonth,
    this.from,
    this.to,
    this.search = AuditSearch.none,
  });

  final AuditAction? action;
  final AuditActor? actor;
  final AuditSpan span;

  /// Custom range: first and last PKT day (date part only).
  final DateTime? from;
  final DateTime? to;
  final AuditSearch search;

  bool get searching => search.kind != AuditSearchKind.none;

  /// Action or actor picked (the count says "matching").
  bool get narrowed => action != null || actor != null;

  AuditFilter withAction(AuditAction? a) => AuditFilter(
    action: a,
    actor: actor,
    span: span,
    from: from,
    to: to,
    search: search,
  );

  AuditFilter withActor(AuditActor? a) => AuditFilter(
    action: action,
    actor: a,
    span: span,
    from: from,
    to: to,
    search: search,
  );

  AuditFilter withSpan(AuditSpan s, {DateTime? from, DateTime? to}) =>
      AuditFilter(
        action: action,
        actor: actor,
        span: s,
        from: s == AuditSpan.custom ? from : null,
        to: s == AuditSpan.custom ? to : null,
        search: search,
      );

  AuditFilter withSearch(AuditSearch s) => AuditFilter(
    action: action,
    actor: actor,
    span: span,
    from: from,
    to: to,
    search: s,
  );

  /// Real instants: `start` inclusive, `end` exclusive (null = open).
  ({DateTime? start, DateTime? end}) window(DateTime now) {
    final today = DateUtilsX.startOfDayPkt(now);
    final p = DateUtilsX.nowPkt(now);
    switch (span) {
      case AuditSpan.today:
        return (start: today, end: null);
      case AuditSpan.last7:
        return (start: today.subtract(const Duration(days: 6)), end: null);
      case AuditSpan.thisMonth:
        return (start: DateUtilsX.fromPkt(p.year, p.month, 1), end: null);
      case AuditSpan.last30:
        return (start: today.subtract(const Duration(days: 29)), end: null);
      case AuditSpan.allTime:
        return (start: null, end: null);
      case AuditSpan.custom:
        final f = from;
        final t = to;
        if (f == null || t == null) return (start: null, end: null);
        return (
          start: DateUtilsX.fromPkt(f.year, f.month, f.day),
          end: DateUtilsX.fromPkt(t.year, t.month, t.day + 1),
        );
    }
  }

  /// "Oct 1, 2026 - Oct 26, 2026" for the Date range field.
  String rangeLabel(DateTime now) {
    if (span == AuditSpan.allTime) return 'All time';
    final w = window(now);
    final start = w.start;
    if (start == null) return span.label;
    final end = w.end?.subtract(const Duration(minutes: 1)) ?? now;
    if (DateUtilsX.isSamePktDay(start, end)) return Formatters.date(start);
    return '${Formatters.date(start)} - ${Formatters.date(end)}';
  }

  @override
  bool operator ==(Object other) =>
      other is AuditFilter &&
      other.action == action &&
      other.actor?.uid == actor?.uid &&
      other.span == span &&
      other.from == from &&
      other.to == to &&
      other.search == search;

  @override
  int get hashCode => Object.hash(action, actor?.uid, span, from, to, search);
}

/// One row of the "Changes (Diff View)" table.
class AuditChange {
  const AuditChange(this.field, this.oldValue, this.newValue);
  final String field;
  final String oldValue;
  final String newValue;
}

/// M30 — pure helpers: titles, sentences, diff, CSV.
abstract final class AuditLogic {
  /// Max logs in one CSV / PDF export (reads stay small on Spark).
  static const exportCap = 1000;

  static const _skipKeys = {'updatedAt', 'updatedBy'};

  static UserRole _role(Object? v) => UserRole.fromValue(v is String ? v : '');

  static bool _sameRole(AuditLogModel l) => '${l.oldValue}' == '${l.newValue}';

  /// Volunteer assigned / released by an organizer (M16).
  static bool _duty(AuditLogModel l) =>
      l.action == AuditAction.roleChanged && l.meta['eventId'] != null;

  static AuditKind kind(AuditLogModel l) => switch (l.action) {
    AuditAction.roleChanged when _sameRole(l) => AuditKind.scope,
    AuditAction.roleChanged =>
      _role(l.newValue).rank > _role(l.oldValue).rank
          ? AuditKind.promotion
          : AuditKind.demotion,
    AuditAction.userDeactivated ||
    AuditAction.venueDeactivated => AuditKind.deactivation,
    AuditAction.userReactivated => AuditKind.reactivation,
    AuditAction.accountCreated => AuditKind.account,
    AuditAction.eventApproved ||
    AuditAction.postponeApproved => AuditKind.approval,
    AuditAction.eventRejected ||
    AuditAction.changeDeclined => AuditKind.rejection,
    AuditAction.cancelApproved ||
    AuditAction.bookingCancelled => AuditKind.cancellation,
    AuditAction.refundProcessed => AuditKind.refund,
    AuditAction.eventCompleted => AuditKind.completion,
    AuditAction.venueCreated || AuditAction.venueUpdated => AuditKind.venue,
    AuditAction.settingsChanged ||
    AuditAction.paymentModeChanged ||
    AuditAction.reportExported => AuditKind.settings,
  };

  static String title(AuditLogModel l) {
    if (l.action == AuditAction.roleChanged) {
      if (_duty(l)) {
        return kind(l) == AuditKind.promotion
            ? 'Volunteer Assigned'
            : 'Volunteer Released';
      }
      return switch (kind(l)) {
        AuditKind.scope => 'Admin Scope Updated',
        AuditKind.promotion => '${_role(l.newValue).label} Promotion',
        _ => 'Role Demotion',
      };
    }
    return switch (l.action) {
      AuditAction.eventApproved => 'Event Approval',
      AuditAction.eventRejected => 'Event Rejection',
      AuditAction.postponeApproved => 'Postpone Approval',
      AuditAction.cancelApproved => 'Event Cancellation',
      AuditAction.changeDeclined => 'Change Request Declined',
      AuditAction.eventCompleted => 'Event Completed',
      AuditAction.refundProcessed => 'Refund Processed',
      AuditAction.bookingCancelled => 'Booking Cancellation',
      AuditAction.venueCreated => 'Venue Added',
      AuditAction.venueUpdated => 'Venue Updated',
      AuditAction.venueDeactivated => 'Venue Deactivation',
      AuditAction.userDeactivated => 'User Deactivation',
      AuditAction.userReactivated => 'User Reactivation',
      AuditAction.accountCreated => 'Account Created',
      AuditAction.settingsChanged => 'Settings Changed',
      AuditAction.paymentModeChanged => 'Payment Mode Changed',
      AuditAction.reportExported => 'Report Exported',
      AuditAction.roleChanged => l.action.label,
    };
  }

  /// "actor → [verb] target".
  static String verb(AuditLogModel l) {
    if (l.action == AuditAction.roleChanged) {
      if (_duty(l)) {
        return kind(l) == AuditKind.promotion
            ? 'assigned as volunteer'
            : 'released from duty';
      }
      return switch (kind(l)) {
        AuditKind.scope => 'updated the scope of',
        AuditKind.promotion => 'promoted',
        _ => 'demoted',
      };
    }
    return switch (l.action) {
      AuditAction.accountCreated => 'created an account for',
      AuditAction.eventApproved => 'approved',
      AuditAction.eventRejected => 'rejected',
      AuditAction.postponeApproved => 'approved postponing',
      AuditAction.cancelApproved => 'approved cancelling',
      AuditAction.changeDeclined => 'declined the change request of',
      AuditAction.eventCompleted => 'completed',
      AuditAction.refundProcessed => 'refunded',
      AuditAction.bookingCancelled => 'cancelled the booking of',
      AuditAction.venueCreated => 'added venue',
      AuditAction.venueUpdated => 'updated venue',
      AuditAction.venueDeactivated => 'deactivated venue',
      AuditAction.userDeactivated => 'deactivated user',
      AuditAction.userReactivated => 'reactivated user',
      AuditAction.settingsChanged ||
      AuditAction.paymentModeChanged => 'changed',
      AuditAction.reportExported => 'exported',
      AuditAction.roleChanged => 'changed',
    };
  }

  /// Role labels: "Student → Admin".
  static String _roles(AuditLogModel l) =>
      '${_role(l.oldValue).label} → ${_role(l.newValue).label}';

  /// The card's 3rd line: label + value (null = nothing to add).
  static (String, String)? detail(AuditLogModel l) {
    final reason = l.reason;
    switch (l.action) {
      case AuditAction.roleChanged:
        if (_sameRole(l)) {
          return ('Scope', (reason ?? '').replaceFirst('Scope: ', ''));
        }
        return ('Role', _roles(l));
      case AuditAction.accountCreated:
        return ('Role', _role(l.newValue).label);
      case AuditAction.refundProcessed:
        return ('Amount', Formatters.currency(_num(l.meta['amount'])));
      case AuditAction.postponeApproved:
        return (
          'Date',
          '${_date(l.oldValue, short: true)} → ${_date(l.newValue, short: true)}',
        );
      case AuditAction.paymentModeChanged:
        return (
          'Mode',
          '${PaymentMode.fromValue('${l.oldValue}').label} → '
              '${PaymentMode.fromValue('${l.newValue}').label}',
        );
      case AuditAction.settingsChanged:
      case AuditAction.venueUpdated:
        final fields = [for (final c in diff(l)) c.field];
        return fields.isEmpty ? null : ('Changed', fields.join(', '));
      case AuditAction.venueCreated:
        return ('Capacity', '${_num(l.meta['capacity'])} seats');
      case AuditAction.reportExported:
        final n = l.newValue;
        if (n is! Map) return ('Target', 'Report');
        return ('Format', '${value(n['format'])} · ${value(n['rows'])} rows');
      case AuditAction.eventCompleted:
        return l.meta['auto'] == true
            ? ('Mode', 'Completed automatically')
            : ('Target', 'Event');
      default:
        if (reason != null) return ('Reason', reason);
        return ('Target', _humanize(l.targetType));
    }
  }

  /// Full sentence for the "Description" row.
  static String description(AuditLogModel l) {
    final base = '${l.actorName} ${verb(l)} ${l.targetName}';
    final role = switch (kind(l)) {
      AuditKind.promotion || AuditKind.demotion =>
        ' from ${_role(l.oldValue).label} to ${_role(l.newValue).label}',
      _ => '',
    };
    final reason = l.reason;
    return reason == null ? '$base$role.' : '$base$role. Reason: $reason';
  }

  /// "Changes (Diff View)" rows from oldValue / newValue (+ meta).
  static List<AuditChange> diff(AuditLogModel l) {
    final o = l.oldValue;
    final n = l.newValue;
    if (o is Map || n is Map) {
      final a = o is Map ? o : const {};
      final b = n is Map ? n : const {};
      final keys = {...a.keys, ...b.keys}.map((k) => '$k').toList()..sort();
      return [
        for (final k in keys)
          if (!_skipKeys.contains(k) && value(a[k]) != value(b[k]))
            AuditChange(_humanize(k), value(a[k]), value(b[k])),
      ];
    }
    switch (l.action) {
      case AuditAction.roleChanged:
        if (_sameRole(l)) {
          final code = l.meta['scopeCode'];
          return code == null ? const [] : [AuditChange('Scope', '—', '$code')];
        }
        return [
          AuditChange('Role', _role(o).label, _role(n).label),
          if (l.meta['eventId'] case final e?)
            AuditChange('Event ID', '—', '$e'),
        ];
      case AuditAction.accountCreated:
        return [AuditChange('Role', '—', _role(n).label)];
      case AuditAction.userDeactivated:
      case AuditAction.userReactivated:
        return [AuditChange('Status', _active(o), _active(n))];
      case AuditAction.postponeApproved:
        return [AuditChange('Start time', _date(o), _date(n))];
      case AuditAction.changeDeclined:
        return [
          AuditChange(
            'Change request',
            PendingChangeType.fromValue('$o').label,
            'Declined',
          ),
        ];
      case AuditAction.refundProcessed:
      case AuditAction.bookingCancelled:
        return [
          AuditChange(
            'Booking status',
            BookingStatus.fromValue('$o').label,
            BookingStatus.fromValue('$n').label,
          ),
          AuditChange('Seats', '—', value(l.meta['seats'])),
          if (l.action == AuditAction.refundProcessed)
            AuditChange(
              'Refund',
              '—',
              Formatters.currency(_num(l.meta['amount'])),
            ),
        ];
      case AuditAction.paymentModeChanged:
        return [
          AuditChange(
            'Payment mode',
            PaymentMode.fromValue('$o').label,
            PaymentMode.fromValue('$n').label,
          ),
        ];
      case AuditAction.venueCreated:
        return [
          AuditChange('Capacity', '—', value(l.meta['capacity'])),
          AuditChange('Campus', '—', value(l.meta['campus'])),
        ];
      case AuditAction.venueUpdated:
      case AuditAction.venueDeactivated:
        final fields = l.meta['fields'];
        return [
          if (fields is List)
            for (final f in fields)
              AuditChange(_humanize('$f'), '—', 'Updated'),
        ];
      default:
        if (o == null && n == null) return const [];
        return [
          AuditChange(
            'Status',
            EventStatus.fromValue('$o').label,
            EventStatus.fromValue('$n').label,
          ),
        ];
    }
  }

  static num _num(Object? v) => v is num ? v : 0;

  static String _active(Object? v) => v == true ? 'Active' : 'Deactivated';

  static String _date(Object? v, {bool short = false}) {
    final d = switch (v) {
      final Timestamp t => t.toDate(),
      final DateTime d => d,
      _ => null,
    };
    if (d == null) return '—';
    return short ? Formatters.date(d) : Formatters.dateTime(d);
  }

  /// Any stored value as short readable text.
  static String value(Object? v) {
    final s = switch (v) {
      null => '—',
      final Timestamp t => Formatters.dateTime(t.toDate()),
      final DateTime d => Formatters.dateTime(d),
      final bool b => b ? 'Yes' : 'No',
      final num n => Formatters.number(n),
      final Map m =>
        m.entries.map((e) => '${e.key}: ${value(e.value)}').join(', '),
      final List l => l.map(value).join(', '),
      _ => '$v'.trim(),
    };
    if (s.isEmpty) return '—';
    return s.length > 120 ? '${s.substring(0, 117)}...' : s;
  }

  /// `holdMinutes` → "Hold minutes".
  static String _humanize(String key) {
    if (key.isEmpty) return '—';
    final spaced = key.replaceAllMapped(
      RegExp('([a-z0-9])([A-Z])'),
      (m) => '${m[1]} ${m[2]!.toLowerCase()}',
    );
    return spaced[0].toUpperCase() + spaced.substring(1);
  }

  /// "Oct 25, 2026 at 3:45 PM".
  static String when(DateTime d) =>
      '${Formatters.date(d)} at ${Formatters.time(d)}';

  /// Phone tiles: `20 Oct · 9:00 AM`.
  static String whenShort(DateTime d) =>
      '${DateFormat('d MMM').format(DateUtilsX.toPkt(d))} · '
      '${Formatters.time(d)}';

  static String device(AuditLogModel l) => switch (l.meta['device']) {
    final String d when d.isNotEmpty => d,
    _ => 'Not recorded',
  };

  /// Email kept in the log (user actions) — the target's.
  static String? targetEmail(AuditLogModel l) => switch (l.meta['email']) {
    final String e when e.isNotEmpty => e,
    _ => null,
  };

  static String csv(List<AuditLogModel> logs) => AnalyticsLogic.csv([
    [
      'Event ID',
      'Time (PKT)',
      'Action',
      'Type',
      'Actor',
      'Actor role',
      'Target',
      'Target type',
      'Target ID',
      'Old value',
      'New value',
      'Reason',
      'Device',
    ],
    for (final l in logs)
      [
        l.id,
        DateUtilsX.toPkt(l.createdAt).toIso8601String().substring(0, 19),
        title(l),
        kind(l).label,
        l.actorName,
        l.actorRole.label,
        l.targetName,
        l.targetType,
        l.targetId,
        value(l.oldValue),
        value(l.newValue),
        l.reason ?? '',
        device(l),
      ],
  ]);

  static String fileName(DateTime at, String ext) =>
      'unievent-audit-logs-${DateUtilsX.dayKey(at)}.$ext';
}

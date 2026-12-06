import 'package:intl/intl.dart';

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/export_models.dart';
import '../../../data/models/stats_models.dart';
import '../../audit/logic/audit_logic.dart';
import 'export_logic.dart';

/// KPIs + blocks + a note on how the numbers were made.
class ReportBody {
  const ReportBody(this.kpis, this.blocks, [this.note]);

  final List<DocKpi> kpis;
  final List<DocBlock> blocks;
  final String? note;
}

/// M33 — one strategy per report type: which sources it reads and how
/// the raw documents become a [ReportDoc].
sealed class ReportBuilder {
  const ReportBuilder();

  static ReportBuilder of(ExportType t) => switch (t) {
    ExportType.financial => const FinancialReport(),
    ExportType.events => const EventSummaryReport(),
    ExportType.users => const UserActivityReport(),
    ExportType.departments => const DepartmentReport(),
    ExportType.volunteers => const VolunteerReport(),
    ExportType.audit => const AuditReport(),
  };

  ExportType get type;

  Set<ExportSource> sources(ExportFilters f);

  ReportBody body(ExportData d, DateTime at);

  ReportDoc build(ExportData d, {required String by, required DateTime at}) {
    final b = body(d, at);
    return ReportDoc(
      type: type,
      range: d.query.window.label,
      scope: ExportLogic.scope(type, d.query.filters),
      generatedBy: by,
      generatedAt: at,
      kpis: b.kpis,
      blocks: b.blocks,
      warning: warning(d.truncated),
      note: b.note,
    );
  }

  static String? warning(Set<ExportSource> truncated) {
    if (truncated.isEmpty) return null;
    final names = [
      for (final s in ExportSource.values)
        if (truncated.contains(s)) _sourceName(s),
    ].join(', ');
    return 'Report truncated: only the first '
        '${Formatters.number(ExportLogic.cap)} $names in this range were '
        'used. Narrow the date range for complete numbers.';
  }

  static String _sourceName(ExportSource s) => switch (s) {
    ExportSource.bookings => 'bookings',
    ExportSource.events => 'events',
    ExportSource.users => 'new users',
    ExportSource.daily => 'days',
    ExportSource.assignments => 'duty assignments',
    ExportSource.logs => 'audit logs',
    ExportSource.departmentUsers => 'departments',
  };

  // ───────────────────────── Shared helpers ─────────────────────────

  /// Event filters (an unknown event only passes without filters).
  static bool matches(EventModel? e, ExportFilters f) {
    if (e == null) return f.isEmpty;
    if (f.departments.isNotEmpty && !f.departments.contains(e.departmentCode)) {
      return false;
    }
    if (f.categories.isNotEmpty && !f.categories.contains(e.category)) {
      return false;
    }
    if (f.organizers.isNotEmpty && !f.organizers.containsKey(e.organizerId)) {
      return false;
    }
    return true;
  }

  static List<EventModel> events(ExportData d) => [
    for (final e in d.inRange)
      if (matches(e, d.query.filters)) e,
  ];

  static List<BookingModel> bookings(ExportData d) => [
    for (final b in d.bookings)
      if (matches(d.events[b.eventId], d.query.filters)) b,
  ];

  /// Trend buckets of the window: PKT days, or months after 62 days.
  static List<(String, String)> buckets(ExportWindow w) {
    final out = <(String, String)>[];
    if (ExportLogic.monthly(w)) {
      var m = DateUtilsX.toPkt(w.start);
      final last = DateUtilsX.toPkt(w.lastDay);
      while (m.year < last.year ||
          (m.year == last.year && m.month <= last.month)) {
        final at = DateUtilsX.fromPkt(m.year, m.month, 1);
        out.add((DateUtilsX.monthKey(at), DateFormat('MMM y').format(m)));
        m = DateTime.utc(m.year, m.month + 1);
      }
      return out;
    }
    for (
      var d = w.start;
      d.isBefore(w.end);
      d = d.add(const Duration(days: 1))
    ) {
      out.add((
        DateUtilsX.dayKey(d),
        DateFormat('MMM d').format(DateUtilsX.toPkt(d)),
      ));
    }
    return out;
  }

  static String bucketOf(DateTime instant, ExportWindow w) =>
      ExportLogic.monthly(w)
      ? DateUtilsX.monthKey(instant)
      : DateUtilsX.dayKey(instant);

  static String dailyBucket(DailyStats s, ExportWindow w) =>
      ExportLogic.monthly(w) && s.date.length >= 6
      ? s.date.substring(0, 6)
      : s.date;

  static double? ratio(num part, num whole) => whole <= 0 ? null : part / whole;

  /// Map → rows sorted by value DESC, then label.
  static List<(String, num)> ranked(Map<String, num> m, {int? take}) {
    final list =
        [
          for (final e in m.entries)
            if (e.value != 0) (e.key, e.value),
        ]..sort((a, b) {
          final c = b.$2.compareTo(a.$2);
          return c != 0 ? c : a.$1.compareTo(b.$1);
        });
    return take == null || list.length <= take ? list : list.sublist(0, take);
  }

  static String rating(EventModel e) => e.counters.ratingCount == 0
      ? '—'
      : '${e.counters.averageRating.toStringAsFixed(1)} (${e.counters.ratingCount})';
}

/// Booking money split by mode.
class _Money {
  int live = 0;
  int cash = 0;
  int sandbox = 0;
  int refunds = 0;
  int count = 0;

  int get revenue => live + cash;
  int get net => revenue - refunds;
  int get gross => live + cash + sandbox;

  void add(BookingModel b) {
    switch (b.paymentMode) {
      case PaymentMode.live:
        live += b.total;
      case PaymentMode.offline:
        cash += b.total;
      case PaymentMode.sandbox:
        sandbox += b.total;
    }
    refunds += b.refundedAmount;
    count++;
  }

  void addDaily(DailyStats s) {
    live += s.revenueLive;
    cash += s.revenueCash;
    sandbox += s.revenueSandbox;
    refunds += s.refunds;
    count += s.bookings;
  }
}

// ───────────────────────── Financial ─────────────────────────

class FinancialReport extends ReportBuilder {
  const FinancialReport();

  @override
  ExportType get type => ExportType.financial;

  /// Without filters the totals come from the daily counters (exactly the
  /// dashboards' numbers); filtered totals need the bookings.
  @override
  Set<ExportSource> sources(ExportFilters f) => {
    ExportSource.bookings,
    if (f.isEmpty) ExportSource.daily,
  };

  @override
  ReportBody body(ExportData d, DateTime at) {
    final w = d.query.window;
    final useDaily = d.query.filters.isEmpty;
    final list = ReportBuilder.bookings(d);
    final total = _Money();
    final trend = {for (final b in ReportBuilder.buckets(w)) b.$1: _Money()};
    if (useDaily) {
      for (final s in d.daily) {
        total.addDaily(s);
        trend[ReportBuilder.dailyBucket(s, w)]?.addDaily(s);
      }
    }
    final methods = <PaymentMethod, _Money>{};
    final depts = <String, _Money>{};
    final deptEvents = <String, Set<String>>{};
    final byEvent = <String, _Money>{};
    for (final b in list) {
      if (!useDaily) {
        total.add(b);
        trend[ReportBuilder.bucketOf(b.createdAt, w)]?.add(b);
      }
      methods.putIfAbsent(b.paymentMethod, _Money.new).add(b);
      final dept = ExportLogic.departmentLabel(
        d.events[b.eventId]?.departmentCode,
      );
      depts.putIfAbsent(dept, _Money.new).add(b);
      deptEvents.putIfAbsent(dept, () => {}).add(b.eventId);
      byEvent.putIfAbsent(b.eventId, _Money.new).add(b);
    }
    final methodSum = methods.values.fold(0, (s, m) => s + m.gross);
    final labels = ReportBuilder.buckets(w);
    final real = [for (final l in labels) trend[l.$1]!.revenue];
    final testOnly =
        real.every((v) => v == 0) && trend.values.any((m) => m.sandbox > 0);
    final monthly = ExportLogic.monthly(w);
    final top = byEvent.entries.toList()
      ..sort((a, b) {
        var c = b.value.revenue.compareTo(a.value.revenue);
        if (c != 0) return c;
        c = b.value.sandbox.compareTo(a.value.sandbox);
        if (c != 0) return c;
        c = b.value.count.compareTo(a.value.count);
        if (c != 0) return c;
        return (d.events[a.key]?.title ?? a.key).compareTo(
          d.events[b.key]?.title ?? b.key,
        );
      });
    return ReportBody(
      [
        DocKpi('Revenue (live + cash)', total.revenue, kind: DocKind.money),
        DocKpi('Refunds', total.refunds, kind: DocKind.money),
        DocKpi('Net revenue', total.net, kind: DocKind.money),
        DocKpi('Sandbox (test)', total.sandbox, kind: DocKind.money),
        DocKpi('Bookings', total.count),
      ],
      [
        DocBars(
          'Revenue by payment mode',
          kind: DocKind.money,
          items: [
            ('Live (online)', total.live),
            ('Cash (walk-in)', total.cash),
            ('Sandbox (test)', total.sandbox),
          ],
        ),
        DocTable(
          'Payment methods breakdown',
          columns: const [
            DocColumn('Method', flex: 1.6),
            DocColumn('Bookings', kind: DocKind.number),
            DocColumn('Amount', kind: DocKind.money, flex: 1.3),
            DocColumn('Refunds', kind: DocKind.money, flex: 1.2),
            DocColumn('Share', kind: DocKind.percent),
          ],
          rows: [
            for (final e
                in methods.entries.toList()..sort((a, b) {
                  final c = b.value.gross.compareTo(a.value.gross);
                  return c != 0 ? c : a.key.label.compareTo(b.key.label);
                }))
              [
                e.key.label,
                e.value.count,
                e.value.gross,
                e.value.refunds,
                ReportBuilder.ratio(e.value.gross, methodSum),
              ],
          ],
        ),
        DocTable(
          'Department-wise financials',
          columns: const [
            DocColumn('Department', flex: 2.2),
            DocColumn('Events', kind: DocKind.number, flex: 0.8),
            DocColumn('Bookings', kind: DocKind.number),
            DocColumn('Revenue', kind: DocKind.money, flex: 1.3),
            DocColumn('Refunds', kind: DocKind.money, flex: 1.2),
            DocColumn('Sandbox', kind: DocKind.money, flex: 1.2),
          ],
          rows: [
            for (final e
                in depts.entries.toList()..sort((a, b) {
                  final c = b.value.revenue.compareTo(a.value.revenue);
                  return c != 0 ? c : a.key.compareTo(b.key);
                }))
              [
                e.key,
                deptEvents[e.key]?.length ?? 0,
                e.value.count,
                e.value.revenue,
                e.value.refunds,
                e.value.sandbox,
              ],
          ],
        ),
        DocChart(
          '${monthly ? 'Monthly' : 'Daily'} revenue trend'
          '${testOnly ? ' (sandbox test money)' : ''}',
          labels: [for (final l in labels) l.$2],
          values: [
            for (final l in labels)
              testOnly ? trend[l.$1]!.sandbox : trend[l.$1]!.revenue,
          ],
        ),
        DocTable(
          monthly ? 'Monthly revenue' : 'Daily revenue',
          columns: const [
            DocColumn('Date', flex: 1.2),
            DocColumn('Live', kind: DocKind.money),
            DocColumn('Cash', kind: DocKind.money),
            DocColumn('Sandbox', kind: DocKind.money),
            DocColumn('Refunds', kind: DocKind.money),
            DocColumn('Bookings', kind: DocKind.number, flex: 0.9),
          ],
          rows: [
            for (final l in labels)
              [
                l.$2,
                trend[l.$1]!.live,
                trend[l.$1]!.cash,
                trend[l.$1]!.sandbox,
                trend[l.$1]!.refunds,
                trend[l.$1]!.count,
              ],
          ],
        ),
        DocTable(
          'Top events by revenue',
          columns: const [
            DocColumn('Event', flex: 2.2),
            DocColumn('Organizer', flex: 1.4),
            DocColumn('Bookings', kind: DocKind.number, flex: 0.9),
            DocColumn('Revenue', kind: DocKind.money, flex: 1.2),
            DocColumn('Sandbox', kind: DocKind.money, flex: 1.2),
            DocColumn('Refunds', kind: DocKind.money, flex: 1.1),
          ],
          rows: [
            for (final e in top.take(10))
              [
                d.events[e.key]?.title ?? 'Deleted event',
                d.events[e.key]?.organizerName ?? '—',
                e.value.count,
                e.value.revenue,
                e.value.sandbox,
                e.value.refunds,
              ],
          ],
        ),
      ],
      useDaily
          ? 'Totals and the trend come from the daily counters (same as the '
                'dashboards). Breakdowns use bookings created in this period. '
                'Sandbox is test money and is not revenue.'
          : 'Filtered report: every number comes from bookings created in '
                'this period. Sandbox is test money and is not revenue.',
    );
  }
}

// ───────────────────────── Event summary ─────────────────────────

class EventSummaryReport extends ReportBuilder {
  const EventSummaryReport();

  @override
  ExportType get type => ExportType.events;

  @override
  Set<ExportSource> sources(ExportFilters f) => {ExportSource.events};

  @override
  ReportBody body(ExportData d, DateTime at) {
    final list = ReportBuilder.events(d);
    final status = <String, num>{};
    final category = <String, num>{};
    var booked = 0, scanned = 0, heldBooked = 0, heldScanned = 0;
    var ratingSum = 0, ratingCount = 0;
    for (final e in list) {
      final s = e.effectiveStatusAt(at);
      status.update(s.label, (v) => v + 1, ifAbsent: () => 1);
      category.update(
        ExportLogic.categoryLabel(e.category),
        (v) => v + 1,
        ifAbsent: () => 1,
      );
      booked += e.counters.bookings;
      scanned += e.counters.scanned;
      if (s == EventStatus.completed) {
        heldBooked += e.counters.bookings;
        heldScanned += e.counters.scanned;
      }
      ratingSum += e.counters.ratingSum;
      ratingCount += e.counters.ratingCount;
    }
    int count(EventStatus s) =>
        list.where((e) => e.effectiveStatusAt(at) == s).length;
    return ReportBody(
      [
        DocKpi('Events', list.length),
        DocKpi('Completed', count(EventStatus.completed)),
        DocKpi('Cancelled', count(EventStatus.cancelled)),
        DocKpi('Seats booked', booked),
        DocKpi('Checked in', scanned),
        DocKpi(
          'Attendance (held events)',
          ReportBuilder.ratio(heldScanned, heldBooked),
          kind: DocKind.percent,
        ),
        DocKpi(
          'Average rating',
          ratingCount == 0
              ? null
              : '${(ratingSum / ratingCount).toStringAsFixed(1)} / 5 '
                    '($ratingCount ratings)',
          kind: DocKind.text,
        ),
      ],
      [
        DocBars('Events by status', items: ReportBuilder.ranked(status)),
        DocBars('Events by category', items: ReportBuilder.ranked(category)),
        DocTable(
          'All events',
          columns: const [
            DocColumn('Date', flex: 1.1),
            DocColumn('Event', flex: 2.2),
            DocColumn('Department', flex: 1.5),
            DocColumn('Type', flex: 1),
            DocColumn('Organizer', flex: 1.3),
            DocColumn('Status', flex: 1),
            DocColumn('Booked', kind: DocKind.number, flex: 0.8),
            DocColumn('Checked in', kind: DocKind.number, flex: 0.9),
            DocColumn('Attendance', kind: DocKind.percent, flex: 0.9),
            DocColumn('Rating', flex: 0.9),
          ],
          rows: [
            for (final e in list)
              [
                Formatters.date(e.startAt),
                e.title,
                ExportLogic.departmentLabel(e.departmentCode),
                ExportLogic.categoryLabel(e.category),
                e.organizerName,
                e.effectiveStatusAt(at).label,
                e.counters.bookings,
                e.counters.scanned,
                ReportBuilder.ratio(e.counters.scanned, e.counters.bookings),
                ReportBuilder.rating(e),
              ],
          ],
        ),
      ],
      'Events starting in this period (drafts excluded). Attendance = '
      'checked in ÷ seats booked.',
    );
  }
}

// ───────────────────────── User activity ─────────────────────────

class UserActivityReport extends ReportBuilder {
  const UserActivityReport();

  @override
  ExportType get type => ExportType.users;

  @override
  Set<ExportSource> sources(ExportFilters f) => {
    ExportSource.users,
    ExportSource.daily,
  };

  @override
  ReportBody body(ExportData d, DateTime at) {
    final w = d.query.window;
    final depts = d.query.filters.departments;
    final users = [
      for (final u in d.users)
        if (depts.isEmpty || depts.contains(u.departmentCode)) u,
    ];
    final labels = ReportBuilder.buckets(w);
    final joined = {for (final l in labels) l.$1: 0};
    final bookings = {for (final l in labels) l.$1: 0};
    final scans = {for (final l in labels) l.$1: 0};
    final roles = <String, num>{};
    final byDept = <String, num>{};
    for (final u in users) {
      final c = u.createdAt;
      if (c != null) {
        joined.update(
          ReportBuilder.bucketOf(c, w),
          (v) => v + 1,
          ifAbsent: () => 1,
        );
      }
      roles.update(u.role.label, (v) => v + 1, ifAbsent: () => 1);
      byDept.update(
        u.departmentCode == null
            ? 'No department'
            : ExportLogic.departmentLabel(u.departmentCode),
        (v) => v + 1,
        ifAbsent: () => 1,
      );
    }
    var totalBookings = 0, totalScans = 0;
    for (final s in d.daily) {
      final k = ReportBuilder.dailyBucket(s, w);
      bookings.update(k, (v) => v + s.bookings, ifAbsent: () => s.bookings);
      scans.update(k, (v) => v + s.scans, ifAbsent: () => s.scans);
      totalBookings += s.bookings;
      totalScans += s.scans;
    }
    int role(Set<UserRole> r) => users.where((u) => r.contains(u.role)).length;
    final monthly = ExportLogic.monthly(w);
    final wide = depts.isEmpty ? '' : ' (system-wide)';
    return ReportBody(
      [
        DocKpi('New users', users.length),
        DocKpi('Students', role({UserRole.student})),
        DocKpi('Volunteers', role({UserRole.volunteer})),
        DocKpi(
          'Staff',
          role({UserRole.organizer, UserRole.admin, UserRole.superAdmin}),
        ),
        DocKpi('Bookings$wide', totalBookings),
        DocKpi('Check-ins$wide', totalScans),
      ],
      [
        DocChart(
          '${monthly ? 'Monthly' : 'Daily'} registrations',
          kind: DocKind.number,
          labels: [for (final l in labels) l.$2],
          values: [for (final l in labels) joined[l.$1] ?? 0],
        ),
        DocBars('New users by role', items: ReportBuilder.ranked(roles)),
        DocBars('New users by department', items: ReportBuilder.ranked(byDept)),
        DocTable(
          monthly ? 'Monthly activity' : 'Daily activity',
          note: depts.isEmpty
              ? null
              : 'Bookings and check-ins are system-wide.',
          columns: const [
            DocColumn('Date', flex: 1.3),
            DocColumn('New users', kind: DocKind.number),
            DocColumn('Bookings', kind: DocKind.number),
            DocColumn('Check-ins', kind: DocKind.number),
          ],
          rows: [
            for (final l in labels)
              [l.$2, joined[l.$1], bookings[l.$1], scans[l.$1]],
          ],
        ),
        DocTable(
          'New users',
          columns: const [
            DocColumn('Joined', flex: 1.1),
            DocColumn('Name', flex: 1.6),
            DocColumn('Roll no. / Email', flex: 2),
            DocColumn('Role', flex: 0.9),
            DocColumn('Department', flex: 1.6),
          ],
          rows: [
            for (final u in users)
              [
                switch (u.createdAt) {
                  final c? => Formatters.date(c),
                  null => null,
                },
                u.name,
                u.rollNumber ?? u.email,
                u.role.label,
                u.departmentCode == null
                    ? null
                    : ExportLogic.departmentLabel(u.departmentCode),
              ],
          ],
        ),
      ],
      'New users = accounts created in this period. Bookings and check-ins '
      'come from the daily counters.',
    );
  }
}

// ───────────────────────── Department analysis ─────────────────────────

class DepartmentReport extends ReportBuilder {
  const DepartmentReport();

  @override
  ExportType get type => ExportType.departments;

  @override
  Set<ExportSource> sources(ExportFilters f) => {
    ExportSource.users,
    ExportSource.events,
    ExportSource.bookings,
    ExportSource.departmentUsers,
  };

  @override
  ReportBody body(ExportData d, DateTime at) {
    final f = d.query.filters;
    final rows = <(String?, String, String?)>[
      for (final dep in IubDirectory.departments)
        if (f.departments.isEmpty || f.departments.contains(dep.code))
          (dep.code, dep.name, dep.facultyName),
      if (f.departments.isEmpty) (null, 'University-wide', null),
    ];
    final events = <String?, List<EventModel>>{};
    for (final e in ReportBuilder.events(d)) {
      events.putIfAbsent(_code(e.departmentCode), () => []).add(e);
    }
    final money = <String?, _Money>{};
    for (final b in ReportBuilder.bookings(d)) {
      money
          .putIfAbsent(_code(d.events[b.eventId]?.departmentCode), _Money.new)
          .add(b);
    }
    final joined = <String?, int>{};
    for (final u in d.users) {
      joined.update(_code(u.departmentCode), (v) => v + 1, ifAbsent: () => 1);
    }
    double? attendance(List<EventModel> list) {
      final held = list.where(
        (e) => e.effectiveStatusAt(at) == EventStatus.completed,
      );
      return ReportBuilder.ratio(
        held.fold(0, (s, e) => s + e.counters.scanned),
        held.fold(0, (s, e) => s + e.counters.bookings),
      );
    }

    final revenue = <String, num>{};
    final eventCount = <String, num>{};
    for (final (code, name, _) in rows) {
      revenue[name] = money[code]?.revenue ?? 0;
      eventCount[name] = events[code]?.length ?? 0;
    }
    final best = ReportBuilder.ranked(revenue);
    final allEvents = eventCount.values.fold<num>(0, (s, v) => s + v);
    final allBookings = money.values.fold(0, (s, m) => s + m.count);
    final allRevenue = money.values.fold(0, (s, m) => s + m.revenue);
    return ReportBody(
      [
        DocKpi(
          'Departments with events',
          eventCount.values.where((v) => v > 0).length,
        ),
        DocKpi('Events', allEvents),
        DocKpi('Bookings', allBookings),
        DocKpi('Revenue (live + cash)', allRevenue, kind: DocKind.money),
        DocKpi(
          'Top department',
          best.isEmpty ? null : best.first.$1,
          kind: DocKind.text,
        ),
      ],
      [
        DocBars('Revenue by department', kind: DocKind.money, items: best),
        DocBars(
          'Events by department',
          items: ReportBuilder.ranked(eventCount),
        ),
        DocTable(
          'Department comparison',
          columns: const [
            DocColumn('Department', flex: 2.2),
            DocColumn('Faculty', flex: 1.8),
            DocColumn('Users', kind: DocKind.number, flex: 0.8),
            DocColumn('New users', kind: DocKind.number, flex: 0.9),
            DocColumn('Events', kind: DocKind.number, flex: 0.8),
            DocColumn('Bookings', kind: DocKind.number, flex: 0.9),
            DocColumn('Revenue', kind: DocKind.money, flex: 1.2),
            DocColumn('Attendance', kind: DocKind.percent, flex: 1),
          ],
          rows: [
            for (final (code, name, faculty) in rows)
              [
                name,
                faculty,
                code == null ? null : d.departmentUsers[code] ?? 0,
                joined[code] ?? 0,
                events[code]?.length ?? 0,
                money[code]?.count ?? 0,
                money[code]?.revenue ?? 0,
                attendance(events[code] ?? const []),
              ],
          ],
        ),
      ],
      'Users = all accounts of the department; new users, events and '
      'bookings are from this period. Event type and organizer filters '
      'apply to events and bookings.',
    );
  }

  static String? _code(String? c) => c == null || c.isEmpty ? null : c;
}

// ───────────────────────── Volunteer performance ─────────────────────────

class _Volunteer {
  _Volunteer(this.name, this.roll);

  final String name;
  final String roll;
  final Set<String> events = {};
  final Set<String> gates = {};
  int scans = 0;
}

class VolunteerReport extends ReportBuilder {
  const VolunteerReport();

  @override
  ExportType get type => ExportType.volunteers;

  @override
  Set<ExportSource> sources(ExportFilters f) => {
    ExportSource.events,
    ExportSource.assignments,
  };

  @override
  ReportBody body(ExportData d, DateTime at) {
    final events = ReportBuilder.events(d);
    final ids = {for (final e in events) e.id};
    final people = <String, _Volunteer>{};
    final perEvent = <String, (int, int)>{};
    var duties = 0;
    for (final a in d.assignments) {
      if (!ids.contains(a.eventId)) continue;
      duties++;
      final v = people.putIfAbsent(
        a.volunteerId,
        () => _Volunteer(a.volunteerName, a.rollNumber),
      );
      v.events.add(a.eventId);
      if (a.gate.isNotEmpty) v.gates.add(a.gate);
      v.scans += a.scanCount;
      final (n, s) = perEvent[a.eventId] ?? (0, 0);
      perEvent[a.eventId] = (n + 1, s + a.scanCount);
    }
    final board = people.values.toList()
      ..sort((a, b) {
        final c = b.scans.compareTo(a.scans);
        return c != 0 ? c : a.name.compareTo(b.name);
      });
    final scans = board.fold(0, (s, v) => s + v.scans);
    return ReportBody(
      [
        DocKpi('Volunteers', board.length),
        DocKpi('Duty assignments', duties),
        DocKpi('Tickets scanned', scans),
        DocKpi(
          'Avg scans / volunteer',
          board.isEmpty ? null : (scans / board.length).toStringAsFixed(1),
          kind: DocKind.text,
        ),
        DocKpi('Events covered', perEvent.length),
      ],
      [
        DocBars(
          'Top volunteers by scans',
          items: [
            for (final v in board.take(10))
              if (v.scans > 0) (v.name, v.scans),
          ],
        ),
        DocTable(
          'Volunteer leaderboard',
          columns: const [
            DocColumn('#', kind: DocKind.number, flex: 0.5),
            DocColumn('Volunteer', flex: 1.7),
            DocColumn('Roll no.', flex: 1.4),
            DocColumn('Events', kind: DocKind.number, flex: 0.8),
            DocColumn('Scans', kind: DocKind.number, flex: 0.8),
            DocColumn('Avg / event', flex: 0.9),
            DocColumn('Gates', flex: 1.6),
          ],
          rows: [
            for (final (i, v) in board.indexed)
              [
                i + 1,
                v.name,
                v.roll.isEmpty ? null : v.roll,
                v.events.length,
                v.scans,
                (v.scans / v.events.length).toStringAsFixed(1),
                v.gates.isEmpty ? null : (v.gates.toList()..sort()).join(', '),
              ],
          ],
        ),
        DocTable(
          'Event duty coverage',
          columns: const [
            DocColumn('Date', flex: 1.1),
            DocColumn('Event', flex: 2.3),
            DocColumn('Volunteers', kind: DocKind.number, flex: 0.9),
            DocColumn('Volunteer scans', kind: DocKind.number, flex: 1),
            DocColumn('Checked in', kind: DocKind.number, flex: 0.9),
            DocColumn('Scanned by team', kind: DocKind.percent, flex: 1),
          ],
          rows: [
            for (final e in events)
              [
                Formatters.date(e.startAt),
                e.title,
                perEvent[e.id]?.$1 ?? 0,
                perEvent[e.id]?.$2 ?? 0,
                e.counters.scanned,
                ReportBuilder.ratio(
                  perEvent[e.id]?.$2 ?? 0,
                  e.counters.scanned,
                ),
              ],
          ],
        ),
      ],
      'Duty assignments of events starting in this period. Removed '
      'volunteers are included because their scans still count.',
    );
  }
}

// ───────────────────────── Audit log ─────────────────────────

class AuditReport extends ReportBuilder {
  const AuditReport();

  @override
  ExportType get type => ExportType.audit;

  @override
  Set<ExportSource> sources(ExportFilters f) => {ExportSource.logs};

  @override
  ReportBody body(ExportData d, DateTime at) {
    final kinds = <String, num>{};
    final actions = <String, num>{};
    for (final l in d.logs) {
      kinds.update(AuditLogic.kind(l).label, (v) => v + 1, ifAbsent: () => 1);
      actions.update(AuditLogic.title(l), (v) => v + 1, ifAbsent: () => 1);
    }
    final common = ReportBuilder.ranked(actions);
    return ReportBody(
      [
        DocKpi('Audit logs', d.logs.length),
        DocKpi('Actors', {for (final l in d.logs) l.actorId}.length),
        DocKpi(
          'Most common action',
          common.isEmpty ? null : common.first.$1,
          kind: DocKind.text,
        ),
      ],
      [
        DocBars('Actions by type', items: ReportBuilder.ranked(kinds)),
        DocTable(
          'Audit trail (newest first)',
          columns: const [
            DocColumn('Time (PKT)', flex: 1.5),
            DocColumn('Action', flex: 1.5),
            DocColumn('Actor', flex: 1.4),
            DocColumn('Role', flex: 0.9),
            DocColumn('Target', flex: 1.6),
            DocColumn('Details', flex: 2.2),
          ],
          rows: [
            for (final l in d.logs)
              [
                AuditLogic.when(l.createdAt),
                AuditLogic.title(l),
                l.actorName,
                l.actorRole.label,
                l.targetName,
                switch (AuditLogic.detail(l)) {
                  (final k, final v) => '$k: $v',
                  null => null,
                },
              ],
          ],
        ),
      ],
      'Logs cannot be edited or deleted.',
    );
  }
}

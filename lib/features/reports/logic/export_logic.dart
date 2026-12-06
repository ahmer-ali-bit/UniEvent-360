import 'package:intl/intl.dart';

import '../../../core/constants/departments.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/utils/date_utils.dart';

/// Optional filters of the Export Reports screen.
enum ExportFilter { department, category, organizer }

/// M33 — the six report types (one `ReportBuilder` each).
enum ExportType {
  financial(
    'Financial Report',
    'revenue, refunds, cash',
    'bookings',
    [
      'Revenue & Refunds Summary',
      'Payment Methods Breakdown',
      'Department-wise Financials',
      'Daily Revenue Trends',
      'Top Events by Revenue',
    ],
    {ExportFilter.department, ExportFilter.category, ExportFilter.organizer},
  ),
  events(
    'Event Summary',
    'all events, attendance',
    'events',
    [
      'Events by Status & Category',
      'Seats Booked & Check-ins',
      'Attendance Rate per Event',
      'Ratings Summary',
      'Full Event List',
    ],
    {ExportFilter.department, ExportFilter.category, ExportFilter.organizer},
  ),
  users(
    'User Activity',
    'registrations, bookings',
    'new users',
    [
      'New Registrations by Role',
      'Registrations by Department',
      'Daily Bookings & Check-ins',
      'New User List',
    ],
    {ExportFilter.department},
  ),
  departments(
    'Department Analysis',
    null,
    'bookings',
    [
      'Users per Department',
      'Events per Department',
      'Bookings & Revenue per Department',
      'Attendance per Department',
    ],
    {ExportFilter.department, ExportFilter.category, ExportFilter.organizer},
  ),
  volunteers(
    'Volunteer Performance',
    null,
    'events',
    [
      'Volunteer Leaderboard',
      'Scans per Volunteer',
      'Event Duty Coverage',
      'Gates Covered',
    ],
    {ExportFilter.department, ExportFilter.category, ExportFilter.organizer},
  ),
  audit(
    'Full Audit Log',
    null,
    'logs',
    [
      'Every Admin Action',
      'Actions by Type',
      'Actor & Target Details',
      'Reasons & Changes',
    ],
    {ExportFilter.organizer},
  );

  const ExportType(
    this.label,
    this.blurb,
    this.unit,
    this.includes,
    this.filters,
  );

  final String label;

  /// Small line under the title (only the first row of cards has one).
  final String? blurb;

  /// What the size estimate counts, e.g. "bookings".
  final String unit;
  final List<String> includes;
  final Set<ExportFilter> filters;

  String get slug => switch (this) {
    financial => 'financial',
    events => 'event-summary',
    users => 'user-activity',
    departments => 'department-analysis',
    volunteers => 'volunteer-performance',
    audit => 'audit-log',
  };
}

enum ExportRange {
  last7('Last 7 Days'),
  lastMonth('Last Month'),
  last3Months('Last 3 Months'),
  thisYear('This Year'),
  custom('Custom');

  const ExportRange(this.label);
  final String label;
}

enum ExportFormat {
  pdf('PDF', '(recommended)'),
  csv('CSV', null),
  both('Both', '(PDF + CSV)');

  const ExportFormat(this.label, this.hint);
  final String label;
  final String? hint;

  /// "PDF", "CSV" or "PDF + CSV".
  String get files => this == both ? 'PDF + CSV' : label;

  bool get hasPdf => this != csv;
  bool get hasCsv => this != pdf;
}

/// `[start, end)` as real instants (PKT day bounds).
class ExportWindow {
  const ExportWindow(this.start, this.end);

  final DateTime start;
  final DateTime end;

  /// Start of the last PKT day inside the window.
  DateTime get lastDay => end.subtract(const Duration(days: 1));
  int get days => end.difference(start).inDays;

  /// "May 1 – May 31, 2025" (year shown once when both match).
  String get label {
    final a = DateUtilsX.toPkt(start);
    final b = DateUtilsX.toPkt(lastDay);
    final first = a.year == b.year
        ? DateFormat('MMM d').format(a)
        : DateFormat('MMM d, y').format(a);
    if (DateUtilsX.dayKey(start) == DateUtilsX.dayKey(lastDay)) {
      return DateFormat('MMM d, y').format(a);
    }
    return '$first – ${DateFormat('MMM d, y').format(b)}';
  }

  @override
  bool operator ==(Object other) =>
      other is ExportWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// Filters in use (department codes, category ids, organizer uid → name).
class ExportFilters {
  const ExportFilters({
    this.departments = const {},
    this.categories = const {},
    this.organizers = const {},
  });

  final Set<String> departments;
  final Set<String> categories;
  final Map<String, String> organizers;

  bool get isEmpty =>
      departments.isEmpty && categories.isEmpty && organizers.isEmpty;

  /// Only the filters a report type uses.
  ExportFilters only(Set<ExportFilter> allowed) => ExportFilters(
    departments: allowed.contains(ExportFilter.department)
        ? departments
        : const {},
    categories: allowed.contains(ExportFilter.category) ? categories : const {},
    organizers: allowed.contains(ExportFilter.organizer)
        ? organizers
        : const {},
  );

  ExportFilters copyWith({
    Set<String>? departments,
    Set<String>? categories,
    Map<String, String>? organizers,
  }) => ExportFilters(
    departments: departments ?? this.departments,
    categories: categories ?? this.categories,
    organizers: organizers ?? this.organizers,
  );

  /// Stable text for caches.
  String get key {
    String join(Iterable<String> v) => (v.toList()..sort()).join(',');
    return '${join(departments)}|${join(categories)}|${join(organizers.keys)}';
  }
}

/// Everything one export needs.
class ExportQuery {
  const ExportQuery({
    required this.type,
    required this.window,
    required this.format,
    this.filters = const ExportFilters(),
    this.viewer = '',
  });

  final ExportType type;
  final ExportWindow window;
  final ExportFormat format;

  /// Already narrowed to [type]'s filters.
  final ExportFilters filters;

  /// Who exports: bookings only of the organizers this user manages.
  final String viewer;

  String get key =>
      '${type.name}_${window.start.millisecondsSinceEpoch}_'
      '${window.end.millisecondsSinceEpoch}_${filters.key}';
}

/// Estimated pages and file size (before the data is fetched).
class ExportEstimate {
  const ExportEstimate({required this.pages, required this.bytes});

  final int pages;
  final int bytes;
}

/// M33 — pure helpers: windows, validation, names, estimates, CSV.
abstract final class ExportLogic {
  /// Max documents read per source (Spark friendly).
  static const cap = 2000;
  static const maxDays = 366;

  /// `organizerId in` × `status in` (3) must stay ≤ 30 disjunctions.
  static const maxOrganizers = 10;

  /// Firestore `in` limit.
  static const chunk = 30;

  /// Daily rows up to 2 months, monthly rows after that.
  static const dailyUpTo = 62;

  static DateTime _today(DateTime now) => DateUtilsX.startOfDayPkt(now);

  static DateTime _monthStart(DateTime now, int back) {
    final p = DateUtilsX.toPkt(now);
    return DateUtilsX.fromPkt(p.year, p.month - back, 1);
  }

  /// Window of a preset. Custom = whole PKT days [from] … [to].
  static ExportWindow window(
    ExportRange range,
    DateTime now, {
    DateTime? from,
    DateTime? to,
  }) {
    final tomorrow = _today(now).add(const Duration(days: 1));
    return switch (range) {
      ExportRange.last7 => ExportWindow(
        tomorrow.subtract(const Duration(days: 7)),
        tomorrow,
      ),
      ExportRange.lastMonth => ExportWindow(
        _monthStart(now, 1),
        _monthStart(now, 0),
      ),
      ExportRange.last3Months => ExportWindow(
        _monthStart(now, 3),
        _monthStart(now, 0),
      ),
      ExportRange.thisYear => ExportWindow(
        DateUtilsX.fromPkt(DateUtilsX.toPkt(now).year, 1, 1),
        tomorrow,
      ),
      ExportRange.custom => ExportWindow(
        DateUtilsX.startOfDayPkt(from ?? now),
        DateUtilsX.startOfDayPkt(to ?? now).add(const Duration(days: 1)),
      ),
    };
  }

  /// Null when the custom dates are fine.
  static String? customError(DateTime? from, DateTime? to, DateTime now) {
    if (from == null || to == null) return 'Pick both dates';
    final w = window(ExportRange.custom, now, from: from, to: to);
    if (!w.end.isAfter(w.start)) return '"To" must be on or after "From"';
    if (w.end.isAfter(_today(now).add(const Duration(days: 1)))) {
      return 'Dates in the future have no data';
    }
    if (w.days > maxDays) return 'Pick at most $maxDays days';
    return null;
  }

  static bool monthly(ExportWindow w) => w.days > dailyUpTo;

  /// `unievent-financial-report-20250501-20250531.pdf`.
  static String fileName(ExportType t, ExportWindow w, String ext) =>
      'unievent-${t.slug}-report-${DateUtilsX.dayKey(w.start)}-'
      '${DateUtilsX.dayKey(w.lastDay)}.$ext';

  /// Rows the report prints for [count] docs of the type's main source.
  static int rows(ExportType t, ExportWindow w, int count) {
    final trend = monthly(w) ? (w.days / 30).ceil() : w.days;
    final n = count > cap ? cap : count;
    return switch (t) {
      ExportType.financial => trend + 30,
      ExportType.events => n + 12,
      ExportType.users => n + trend + 20,
      ExportType.departments => IubDirectory.departments.length * 3 + 10,
      ExportType.volunteers => n * 2 + 12,
      ExportType.audit => n + 10,
    };
  }

  /// Per printed row: PDF bytes, CSV bytes, rows per page. Measured from
  /// real exports: wide (landscape) tables cost more and fit fewer rows.
  /// Fonts are subset, so an empty PDF is ~18 KB.
  static (int, int, int) _perRow(ExportType t) => switch (t) {
    ExportType.financial => (150, 50, 38),
    ExportType.events => (265, 135, 20),
    ExportType.users => (140, 55, 38),
    ExportType.departments => (210, 80, 22),
    ExportType.volunteers => (150, 60, 38),
    ExportType.audit => (220, 110, 26),
  };

  static ExportEstimate estimate(
    ExportType t,
    ExportFormat f,
    ExportWindow w,
    int count,
  ) {
    final r = rows(t, w, count);
    final (pdfRow, csvRow, perPage) = _perRow(t);
    final pdf = f.hasPdf ? 18 * 1024 + r * pdfRow : 0;
    final csv = f.hasCsv ? 512 + r * csvRow : 0;
    return ExportEstimate(
      pages: (r / perPage).ceil().clamp(1, 1000),
      bytes: pdf + csv,
    );
  }

  /// `2.4 MB`, `640 KB`.
  static String size(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    final kb = (bytes / 1024).ceil();
    return '${kb < 1 ? 1 : kb} KB';
  }

  /// Filters in words for the PDF header and the audit log.
  static String scope(ExportType t, ExportFilters f) {
    final parts = <String>[];
    if (t.filters.contains(ExportFilter.department)) {
      parts.add(
        f.departments.isEmpty
            ? 'All departments'
            : [
                for (final c in f.departments)
                  IubDirectory.department(c)?.name ?? c,
              ].join(', '),
      );
    }
    if (t.filters.contains(ExportFilter.category)) {
      parts.add(
        f.categories.isEmpty
            ? 'All event types'
            : [for (final c in f.categories) categoryLabel(c)].join(', '),
      );
    }
    if (t.filters.contains(ExportFilter.organizer)) {
      final who = t == ExportType.audit ? 'actors' : 'organizers';
      parts.add(
        f.organizers.isEmpty ? 'All $who' : f.organizers.values.join(', '),
      );
    }
    return parts.join(' · ');
  }

  static String categoryLabel(String id) {
    for (final c in EventCategories.all) {
      if (c.id == id) return c.label;
    }
    return id.isEmpty ? 'Other' : id;
  }

  /// Department name, "University-wide" for events without one.
  static String departmentLabel(String? code) {
    if (code == null || code.isEmpty) return 'University-wide';
    return IubDirectory.department(code)?.name ?? code;
  }

  /// One CSV cell: quoted when needed; text that a spreadsheet would run
  /// as a formula gets a leading `'`.
  static String cell(Object? v) {
    if (v == null) return '';
    var s = '$v';
    if (v is String && RegExp(r'^[=+@\t\r]|^-[^0-9]').hasMatch(s)) {
      s = "'$s";
    }
    return s.contains(RegExp('[",\n\r]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  /// Excel opens UTF-8 correctly only with a BOM.
  static String csv(List<List<Object?>> rows) =>
      '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
}

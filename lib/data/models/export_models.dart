import '../../features/reports/logic/export_logic.dart';
import 'audit_log_model.dart';
import 'booking_models.dart';
import 'event_model.dart';
import 'stats_models.dart';
import 'user_model.dart';
import 'volunteer_models.dart';

/// How a number is printed: PDF formats it, CSV keeps the raw value.
enum DocKind { text, number, money, percent }

/// A summary tile on page 1 (also the CSV "Summary" section).
class DocKpi {
  const DocKpi(this.label, this.value, {this.kind = DocKind.number});

  final String label;
  final Object? value;
  final DocKind kind;
}

/// One table column.
class DocColumn {
  const DocColumn(this.header, {this.kind = DocKind.text, this.flex = 1});

  final String header;
  final DocKind kind;
  final double flex;
}

/// A block of the report body.
sealed class DocBlock {
  const DocBlock(this.title);

  final String title;
}

/// Multi-page table (header repeats on every page).
class DocTable extends DocBlock {
  const DocTable(
    super.title, {
    required this.columns,
    required this.rows,
    this.note,
  });

  final List<DocColumn> columns;

  /// Cells: String / num / null (= "—").
  final List<List<Object?>> rows;
  final String? note;
}

/// Horizontal bars (share of a total).
class DocBars extends DocBlock {
  const DocBars(super.title, {required this.items, this.kind = DocKind.number});

  final List<(String, num)> items;
  final DocKind kind;
}

/// Column chart of a trend (the table next to it carries the numbers).
class DocChart extends DocBlock {
  const DocChart(
    super.title, {
    required this.labels,
    required this.values,
    this.kind = DocKind.money,
  });

  final List<String> labels;
  final List<num> values;
  final DocKind kind;
}

/// A finished report, ready for the PDF / CSV writers (plain data, so it
/// can cross into a `compute` isolate).
class ReportDoc {
  const ReportDoc({
    required this.type,
    required this.range,
    required this.scope,
    required this.generatedBy,
    required this.generatedAt,
    required this.kpis,
    required this.blocks,
    this.warning,
    this.note,
  });

  final ExportType type;

  /// "May 1 – May 31, 2025".
  final String range;

  /// Filters in words.
  final String scope;

  /// "Ahmer Ali (Super Admin)".
  final String generatedBy;
  final DateTime generatedAt;
  final List<DocKpi> kpis;
  final List<DocBlock> blocks;

  /// Truncation warning.
  final String? warning;

  /// How the numbers were made.
  final String? note;

  String get title => type.label;

  /// Rows written (for the audit log).
  int get rows =>
      blocks.fold(0, (s, b) => s + (b is DocTable ? b.rows.length : 0));
}

/// Sources a builder can ask for.
enum ExportSource {
  bookings,
  events,
  users,
  daily,
  assignments,
  logs,
  departmentUsers,
}

/// Raw documents of one export (filters not applied yet).
class ExportData {
  const ExportData({
    required this.query,
    this.bookings = const [],
    this.events = const {},
    this.inRange = const [],
    this.users = const [],
    this.daily = const [],
    this.assignments = const [],
    this.logs = const [],
    this.departmentUsers = const {},
    this.truncated = const {},
  });

  final ExportQuery query;

  /// Confirmed / refunded / cancelled bookings created in the window.
  final List<BookingModel> bookings;

  /// Every event the report touches (by id).
  final Map<String, EventModel> events;

  /// Events starting in the window (drafts excluded), oldest first.
  final List<EventModel> inRange;

  /// Accounts created in the window.
  final List<UserModel> users;
  final List<DailyStats> daily;
  final List<VolunteerAssignment> assignments;
  final List<AuditLogModel> logs;

  /// All-time users per department code.
  final Map<String, int> departmentUsers;

  /// Sources that hit [ExportLogic.cap].
  final Set<ExportSource> truncated;
}

/// One written file.
class ExportFile {
  const ExportFile({
    required this.name,
    required this.mime,
    required this.bytes,
    this.path,
  });

  final String name;
  final String mime;
  final List<int> bytes;

  /// Saved copy in the app documents folder (phones only).
  final String? path;

  ExportFile saved(String path) =>
      ExportFile(name: name, mime: mime, bytes: bytes, path: path);
}

/// What the screen shows after an export.
class ExportResult {
  const ExportResult({required this.files, required this.rows, this.warning});

  final List<ExportFile> files;
  final int rows;
  final String? warning;

  int get bytes => files.fold(0, (s, f) => s + f.bytes.length);
}

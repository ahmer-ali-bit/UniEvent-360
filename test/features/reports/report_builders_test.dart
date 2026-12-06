import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/audit_log_model.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/export_models.dart';
import 'package:unievent_360/data/models/stats_models.dart';
import 'package:unievent_360/features/reports/logic/export_logic.dart';
import 'package:unievent_360/features/reports/logic/report_builders.dart';

import '../../helpers/export_fakes.dart';
import '../../helpers/test_clock.dart';
import '../../helpers/report_fakes.dart';
import '../../helpers/user_admin_fakes.dart';

final _ai = exportEvent('ai', start: pkt(10, 20, 10), bookings: 10, scanned: 8);
final _art = exportEvent(
  'art',
  title: 'Art Gala',
  start: pkt(10, 22, 18),
  dept: 'CS',
  category: 'cultural',
  organizerId: 'org2',
  bookings: 4,
  scanned: 1,
);
final _events = <String, EventModel>{'ai': _ai, 'art': _art};

final _bookings = [
  exportBooking('b1', eventId: 'ai', created: pkt(10, 18), total: 1000),
  exportBooking(
    'b2',
    eventId: 'ai',
    created: pkt(10, 19),
    mode: PaymentMode.offline,
    method: PaymentMethod.cash,
    total: 400,
  ),
  exportBooking(
    'b3',
    eventId: 'ai',
    created: pkt(10, 19),
    mode: PaymentMode.sandbox,
    method: PaymentMethod.sandbox,
  ),
  exportBooking(
    'b4',
    eventId: 'art',
    created: pkt(10, 21),
    total: 700,
    refund: 200,
  ),
];

ExportData _data(
  ExportType t, {
  ExportFilters filters = const ExportFilters(),
  Set<ExportSource> truncated = const {},
}) => ExportData(
  query: exportQuery(t, filters: filters),
  bookings: _bookings,
  events: _events,
  inRange: [_ai, _art],
  users: [
    testUser('s1', UserRole.student).copyWith(departmentCode: 'IT'),
    testUser('s2', UserRole.student).copyWith(departmentCode: 'CS'),
    testUser('v1', UserRole.volunteer).copyWith(departmentCode: 'IT'),
  ],
  daily: const [
    DailyStats(date: '20261018', revenueLive: 1000, bookings: 2, scans: 3),
    DailyStats(date: '20261020', revenueCash: 300, refunds: 50, bookings: 1),
  ],
  assignments: [
    exportDuty('ai', 'v1', name: 'Zainab', scans: 5, gate: 'Gate 1'),
    exportDuty('ai', 'v2', name: 'Bilal', scans: 2, gate: 'Gate 2'),
    exportDuty('art', 'v1', name: 'Zainab', scans: 1, gate: 'Gate 3'),
    exportDuty('gone', 'v3', name: 'Other', scans: 9),
  ],
  logs: [
    AuditLogModel(
      id: 'l1',
      actorId: 'sa',
      actorName: 'Super Ahmer',
      actorRole: UserRole.superAdmin,
      action: AuditAction.eventApproved,
      targetType: 'event',
      targetId: 'ai',
      targetName: 'AI Innovation Summit',
      createdAt: pkt(10, 12),
    ),
    AuditLogModel(
      id: 'l2',
      actorId: 'sa',
      actorName: 'Super Ahmer',
      actorRole: UserRole.superAdmin,
      action: AuditAction.reportExported,
      targetType: 'report',
      targetId: 'financial',
      targetName: 'Financial Report',
      newValue: const {'format': 'PDF', 'rows': 40},
      createdAt: pkt(10, 11),
    ),
    AuditLogModel(
      id: 'l3',
      actorId: 'ad',
      actorName: 'Sara Admin',
      actorRole: UserRole.admin,
      action: AuditAction.eventApproved,
      targetType: 'event',
      targetId: 'art',
      targetName: 'Art Gala',
      createdAt: pkt(10, 10),
    ),
  ],
  departmentUsers: const {'IT': 40, 'CS': 25},
  truncated: truncated,
);

ReportDoc _build(ExportData d) =>
    ReportBuilder.of(d.query.type).build(d, by: 'Super Ahmer', at: reportNow);

Object? _kpi(ReportDoc d, String label) =>
    d.kpis.firstWhere((k) => k.label == label).value;

DocTable _table(ReportDoc d, String title) =>
    d.blocks.whereType<DocTable>().firstWhere((t) => t.title == title);

void main() {
  test('every report: header, rows match columns, PDF-ready', () {
    for (final t in ExportType.values) {
      final doc = _build(_data(t));
      expect(doc.title, t.label);
      expect(doc.range, octWindow.label);
      expect(doc.generatedBy, 'Super Ahmer');
      expect(doc.kpis, isNotEmpty, reason: t.name);
      for (final b in doc.blocks.whereType<DocTable>()) {
        for (final r in b.rows) {
          expect(r.length, b.columns.length, reason: '${t.name} ${b.title}');
        }
      }
      expect(
        doc.rows,
        doc.blocks.whereType<DocTable>().fold<int>(
          0,
          (s, b) => s + b.rows.length,
        ),
      );
    }
  });

  group('Financial', () {
    test('no filters: totals from daily counters, net = live + cash − '
        'refunds', () {
      final doc = _build(_data(ExportType.financial));
      expect(
        const FinancialReport().sources(const ExportFilters()),
        contains(ExportSource.daily),
      );
      expect(_kpi(doc, 'Revenue (live + cash)'), 1300);
      expect(_kpi(doc, 'Refunds'), 50);
      expect(_kpi(doc, 'Net revenue'), 1250);
      expect(_kpi(doc, 'Bookings'), 3);
      expect(_table(doc, 'Daily revenue').rows, hasLength(25));
      final methods = _table(doc, 'Payment methods breakdown').rows;
      expect(methods.first, ['JazzCash', 2, 1700, 200, 1700 / 2700]);
      expect(doc.warning, isNull);
    });

    test('department filter: totals from matching bookings only', () {
      final doc = _build(
        _data(
          ExportType.financial,
          filters: const ExportFilters(departments: {'IT'}),
        ),
      );
      expect(
        const FinancialReport().sources(
          const ExportFilters(departments: {'IT'}),
        ),
        isNot(contains(ExportSource.daily)),
      );
      expect(_kpi(doc, 'Revenue (live + cash)'), 1400);
      expect(_kpi(doc, 'Sandbox (test)'), 600);
      expect(_kpi(doc, 'Refunds'), 0);
      expect(_kpi(doc, 'Bookings'), 3);
      expect(doc.scope, contains('Department of Information Technology'));
      final top = _table(doc, 'Top events by revenue').rows;
      expect(top, hasLength(1));
      expect(top.first.first, 'AI Innovation Summit');
    });

    test('truncated source adds the warning', () {
      final doc = _build(
        _data(ExportType.financial, truncated: {ExportSource.bookings}),
      );
      expect(doc.warning, contains('2,000 bookings'));
    });
  });

  test('Event summary: counts, attendance and category filter', () {
    final doc = _build(_data(ExportType.events));
    expect(_kpi(doc, 'Events'), 2);
    expect(_kpi(doc, 'Seats booked'), 14);
    expect(_kpi(doc, 'Checked in'), 9);
    expect(_table(doc, 'All events').rows, hasLength(2));

    final cultural = _build(
      _data(
        ExportType.events,
        filters: const ExportFilters(categories: {'cultural'}),
      ),
    );
    expect(_kpi(cultural, 'Events'), 1);
    expect(_table(cultural, 'All events').rows.single[1], 'Art Gala');
  });

  test('User activity: roles, departments, daily totals', () {
    final doc = _build(_data(ExportType.users));
    expect(_kpi(doc, 'New users'), 3);
    expect(_kpi(doc, 'Students'), 2);
    expect(_kpi(doc, 'Volunteers'), 1);
    expect(_kpi(doc, 'Bookings'), 3);
    expect(_kpi(doc, 'Check-ins'), 3);

    final it = _build(
      _data(
        ExportType.users,
        filters: const ExportFilters(departments: {'IT'}),
      ),
    );
    expect(_kpi(it, 'New users'), 2);
    expect(_kpi(it, 'Bookings (system-wide)'), 3);
  });

  test('Department comparison: users, events, bookings, revenue', () {
    final doc = _build(_data(ExportType.departments));
    final rows = _table(doc, 'Department comparison').rows;
    final it = rows.firstWhere(
      (r) => r.first == 'Department of Information Technology',
    );
    expect(it.sublist(2), [40, 2, 1, 3, 1400, 0.8]);
    expect(rows.last.first, 'University-wide');
    expect(_kpi(doc, 'Top department'), 'Department of Information Technology');

    final only = _build(
      _data(
        ExportType.departments,
        filters: const ExportFilters(departments: {'CS'}),
      ),
    );
    final cs = _table(only, 'Department comparison').rows;
    expect(cs, hasLength(1));
    expect(cs.single.sublist(2, 7), [25, 1, 1, 1, 700]);
  });

  test(
    'Volunteers: leaderboard by scans, events outside the range skipped',
    () {
      final doc = _build(_data(ExportType.volunteers));
      expect(_kpi(doc, 'Volunteers'), 2);
      expect(_kpi(doc, 'Duty assignments'), 3);
      expect(_kpi(doc, 'Tickets scanned'), 8);
      expect(_kpi(doc, 'Avg scans / volunteer'), '4.0');
      expect(_kpi(doc, 'Events covered'), 2);
      final board = _table(doc, 'Volunteer leaderboard').rows;
      expect(board.first.sublist(0, 2), [1, 'Zainab']);
      expect(board.first.sublist(3), [2, 6, '3.0', 'Gate 1, Gate 3']);
      expect(board.last.sublist(0, 2), [2, 'Bilal']);
    },
  );

  test('Audit: newest first rows with readable actions and details', () {
    final doc = _build(_data(ExportType.audit));
    expect(_kpi(doc, 'Audit logs'), 3);
    expect(_kpi(doc, 'Actors'), 2);
    expect(_kpi(doc, 'Most common action'), 'Event Approval');
    final rows = _table(doc, 'Audit trail (newest first)').rows;
    expect(rows[1][1], 'Report Exported');
    expect(rows[1][5], 'Format: PDF · 40 rows');
    expect(doc.note, contains('cannot be edited'));
  });

  test('matches: unknown events pass only without filters', () {
    expect(ReportBuilder.matches(null, const ExportFilters()), isTrue);
    expect(
      ReportBuilder.matches(null, const ExportFilters(departments: {'IT'})),
      isFalse,
    );
    expect(
      ReportBuilder.matches(
        _art,
        const ExportFilters(organizers: {'org2': 'Hina'}),
      ),
      isTrue,
    );
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/data/services/report_pdf_service.dart';
import 'package:unievent_360/features/analytics/logic/analytics_logic.dart';
import 'package:unievent_360/features/reports/logic/report_logic.dart';

import '../helpers/analytics_fakes.dart';
import '../helpers/report_fakes.dart';

/// M24 + M28 — every report PDF builds (fonts from assets, multi-page safe).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pdf = ReportPdfService();

  test('overview PDF', () async {
    final db = await seedReports();
    final d = await reportRepo(
      db,
    ).overview('org', ReportPeriod.of(ReportRange.last30, reportNow));
    final bytes = await pdf.overview(d, organizer: 'CS Society');
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('event PDF, also for an event without data', () async {
    final db = await seedReports();
    final repo = reportRepo(db);
    for (final id in ['ai', 'sep']) {
      final bytes = await pdf.event(await repo.eventReport('org', id));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(1000));
    }
  });

  test('admin analytics PDF', () async {
    final db = await seedAnalytics();
    final d = await analyticsRepo(
      db,
    ).overview(ReportPeriod.of(ReportRange.thisMonth, analyticsNow));
    final bytes = await pdf.analytics(d);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });

  test('admin report PDF for every metric, daily too', () async {
    final db = await seedAnalytics();
    final repo = analyticsRepo(db);
    final six = await repo.report(
      AnalyticsWindow.of(AnalyticsSpan.last6, analyticsNow),
      Granularity.monthly,
    );
    for (final m in ReportMetric.values) {
      final bytes = await pdf.adminReport(six, m);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    }
    final daily = await repo.report(
      AnalyticsWindow.of(AnalyticsSpan.thisMonth, analyticsNow),
      Granularity.daily,
    );
    final bytes = await pdf.adminReport(daily, ReportMetric.revenue);
    expect(bytes.length, greaterThan(1000));
  });
}

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/formatters.dart';
import '../../features/analytics/logic/system_analytics_logic.dart';
import '../../features/reports/logic/report_logic.dart';
import '../models/analytics_models.dart';
import '../models/system_analytics_models.dart';

/// M31 — System Analytics PDF (A4) made on the device.
/// Sharing goes through `ReportPdfService.share`.
class SystemAnalyticsPdfService {
  const SystemAnalyticsPdfService();

  static const PdfColor _indigo = PdfColor.fromInt(0xFF4F46E5);
  static const PdfColor _muted = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _line = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _amber = PdfColor.fromInt(0xFFFEF3C7);

  static Future<pw.ThemeData>? _theme;

  static Future<pw.ThemeData> _load() async => pw.ThemeData.withFont(
    base: pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf')),
    bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf')),
  );

  pw.Widget _note(String text) =>
      pw.Text(text, style: const pw.TextStyle(color: _muted, fontSize: 9));

  pw.Widget _title(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
    ),
  );

  pw.Widget _table(
    List<String> headers,
    List<List<String>> rows, {
    Map<int, pw.TableColumnWidth>? widths,
  }) => rows.isEmpty
      ? _note('No data yet.')
      : pw.TableHelper.fromTextArray(
          headers: headers,
          data: rows,
          headerStyle: pw.TextStyle(
            color: PdfColors.white,
            fontSize: 9,
            fontWeight: pw.FontWeight.bold,
          ),
          headerDecoration: const pw.BoxDecoration(color: _indigo),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          cellAlignment: pw.Alignment.centerLeft,
          border: const pw.TableBorder(
            horizontalInside: pw.BorderSide(color: _line),
          ),
          columnWidths: widths,
        );

  static String _trend(double? t) =>
      t == null ? '—' : ReportLogic.trendLabel(t);

  Future<Uint8List> build({
    required String period,
    required AnalyticsOverview overview,
    required int activeUsers,
    required List<MonthStats> months,
    required List<(String, int)> departments,
    required List<(String, int)> categories,
    required TopPerformers top,
    required QuotaSnapshot quota,
    required DateTime at,
  }) async {
    final doc = pw.Document(
      title: 'System Analytics',
      theme: await (_theme ??= _load()),
    );
    final users = quota.users;
    final events = categories.fold(0, (s, c) => s + c.$2);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (c) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _note('Generated ${Formatters.dateTime(at)} (PKT)'),
              _note('Page ${c.pageNumber} of ${c.pagesCount}'),
            ],
          ),
        ),
        build: (_) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: const pw.BoxDecoration(
              color: _indigo,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'System Analytics',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 19,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '$period · ${overview.versus}',
                        style: const pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Text(
                  'UniEvent 360',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          _title('Key metrics'),
          _table(
            const ['Metric', 'Value', 'Change'],
            [
              [
                'Total revenue (live + cash)',
                Formatters.currency(overview.revenue.total),
                _trend(overview.revenueTrend),
              ],
              [
                'Sandbox (test money)',
                Formatters.currency(overview.revenue.sandbox),
                '—',
              ],
              [
                'Events held',
                Formatters.number(overview.events.count),
                _trend(overview.eventsTrend),
              ],
              ['Bookings', Formatters.number(overview.revenue.bookings), '—'],
              [
                'Active users (last 24 h)',
                Formatters.number(activeUsers),
                '${SystemLogic.share(activeUsers, users)} of '
                    '${Formatters.number(users)}',
              ],
            ],
            widths: const {
              0: pw.FlexColumnWidth(2.4),
              1: pw.FlexColumnWidth(1.6),
              2: pw.FlexColumnWidth(1.4),
            },
          ),
          _title('Monthly trend (last 12 months)'),
          _table(
            const [
              'Month',
              'Revenue',
              'Live',
              'Cash',
              'Sandbox',
              'Refunds',
              'Bookings',
              'New users',
            ],
            [
              for (final m in months)
                [
                  m.label,
                  Formatters.currency(m.total),
                  Formatters.currency(m.live),
                  Formatters.currency(m.cash),
                  Formatters.currency(m.sandbox),
                  Formatters.currency(m.refunds),
                  Formatters.number(m.bookings),
                  Formatters.number(m.newUsers),
                ],
            ],
          ),
          _title('Users by department'),
          _table(
            const ['Department', 'Users', 'Share'],
            [
              for (final (name, n) in departments)
                [name, Formatters.number(n), SystemLogic.share(n, users)],
            ],
          ),
          _title('Events by category ($period)'),
          _table(
            const ['Category', 'Events', 'Share'],
            [
              for (final (name, n) in categories)
                [name, Formatters.number(n), SystemLogic.share(n, events)],
            ],
          ),
          _title('Top performers (all time)'),
          _table(
            const ['Leaderboard', 'Name', 'Result'],
            [
              for (final o in top.organizers)
                ['Organizer', o.name, Formatters.currency(o.revenue)],
              for (final e in top.events)
                ['Event', e.event.title, Formatters.currency(e.revenue)],
              for (final u in top.attendees)
                ['Attendee', u.name, '${u.eventsAttended} events'],
            ],
          ),
          _title('Firebase Spark plan (app estimates)'),
          _table(
            const ['Limit', 'Free quota', 'Estimate'],
            [
              [
                'Document writes',
                '${Formatters.number(QuotaLogic.writesPerDay)} / day',
                '${Formatters.number(quota.writesToday)} today',
              ],
              ['Stored data', '1 GiB', QuotaLogic.mb(quota.storageMb)],
              [
                'Auth users',
                '${Formatters.number(QuotaLogic.authMau)} MAU',
                '${Formatters.number(users)} registered',
              ],
              [
                'Document reads',
                '${Formatters.number(QuotaLogic.readsPerDay)} / day',
                'Firebase Console',
              ],
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: const pw.BoxDecoration(
              color: _amber,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Text(
              '${quota.level.label}. Estimates come from the app\'s own '
              'counters; real usage is in the Firebase Console.',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }
}

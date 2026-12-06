import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/utils/formatters.dart';
import '../../features/analytics/logic/analytics_logic.dart';
import '../../features/reports/logic/report_logic.dart';
import '../models/analytics_models.dart';
import '../models/report_models.dart';

/// M24 + M28 — report PDFs / CSVs made on the device (free, offline).
class ReportPdfService {
  const ReportPdfService();

  static const PdfColor _indigo = PdfColor.fromInt(0xFF4F46E5);
  static const PdfColor _soft = PdfColor.fromInt(0xFFEEF2FF);
  static const PdfColor _green = PdfColor.fromInt(0xFF16A34A);
  static const PdfColor _red = PdfColor.fromInt(0xFFDC2626);
  static const PdfColor _muted = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _line = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _track = PdfColor.fromInt(0xFFF1F5F9);

  static Future<pw.ThemeData>? _theme;

  static Future<pw.ThemeData> _load() async => pw.ThemeData.withFont(
    base: pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf')),
    bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf')),
  );

  Future<pw.Document> _doc(String title) async =>
      pw.Document(title: title, theme: await (_theme ??= _load()));

  // ───────────────────────── Pieces ─────────────────────────

  pw.Widget _header(String title, String subtitle) => pw.Container(
    padding: const pw.EdgeInsets.all(18),
    decoration: const pw.BoxDecoration(
      color: _indigo,
      borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                title,
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: title.length > 40 ? 15 : 19,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                subtitle,
                style: const pw.TextStyle(color: PdfColors.white, fontSize: 10),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 12),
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
  );

  pw.Widget _section(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 18, bottom: 8),
    child: pw.Text(
      title.toUpperCase(),
      style: pw.TextStyle(
        color: _indigo,
        fontSize: 10,
        fontWeight: pw.FontWeight.bold,
        letterSpacing: 1,
      ),
    ),
  );

  pw.Widget _kpis(List<(String, String, String?)> items) => pw.Row(
    children: [
      for (final (i, (label, value, note)) in items.indexed) ...[
        if (i > 0) pw.SizedBox(width: 8),
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: const pw.BoxDecoration(
              color: _soft,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  label,
                  style: const pw.TextStyle(color: _muted, fontSize: 9),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  value,
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                // Fixed height so every box matches, with or without a note.
                pw.SizedBox(
                  height: 11,
                  child: pw.Text(
                    note ?? '',
                    maxLines: 1,
                    style: const pw.TextStyle(color: _muted, fontSize: 8),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );

  pw.Widget _bar(
    String label,
    num value,
    num max,
    String trailing, {
    double labelWidth = 120,
  }) {
    final f = max <= 0 ? 0.0 : (value / max).clamp(0, 1).toDouble();
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: labelWidth,
            child: pw.Text(
              label,
              maxLines: 1,
              style: const pw.TextStyle(fontSize: 10),
            ),
          ),
          pw.Expanded(
            child: pw.Stack(
              children: [
                pw.Container(height: 8, color: _track),
                pw.Row(
                  children: [
                    if (f > 0)
                      pw.Expanded(
                        flex: (f * 1000).round(),
                        child: pw.Container(height: 8, color: _indigo),
                      ),
                    if (f < 1)
                      pw.Expanded(
                        flex: 1000 - (f * 1000).round(),
                        child: pw.SizedBox(height: 8),
                      ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(
            width: 110,
            child: pw.Text(
              trailing,
              textAlign: pw.TextAlign.right,
              style: const pw.TextStyle(fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _row(String k, String v, {PdfColor? color}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            k,
            style: const pw.TextStyle(color: _muted, fontSize: 10),
          ),
        ),
        pw.Text(
          v,
          style: pw.TextStyle(
            fontSize: 10,
            fontWeight: pw.FontWeight.bold,
            color: color,
          ),
        ),
      ],
    ),
  );

  /// Indigo header, right-aligned numbers (every column after the 1st
  /// [left] ones), optional green [highlight] row.
  pw.Widget _table(
    List<String> headers,
    List<List<String>> data, {
    double firstFlex = 1,
    int left = 2,
    int? highlight,
  }) => pw.TableHelper.fromTextArray(
    headers: headers,
    data: data,
    headerStyle: pw.TextStyle(
      color: PdfColors.white,
      fontSize: 10,
      fontWeight: pw.FontWeight.bold,
    ),
    headerDecoration: const pw.BoxDecoration(color: _indigo),
    cellStyle: const pw.TextStyle(fontSize: 10),
    textStyleBuilder: highlight == null
        ? null
        : (_, _, row) => row - 1 == highlight
              ? pw.TextStyle(
                  fontSize: 10,
                  color: _green,
                  fontWeight: pw.FontWeight.bold,
                )
              : null,
    headerAlignments: {
      for (var i = 0; i < headers.length; i++)
        i: i < left ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
    },
    cellAlignments: {
      for (var i = 0; i < headers.length; i++)
        i: i < left ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
    },
    border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line)),
    columnWidths: {0: pw.FlexColumnWidth(firstFlex)},
  );

  pw.Widget _note(String text) =>
      pw.Text(text, style: const pw.TextStyle(color: _muted, fontSize: 10));

  pw.Widget _footer(pw.Context c, DateTime at) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 12),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        _note('Generated ${Formatters.dateTime(at)}'),
        _note('Page ${c.pageNumber} of ${c.pagesCount}'),
      ],
    ),
  );

  pw.MultiPage _page(DateTime at, List<pw.Widget> children) => pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    footer: (c) => _footer(c, at),
    build: (_) => children,
  );

  // ───────────────────────── Documents ─────────────────────────

  Future<Uint8List> overview(
    OverviewData d, {
    required String organizer,
  }) async {
    final doc = await _doc('UniEvent 360 - Reports');
    final (rating, ratings) = d.rating;
    final trend = d.revenueTrend;
    final max = d.series.fold<double>(0, (m, v) => v > m ? v : m);
    doc.addPage(
      _page(d.at, [
        _header(
          'Reports & Analytics',
          '${organizer.isEmpty ? '' : '$organizer • '}${d.period.label} '
              '(${ReportLogic.day(d.period.start)} – '
              '${ReportLogic.day(d.period.lastDay)})',
        ),
        pw.SizedBox(height: 16),
        _kpis([
          (
            'Total Revenue',
            Formatters.currency(d.totalRevenue),
            trend == null
                ? null
                : '${ReportLogic.trendLabel(trend)} ${d.period.compareLabel}',
          ),
          ('Total Bookings', Formatters.number(d.totalBookings), null),
          ('Avg Attendance', ReportLogic.percent(d.attendance), null),
          (
            'Avg Rating',
            ReportLogic.rating(rating),
            ratings == 0 ? null : '$ratings ratings',
          ),
        ]),
        _section('Revenue by day'),
        if (!d.hasRevenue)
          _note('No revenue in this period.')
        else
          for (final (i, b) in d.buckets.indexed)
            if (d.money[i].count > 0 || d.money[i].net != 0)
              _bar(
                b.label,
                d.series[i],
                max,
                '${Formatters.currency(d.money[i].net)} '
                '(${d.money[i].count})',
              ),
        _section('My events performance'),
        if (d.events.isEmpty)
          _note('No events in this period.')
        else
          _table(
            ['Event', 'Date', 'Bookings', 'Revenue', 'Rating'],
            [
              for (final e in d.events)
                [
                  e.title,
                  Formatters.date(e.startAt),
                  '${e.counters.bookings} / ${e.totalCapacity}',
                  switch (d.revenue[e.id]) {
                    final v? => Formatters.currency(v),
                    null => '—',
                  },
                  ReportLogic.rating(ReportLogic.eventRating(e)),
                ],
            ],
            firstFlex: 3,
          ),
      ]),
    );
    return doc.save();
  }

  Future<Uint8List> event(EventReport r) async {
    final e = r.event;
    final doc = await _doc('UniEvent 360 - ${e.title} Report');
    final tierMax = r.tiers.fold<int>(
      0,
      (m, t) => t.money.net > m ? t.money.net : m,
    );
    final gateMax = r.gates.fold<int>(0, (m, g) => g.$2 > m ? g.$2 : m);
    final peak = r.peakHour;
    final rating = r.rating;
    doc.addPage(
      _page(r.at, [
        _header(
          '${e.title} Report',
          '${Formatters.dateWithDay(e.startAt)} • '
              '${Formatters.timeRange(e.startAt, e.endAt)}'
              '${e.venueName.isEmpty ? '' : ' • ${e.venueName}'}'
              ' • ${e.isFree ? 'Free' : 'Ticketed'}',
        ),
        pw.SizedBox(height: 16),
        _kpis([
          ('Revenue', Formatters.currency(r.revenue), null),
          ('Bookings', Formatters.number(r.bookingsTotal), null),
          (
            'Attendance',
            ReportLogic.percent(r.attendance),
            '${r.scanned} / ${r.seats}',
          ),
          (
            'Rating',
            ReportLogic.rating(rating),
            r.ratingCount == 0 ? null : '${r.ratingCount} reviews',
          ),
        ]),
        _section('Bookings breakdown'),
        _row('Online (confirmed)', Formatters.number(r.online.count)),
        _row('Walk-in (confirmed)', Formatters.number(r.walkIn.count)),
        _row('Cancelled / refunded', Formatters.number(r.closedCount)),
        _section('Revenue'),
        _row('Total revenue', Formatters.currency(r.revenue), color: _green),
        _row('Live payments', Formatters.currency(r.liveRevenue)),
        _row('Sandbox (test)', Formatters.currency(r.sandboxRevenue)),
        _row('Cash (walk-in)', Formatters.currency(r.cashRevenue)),
        pw.SizedBox(height: 6),
        for (final t in r.tiers)
          _bar(
            t.name,
            t.money.net,
            tierMax,
            '${Formatters.currency(t.money.net)} • ${t.sold}/${t.capacity}',
          ),
        _section('Attendance'),
        _row('Scanned / sold', '${r.scanned} / ${r.seats}'),
        _row(
          'Peak entry',
          peak == null
              ? '—'
              : '${ReportLogic.hour(peak)} – ${ReportLogic.hour(peak + 1)}',
        ),
        if (r.gates.isEmpty)
          _note('No gate scans yet.')
        else
          for (final (gate, n) in r.gates)
            _bar(gate, n, gateMax, Formatters.number(n)),
        _section('Feedback'),
        _row(
          'Average rating',
          rating == null
              ? '—'
              : '${ReportLogic.rating(rating)} (${r.ratingCount} reviews)',
        ),
        for (var s = 5; s >= 1; s--)
          _bar('$s star', r.stars[s - 1], r.ratingCount, '${r.stars[s - 1]}'),
        for (final f in r.topReviews)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: _note('"${f.review!.trim()}" — ${f.name} (${f.rating}/5)'),
          ),
        _section('Waitlist'),
        _row('Joined', Formatters.number(r.waitJoined)),
        _row('Converted', Formatters.number(r.waitConverted)),
        _row('Conversion rate', ReportLogic.percent(r.waitRate)),
        _section('Volunteers'),
        if (r.scanners.isEmpty)
          _note('No volunteer scans yet.')
        else
          for (final a in r.scanners)
            _row(
              '${a.volunteerName}${a.gate.isEmpty ? '' : ' • ${a.gate}'}',
              '${a.scanCount} ${a.scanCount == 1 ? 'scan' : 'scans'}',
            ),
        _section('Refunds'),
        _row('Refunded bookings', Formatters.number(r.refundCount)),
        _row(
          'Refunded amount',
          Formatters.currency(r.refundAmount),
          color: r.refundAmount > 0 ? _red : null,
        ),
      ]),
    );
    return doc.save();
  }

  /// M28 — Admin Analytics: KPIs, user growth, events by department and
  /// the revenue split.
  Future<Uint8List> analytics(AnalyticsOverview d) async {
    final doc = await _doc('UniEvent 360 - Analytics');
    final p = d.period;
    final rating = d.events.rating;
    String? trend(double? t) =>
        t == null ? null : '${ReportLogic.trendLabel(t)} ${d.versus}';
    final usersMax = d.growth.fold<int>(0, (m, g) => g.$2 > m ? g.$2 : m);
    final deptMax = d.departments.fold<int>(0, (m, r) => r.$2 > m ? r.$2 : m);
    final r = d.revenue;
    doc.addPage(
      _page(d.at, [
        _header(
          'Analytics',
          'University-wide • ${p.label} '
              '(${ReportLogic.day(p.start)} – ${ReportLogic.day(p.lastDay)})',
        ),
        pw.SizedBox(height: 16),
        _kpis([
          ('Total Users', Formatters.number(d.users), trend(d.usersTrend)),
          (
            'Total Events',
            Formatters.number(d.events.count),
            trend(d.eventsTrend),
          ),
          (
            'Total Revenue',
            Formatters.currency(r.total),
            trend(d.revenueTrend),
          ),
          (
            'Avg Rating',
            ReportLogic.rating(rating),
            d.events.ratingCount == 0
                ? null
                : '${d.events.ratingCount} ratings',
          ),
        ]),
        _section('User growth'),
        for (final (label, n) in d.growth)
          _bar(label, n, usersMax, Formatters.number(n)),
        _section('Events by department'),
        if (d.departments.isEmpty)
          _note('No events in this period.')
        else
          for (final (code, n) in d.departments)
            _bar(
              AnalyticsLogic.rowName(code),
              n,
              deptMax,
              '$n',
              labelWidth: 210,
            ),
        _section('Revenue'),
        _row('Total revenue', Formatters.currency(r.total), color: _green),
        _row('Live payments', Formatters.currency(r.live)),
        _row('Cash (walk-in)', Formatters.currency(r.cash)),
        _row('Sandbox (test, not counted)', Formatters.currency(r.sandbox)),
        _row(
          'Refunds',
          Formatters.currency(r.refunds),
          color: r.refunds > 0 ? _red : null,
        ),
        _row('Bookings', Formatters.number(r.bookings)),
        _row('Avg attendance', ReportLogic.percent(d.events.attendance)),
      ]),
    );
    return doc.save();
  }

  /// M28 — Report Detail of [m]: totals, every bucket and the insights.
  Future<Uint8List> adminReport(AnalyticsReport r, ReportMetric m) async {
    final doc = await _doc('UniEvent 360 - ${m.label} Report');
    final e = r.eventsTotal;
    final money = r.moneyTotal;
    final values = r.values(m);
    final max = values.fold<double>(0, (a, v) => v > a ? v : a);
    String value(int i) => switch (m) {
      ReportMetric.events => '${r.events[i].count}',
      ReportMetric.users => Formatters.number(r.totalUsers[i]),
      ReportMetric.revenue => Formatters.currency(r.money[i].total),
      ReportMetric.attendance => ReportLogic.percent(r.events[i].attendance),
    };
    doc.addPage(
      _page(r.at, [
        _header(
          '${m.label} Report',
          'University-wide • ${r.window.dates} • ${r.granularity.label}',
        ),
        pw.SizedBox(height: 16),
        _kpis([
          ('Events', Formatters.number(e.count), null),
          ('Bookings', Formatters.number(money.bookings), null),
          (
            'Revenue',
            Formatters.currency(money.total),
            money.sandbox > 0
                ? '+ ${Formatters.currency(money.sandbox)} sandbox'
                : null,
          ),
          ('Attendance', ReportLogic.percent(e.attendance), null),
        ]),
        _section('${m.label} by ${r.granularity.unit.toLowerCase()}'),
        if (max <= 0)
          _note('No data in this range.')
        else
          for (final (i, b) in r.buckets.indexed)
            _bar(b.label, values[i], max, value(i)),
        _section('Breakdown'),
        _table(
          [
            r.granularity.unit,
            'Events',
            'Bookings',
            'Revenue (Rs.)',
            'Refunds (Rs.)',
            'New users',
          ],
          [
            for (final (i, b) in r.buckets.indexed)
              [
                b.label,
                Formatters.number(r.events[i].count),
                Formatters.number(r.money[i].bookings),
                Formatters.number(r.money[i].total),
                Formatters.number(-r.money[i].refunds),
                Formatters.number(r.newUsers[i]),
              ],
          ],
          left: 1,
          highlight: r.peak(m),
        ),
        _section('Insights'),
        if (r.insights(m) case final list when list.isNotEmpty)
          for (final i in list) _note('• $i')
        else
          _note('Not enough data yet.'),
      ]),
    );
    return doc.save();
  }

  /// Share sheet on phones, download on web.
  Future<void> share(Uint8List bytes, String fileName) =>
      Printing.sharePdf(bytes: bytes, filename: fileName);

  /// CSV file: share sheet on phones (anchored to [origin] on iPad),
  /// download on web.
  Future<void> shareCsv(String csv, String fileName, {Rect? origin}) =>
      SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              utf8.encode(csv),
              mimeType: 'text/csv',
              name: fileName,
            ),
          ],
          fileNameOverrides: [fileName],
          subject: fileName,
          sharePositionOrigin: origin,
        ),
      );
}

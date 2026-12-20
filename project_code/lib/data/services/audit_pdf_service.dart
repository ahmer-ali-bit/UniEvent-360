import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/formatters.dart';
import '../../features/audit/logic/audit_logic.dart';
import '../models/audit_log_model.dart';

/// M30 — Audit Logs PDF (landscape table) made on the device.
/// Sharing goes through `ReportPdfService.share`.
class AuditPdfService {
  const AuditPdfService();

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

  /// [scope] = filters in words, e.g. "This month · Refund processed".
  Future<Uint8List> build(
    List<AuditLogModel> logs, {
    required String scope,
    required int total,
    required DateTime at,
  }) async {
    final doc = pw.Document(
      title: 'Audit Logs',
      theme: await (_theme ??= _load()),
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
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
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Audit Logs',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 19,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        scope,
                        style: const pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 10,
                        ),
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
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: const pw.BoxDecoration(
              color: _amber,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Text(
              logs.length < total
                  ? 'Showing the latest ${Formatters.number(logs.length)} '
                        'of ${Formatters.number(total)} logs. Logs cannot be '
                        'edited or deleted.'
                  : '${Formatters.number(logs.length)} logs. Logs cannot be '
                        'edited or deleted.',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
          pw.SizedBox(height: 10),
          if (logs.isEmpty)
            _note('No logs for these filters.')
          else
            pw.TableHelper.fromTextArray(
              headers: const [
                'Time (PKT)',
                'Action',
                'Actor',
                'Target',
                'Details',
              ],
              data: [
                for (final l in logs)
                  [
                    AuditLogic.when(l.createdAt),
                    AuditLogic.title(l),
                    '${l.actorName}\n${l.actorRole.label}',
                    l.targetName,
                    switch (AuditLogic.detail(l)) {
                      (final k, final v) => '$k: $v',
                      null => '—',
                    },
                  ],
              ],
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
              ),
              headerDecoration: const pw.BoxDecoration(color: _indigo),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellAlignment: pw.Alignment.topLeft,
              border: const pw.TableBorder(
                horizontalInside: pw.BorderSide(color: _line),
              ),
              columnWidths: const {
                0: pw.FlexColumnWidth(1.5),
                1: pw.FlexColumnWidth(1.6),
                2: pw.FlexColumnWidth(1.5),
                3: pw.FlexColumnWidth(2),
                4: pw.FlexColumnWidth(2.6),
              },
            ),
        ],
      ),
    );
    return doc.save();
  }
}

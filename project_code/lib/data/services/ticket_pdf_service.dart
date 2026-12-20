import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/utils/formatters.dart';
import '../../features/booking/logic/booking_logic.dart';
import '../models/booking_models.dart';

/// One professional e-ticket page per seat (event, attendee, QR and the
/// payment stub), made on the device (free, offline).
class TicketPdfService {
  const TicketPdfService();

  static const PdfColor _indigo = PdfColor.fromInt(0xFF4F46E5);
  static const PdfColor _indigoDark = PdfColor.fromInt(0xFF3730A3);
  static const PdfColor _ink = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _muted = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _line = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _soft = PdfColor.fromInt(0xFFF8FAFC);
  static const PdfColor _tint = PdfColor.fromInt(0xFFEEF2FF);

  Future<pw.ThemeData> _theme() async => pw.ThemeData.withFont(
    base: pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf')),
    bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf')),
  );

  /// [qr] has one QR string per ticket (same order as [tickets]).
  Future<Uint8List> build({
    required BookingModel booking,
    required List<TicketModel> tickets,
    required List<String> qr,
    DateTime? endAt,
  }) async {
    final doc = pw.Document(
      title: 'UniEvent 360 - ${booking.bookingCode}',
      theme: await _theme(),
    );
    final b = booking;
    final h = BookingLogic.holder(b);
    final time = endAt == null
        ? Formatters.time(b.eventStartAt)
        : Formatters.timeRange(b.eventStartAt, endAt);
    final reference = b.transactionId ?? b.payment?.reference;

    pw.Widget label(String text, {PdfColor color = _muted}) => pw.Text(
      text.toUpperCase(),
      style: pw.TextStyle(
        color: color,
        fontSize: 7.5,
        letterSpacing: 1,
        fontWeight: pw.FontWeight.bold,
      ),
    );

    pw.Widget fact(String k, String v, {bool strong = false}) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 10),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          label(k),
          pw.SizedBox(height: 2),
          pw.Text(
            v,
            style: pw.TextStyle(
              color: strong ? _indigo : _ink,
              fontSize: strong ? 12 : 10.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );

    pw.Widget dashed() => pw.Container(
      margin: const pw.EdgeInsets.symmetric(horizontal: 24),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(
            color: _line,
            width: 1.4,
            style: pw.BorderStyle.dashed,
          ),
        ),
      ),
    );

    pw.Widget infoCell(String k, String v) => pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: const pw.BoxDecoration(
          color: _tint,
          borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            label(k, color: _indigo),
            pw.SizedBox(height: 3),
            pw.Text(
              v,
              maxLines: 2,
              style: pw.TextStyle(
                color: _ink,
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );

    pw.Widget page(TicketModel t, String data, int i) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border.all(color: _line, width: 1.2),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(18)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // ── Header band ──
              pw.Container(
                padding: const pw.EdgeInsets.fromLTRB(24, 20, 24, 20),
                decoration: const pw.BoxDecoration(
                  gradient: pw.LinearGradient(colors: [_indigo, _indigoDark]),
                  borderRadius: pw.BorderRadius.only(
                    topLeft: pw.Radius.circular(17),
                    topRight: pw.Radius.circular(17),
                  ),
                ),
                child: pw.Row(
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'UniEvent 360',
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.Text(
                          'Official e-ticket',
                          style: const pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                    pw.Spacer(),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.white),
                        borderRadius: const pw.BorderRadius.all(
                          pw.Radius.circular(20),
                        ),
                      ),
                      child: pw.Text(
                        tickets.length > 1
                            ? BookingLogic.ticketLabel(i, tickets.length)
                            : 'E-TICKET',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 8,
                          letterSpacing: 1.2,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // ── Event ──
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(24, 20, 24, 18),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      b.eventTitle,
                      style: pw.TextStyle(
                        color: _ink,
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 14),
                    pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        infoCell(
                          'Date',
                          Formatters.dateWithDay(b.eventStartAt),
                        ),
                        pw.SizedBox(width: 8),
                        infoCell('Time', time),
                        pw.SizedBox(width: 8),
                        infoCell(
                          'Venue',
                          b.venueName.isEmpty ? 'To be announced' : b.venueName,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              dashed(),
              // ── Attendee + QR ──
              pw.Padding(
                padding: const pw.EdgeInsets.all(24),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          label('Attendee', color: _indigo),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            h.name,
                            style: pw.TextStyle(
                              color: _ink,
                              fontSize: 17,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.Text(
                            h.roll ?? 'Guest (walk-in)',
                            style: const pw.TextStyle(
                              color: _muted,
                              fontSize: 10,
                              letterSpacing: 0.6,
                            ),
                          ),
                          pw.SizedBox(height: 16),
                          if (h.department case final d?) fact('Department', d),
                          if (h.batch case final x?) fact('Batch', x),
                          if (h.email case final e?) fact('Email', e),
                          fact('Ticket type', t.tierName),
                          fact(
                            'Price',
                            Formatters.currency(t.price, freeLabel: true),
                            strong: true,
                          ),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 20),
                    pw.Column(
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.all(12),
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(color: _line, width: 1.5),
                            borderRadius: const pw.BorderRadius.all(
                              pw.Radius.circular(14),
                            ),
                          ),
                          child: pw.BarcodeWidget(
                            barcode: pw.Barcode.qrCode(),
                            data: data,
                            width: 170,
                            height: 170,
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        label('Ticket ID'),
                        pw.Text(
                          t.ticketId.substring(0, 8).toUpperCase(),
                          style: pw.TextStyle(
                            color: _indigo,
                            fontSize: 13,
                            letterSpacing: 2,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'Scan at the gate',
                          style: const pw.TextStyle(color: _muted, fontSize: 8),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              dashed(),
              // ── Payment stub ──
              pw.Container(
                margin: const pw.EdgeInsets.all(16),
                padding: const pw.EdgeInsets.fromLTRB(16, 14, 16, 4),
                decoration: const pw.BoxDecoration(
                  color: _soft,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          fact('Booking ID', '#${b.bookingCode}'),
                          fact('Paid with', BookingLogic.paidWith(b)),
                        ],
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          fact(
                            'Total',
                            Formatters.currency(b.total, freeLabel: true),
                          ),
                          if (reference != null)
                            fact('Transaction ID', reference),
                        ],
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          if (b.confirmedAt case final at?)
                            fact('Confirmed', Formatters.dateTime(at)),
                          fact(
                            'Seat',
                            b.quantity > 1
                                ? '${t.seat} of ${b.quantity}'
                                : 'General entry',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 14),
        pw.Text(
          'One QR = one entry. Keep internet on: the scanner checks it online. '
          'Carry your university ID card. Do not share this ticket.',
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(color: _muted, fontSize: 8.5),
        ),
      ],
    );

    for (var i = 0; i < tickets.length && i < qr.length; i++) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (_) => page(tickets[i], qr[i], i),
        ),
      );
    }
    return doc.save();
  }

  /// Share sheet on phones, download on web.
  Future<void> share(Uint8List bytes, String fileName) =>
      Printing.sharePdf(bytes: bytes, filename: fileName);
}

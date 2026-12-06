import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../features/certificates/logic/certificate_art.dart';
import '../../features/certificates/logic/certificate_logic.dart';

/// M14 — the certificate as an A4 PDF, drawn on the device from the SAME
/// [CertificateArt.layout] as the screen (free, offline, nothing uploaded).
class CertificatePdfService {
  const CertificatePdfService();

  static Future<Map<CertFont, pw.Font>>? _fonts;

  static Future<Map<CertFont, pw.Font>> _load() async {
    Future<pw.Font> f(String name) async =>
        pw.Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
    return {
      CertFont.heading: await f('Cinzel-Bold'),
      CertFont.title: await f('PlayfairDisplay-SemiBold'),
      CertFont.script: await f('GreatVibes-Regular'),
      CertFont.sans: await f('Inter-Regular'),
      CertFont.sansBold: await f('Inter-Bold'),
    };
  }

  static PdfColor _color(CertInk ink) => PdfColor.fromInt(ink.argb);

  Future<Uint8List> build(CertificateModel c) async {
    final fonts = await (_fonts ??= _load());
    final layout = CertificateArt.layout(c);
    final fallback = [fonts[CertFont.sans]!];

    pw.TextStyle style(CertFont font, double size, CertInk ink, double sp) =>
        pw.TextStyle(
          font: fonts[font],
          fontFallback: fallback,
          fontSize: size,
          lineSpacing: size * 0.25,
          letterSpacing: sp,
          color: _color(ink),
        );

    pw.Widget text(CertText t) {
      final w = pw.Text(
        t.text,
        textAlign: pw.TextAlign.center,
        maxLines: t.maxLines,
        softWrap: t.maxLines > 1,
        style: style(t.font, t.size, t.ink, t.spacing),
      );
      return pw.Positioned(
        left: t.x - t.width / 2,
        top: t.y,
        child: pw.SizedBox(
          width: t.width,
          height: t.height,
          child: pw.Center(
            child: t.fit ? pw.FittedBox(fit: pw.BoxFit.scaleDown, child: w) : w,
          ),
        ),
      );
    }

    // PDF y grows upwards → rotations turn the other way.
    pw.Widget glyph(CertGlyph g) => pw.Positioned(
      left: g.x - 6,
      top: g.y - 6,
      child: pw.SizedBox(
        width: 12,
        height: 12,
        child: pw.Transform.rotate(
          angle: -g.angle,
          child: pw.Center(
            child: pw.Text(
              g.char,
              style: style(CertFont.sansBold, 7.2, CertInk.gold, 0),
            ),
          ),
        ),
      ),
    );

    void paint(PdfGraphics canvas, PdfPoint size) {
      for (final s in layout.shapes) {
        if (s.points.isEmpty) continue;
        final (x0, y0) = s.points.first;
        canvas.moveTo(x0, size.y - y0);
        for (final (x, y) in s.points.skip(1)) {
          canvas.lineTo(x, size.y - y);
        }
        if (s.filled) {
          canvas
            ..closePath()
            ..setFillColor(_color(s.ink))
            ..fillPath();
        } else {
          canvas
            ..setStrokeColor(_color(s.ink))
            ..setLineWidth(s.stroke)
            ..setLineJoin(PdfLineJoin.round)
            ..setLineCap(PdfLineCap.round)
            ..strokePath(close: s.closed);
        }
      }
    }

    final doc = pw.Document(
      title: 'Certificate - ${c.eventTitle}',
      author: 'UniEvent 360',
      subject: c.code,
    );
    doc.addPage(
      pw.Page(
        pageFormat: const PdfPageFormat(
          CertificateArt.width,
          CertificateArt.height,
        ),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.SizedBox(
          width: layout.width,
          height: layout.height,
          child: pw.Stack(
            children: [
              pw.Positioned.fill(
                child: pw.CustomPaint(
                  size: PdfPoint(layout.width, layout.height),
                  painter: paint,
                ),
              ),
              for (final t in layout.texts) text(t),
              for (final g in layout.glyphs) glyph(g),
            ],
          ),
        ),
      ),
    );
    return doc.save();
  }

  /// Share sheet ("Save to Files") on phones, a download on web.
  Future<void> save(Uint8List bytes, CertificateModel c) =>
      Printing.sharePdf(bytes: bytes, filename: CertificateLogic.fileName(c));
}

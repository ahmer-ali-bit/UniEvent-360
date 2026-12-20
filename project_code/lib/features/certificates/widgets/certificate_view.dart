import 'package:material_ui/material_ui.dart';

import '../logic/certificate_art.dart';
import '../logic/certificate_logic.dart';

/// Flutter text style of a certificate font (same fonts as the PDF).
TextStyle certStyle(CertFont font, double size, CertInk ink, double spacing) {
  final (family, weight) = switch (font) {
    CertFont.heading => ('Cinzel', FontWeight.w700),
    CertFont.title => ('Playfair', FontWeight.w600),
    CertFont.script => ('GreatVibes', FontWeight.w400),
    CertFont.sans => ('Inter', FontWeight.w400),
    CertFont.sansBold => ('Inter', FontWeight.w700),
  };
  return TextStyle(
    fontFamily: family,
    fontFamilyFallback: const ['Inter'],
    fontWeight: weight,
    fontSize: size,
    height: 1.25,
    letterSpacing: spacing,
    color: Color(ink.argb),
  );
}

/// Draws a [CertLayout] at its own size (points). Wrap it in a FittedBox.
class CertificateCanvas extends StatelessWidget {
  const CertificateCanvas({super.key, required this.layout});

  final CertLayout layout;

  Widget _text(CertText t) {
    final text = Text(
      t.text,
      textAlign: TextAlign.center,
      maxLines: t.maxLines,
      overflow: TextOverflow.ellipsis,
      softWrap: t.maxLines > 1,
      style: certStyle(t.font, t.size, t.ink, t.spacing),
    );
    return Positioned(
      left: t.x - t.width / 2,
      top: t.y,
      width: t.width,
      height: t.height,
      child: Center(
        child: t.fit ? FittedBox(fit: BoxFit.scaleDown, child: text) : text,
      ),
    );
  }

  Widget _glyph(CertGlyph g) => Positioned(
    left: g.x - 6,
    top: g.y - 6,
    width: 12,
    height: 12,
    child: Transform.rotate(
      angle: g.angle,
      child: Center(
        child: Text(
          g.char,
          style: certStyle(CertFont.sansBold, 7.2, CertInk.gold, 0),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: layout.width,
      height: layout.height,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _ShapesPainter(layout.shapes)),
          ),
          for (final t in layout.texts) _text(t),
          for (final g in layout.glyphs) _glyph(g),
        ],
      ),
    );
  }
}

class _ShapesPainter extends CustomPainter {
  const _ShapesPainter(this.shapes);

  final List<CertShape> shapes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in shapes) {
      if (s.points.isEmpty) continue;
      final (x0, y0) = s.points.first;
      final path = Path()..moveTo(x0, y0);
      for (final (x, y) in s.points.skip(1)) {
        path.lineTo(x, y);
      }
      if (s.closed) path.close();
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..color = Color(s.ink.argb)
          ..style = s.filled ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = s.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ShapesPainter old) => old.shapes != shapes;
}

/// The full A4 certificate, scaled to the available width.
class CertificateView extends StatelessWidget {
  const CertificateView({super.key, required this.certificate});

  final CertificateModel certificate;

  @override
  Widget build(BuildContext context) {
    final layout = CertificateArt.layout(certificate);
    return Semantics(
      label:
          'Certificate of participation for ${certificate.holderName}, '
          '${certificate.eventTitle}',
      child: RepaintBoundary(
        child: AspectRatio(
          aspectRatio: layout.width / layout.height,
          child: FittedBox(child: CertificateCanvas(layout: layout)),
        ),
      ),
    );
  }
}

/// Small landscape preview for the grid cards.
class CertificateThumb extends StatelessWidget {
  const CertificateThumb({super.key, required this.certificate});

  final CertificateModel certificate;

  @override
  Widget build(BuildContext context) {
    final layout = CertificateArt.thumb(certificate);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AspectRatio(
          aspectRatio: layout.width / layout.height,
          child: FittedBox(child: CertificateCanvas(layout: layout)),
        ),
      ),
    );
  }
}

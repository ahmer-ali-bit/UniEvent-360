import 'dart:math' as math;

import 'certificate_logic.dart';

/// Inks of the certificate artwork (a printed document, so it keeps its
/// own navy + gold colours in light and dark mode).
enum CertInk {
  navy(0xFF102347),
  navyDeep(0xFF0A1730),
  gold(0xFFC9A44C),
  goldLight(0xFFE8CF8A),
  cream(0xFFFBF7EE),
  ink(0xFF1F2937),
  muted(0xFF5B6475);

  const CertInk(this.argb);
  final int argb;
}

enum CertFont { heading, title, script, sans, sansBold }

typedef CertPoint = (double, double);

/// A filled or stroked polygon / polyline.
class CertShape {
  const CertShape(this.points, this.ink, {this.stroke = 0, this.closed = true});

  final List<CertPoint> points;
  final CertInk ink;

  /// 0 = filled, otherwise the line width.
  final double stroke;
  final bool closed;

  bool get filled => stroke == 0;
}

/// Centred text in a box: [x] is the centre, [y] the top.
class CertText {
  const CertText(
    this.text,
    this.x,
    this.y,
    this.width,
    this.height,
    this.font,
    this.size,
    this.ink, {
    this.spacing = 0,
    this.maxLines = 1,
    this.fit = false,
  });

  final String text;
  final double x;
  final double y;
  final double width;
  final double height;
  final CertFont font;
  final double size;
  final CertInk ink;
  final double spacing;
  final int maxLines;

  /// Shrink to fit the box (long names / titles).
  final bool fit;
}

/// One letter on the seal ring, rotated by [angle] (radians, clockwise).
class CertGlyph {
  const CertGlyph(this.char, this.x, this.y, this.angle);
  final String char;
  final double x;
  final double y;
  final double angle;
}

class CertLayout {
  const CertLayout(
    this.width,
    this.height,
    this.shapes,
    this.texts,
    this.glyphs,
  );
  final double width;
  final double height;
  final List<CertShape> shapes;
  final List<CertText> texts;
  final List<CertGlyph> glyphs;
}

/// The ONE layout of the certificate (A4 portrait, points, top-left
/// origin). The screen and the PDF both draw exactly this, so the
/// download looks the same as the preview.
abstract final class CertificateArt {
  static const double width = 595;
  static const double height = 842;
  static const double thumbWidth = 320;
  static const double thumbHeight = 200;

  static const _seal = (width - 182.0, 676.0);
  static const _sealR = 50.0;

  static List<CertPoint> rect(double l, double t, double r, double b) => [
    (l, t),
    (r, t),
    (r, b),
    (l, b),
  ];

  /// Rectangle with cut corners.
  static List<CertPoint> octagon(
    double l,
    double t,
    double r,
    double b,
    double cut,
  ) => [
    (l + cut, t),
    (r - cut, t),
    (r, t + cut),
    (r, b - cut),
    (r - cut, b),
    (l + cut, b),
    (l, b - cut),
    (l, t + cut),
  ];

  static List<CertPoint> circle(
    double cx,
    double cy,
    double r, {
    int steps = 72,
  }) => [
    for (var i = 0; i < steps; i++)
      (
        cx + r * math.cos(2 * math.pi * i / steps),
        cy + r * math.sin(2 * math.pi * i / steps),
      ),
  ];

  /// Rotated ellipse (a laurel leaf).
  static List<CertPoint> leaf(
    double cx,
    double cy,
    double rx,
    double ry,
    double angle,
  ) {
    final c = math.cos(angle), s = math.sin(angle);
    return [
      for (var i = 0; i < 20; i++)
        () {
          final t = 2 * math.pi * i / 20;
          final x = rx * math.cos(t), y = ry * math.sin(t);
          return (cx + x * c - y * s, cy + x * s + y * c);
        }(),
    ];
  }

  static List<CertPoint> diamond(double cx, double cy, double r) => [
    (cx, cy - r),
    (cx + r, cy),
    (cx, cy + r),
    (cx - r, cy),
  ];

  /// Gold rule with a diamond in the middle.
  static List<CertShape> divider(double cx, double y, double half) => [
    CertShape(
      [(cx - half, y), (cx - 9, y)],
      CertInk.gold,
      stroke: 0.9,
      closed: false,
    ),
    CertShape(
      [(cx + 9, y), (cx + half, y)],
      CertInk.gold,
      stroke: 0.9,
      closed: false,
    ),
    CertShape(diamond(cx, y, 4), CertInk.gold),
    CertShape(diamond(cx - 13, y, 1.8), CertInk.gold),
    CertShape(diamond(cx + 13, y, 1.8), CertInk.gold),
  ];

  /// Graduation cap inside a laurel wreath.
  static List<CertShape> emblem(double cx, double cy, double s) {
    final shapes = <CertShape>[];
    for (final right in [false, true]) {
      for (var i = 0; i < 7; i++) {
        final left = (112 + i * 20) * math.pi / 180;
        final a = right ? math.pi - left : left;
        final x = cx + math.cos(a) * 30 * s;
        final y = cy + math.sin(a) * 30 * s + 4 * s;
        final tilt = right ? -0.45 : 0.45;
        shapes.add(
          CertShape(
            leaf(x, y, 6.4 * s, 2.5 * s, a + math.pi / 2 + tilt),
            CertInk.gold,
          ),
        );
      }
    }
    shapes.addAll([
      CertShape([
        (cx - 13 * s, cy + 1 * s),
        (cx - 13 * s, cy + 10 * s),
        (cx, cy + 15 * s),
        (cx + 13 * s, cy + 10 * s),
        (cx + 13 * s, cy + 1 * s),
        (cx, cy + 6 * s),
      ], CertInk.navy),
      CertShape([
        (cx - 24 * s, cy - 4 * s),
        (cx, cy - 15 * s),
        (cx + 24 * s, cy - 4 * s),
        (cx, cy + 7 * s),
      ], CertInk.navy),
      CertShape(
        [
          (cx, cy - 4 * s),
          (cx + 19 * s, cy - 2 * s),
          (cx + 19 * s, cy + 10 * s),
        ],
        CertInk.gold,
        stroke: 1.3 * s,
        closed: false,
      ),
      CertShape(
        rect(cx + 17 * s, cy + 9 * s, cx + 21 * s, cy + 15 * s),
        CertInk.gold,
      ),
    ]);
    return shapes;
  }

  static List<CertGlyph> _arc(
    String text,
    double cx,
    double cy,
    double r,
    double from,
    double to, {
    required bool bottom,
  }) {
    final chars = text.split('');
    final step = chars.length < 2 ? 0.0 : (to - from) / (chars.length - 1);
    return [
      for (final (i, ch) in chars.indexed)
        () {
          final a = from + step * i;
          return CertGlyph(
            ch,
            cx + r * math.cos(a),
            cy + r * math.sin(a),
            bottom ? a - math.pi / 2 : a + math.pi / 2,
          );
        }(),
    ];
  }

  /// Long event titles get a smaller font (2–3 lines max).
  static double titleSize(String title) => title.length <= 34
      ? 24
      : title.length <= 64
      ? 20
      : 15;

  /// Full A4 certificate.
  static CertLayout layout(CertificateModel c) {
    const w = width, h = height, cx = width / 2;
    final (sx, sy) = _seal;
    final shapes = <CertShape>[
      CertShape(rect(0, 0, w, h), CertInk.navy),
      CertShape(rect(12, 12, w - 12, h - 12), CertInk.gold, stroke: 1.2),
      // Stepped corner brackets on the navy border.
      for (final (x, y, dx, dy) in [
        (20.0, 20.0, 1.0, 1.0),
        (w - 20, 20.0, -1.0, 1.0),
        (20.0, h - 20, 1.0, -1.0),
        (w - 20, h - 20, -1.0, -1.0),
      ])
        CertShape(
          [(x, y + dy * 38), (x, y), (x + dx * 38, y)],
          CertInk.goldLight,
          stroke: 1,
          closed: false,
        ),
      CertShape(octagon(34, 34, w - 34, h - 34, 46), CertInk.cream),
      CertShape(octagon(34, 34, w - 34, h - 34, 46), CertInk.gold, stroke: 3),
      CertShape(octagon(44, 44, w - 44, h - 44, 40), CertInk.gold, stroke: 0.8),
      // Gold ribbon across the bottom-right corner.
      CertShape([
        (w - 204, h - 12),
        (w - 12, h - 204),
        (w - 12, h - 178),
        (w - 178, h - 12),
      ], CertInk.gold),
      CertShape([
        (w - 232, h - 12),
        (w - 12, h - 232),
        (w - 12, h - 224),
        (w - 224, h - 12),
      ], CertInk.goldLight),
      CertShape([
        (w - 150, h - 12),
        (w - 12, h - 150),
        (w - 12, h - 12),
      ], CertInk.navyDeep),
      ...emblem(cx, 116, 1.15),
      ...divider(cx, 430, 160),
      ...divider(cx, 552, 92),
      CertShape(
        [(104, 682), (256, 682)],
        CertInk.gold,
        stroke: 0.9,
        closed: false,
      ),
      // Seal.
      CertShape(circle(sx, sy, _sealR), CertInk.navy),
      CertShape(circle(sx, sy, _sealR), CertInk.gold, stroke: 2.6),
      CertShape(circle(sx, sy, _sealR - 5), CertInk.gold, stroke: 0.7),
      CertShape(circle(sx, sy, 24), CertInk.gold, stroke: 1),
      CertShape(diamond(sx - 37, sy, 2.2), CertInk.gold),
      CertShape(diamond(sx + 37, sy, 2.2), CertInk.gold),
      ...divider(cx, 780, 70),
    ];
    final texts = <CertText>[
      const CertText(
        'UniEvent 360',
        cx,
        154,
        300,
        20,
        CertFont.sansBold,
        14,
        CertInk.navy,
      ),
      const CertText(
        'CERTIFICATE',
        cx,
        184,
        500,
        66,
        CertFont.heading,
        50,
        CertInk.navy,
        spacing: 3,
        fit: true,
      ),
      const CertText(
        'OF PARTICIPATION',
        cx,
        252,
        400,
        26,
        CertFont.heading,
        19,
        CertInk.gold,
        spacing: 3,
      ),
      const CertText(
        'This is to certify that',
        cx,
        312,
        400,
        20,
        CertFont.sans,
        13,
        CertInk.ink,
      ),
      CertText(
        c.holderName,
        cx,
        338,
        430,
        84,
        CertFont.script,
        58,
        CertInk.navy,
        fit: true,
      ),
      const CertText(
        'has successfully participated in',
        cx,
        450,
        400,
        20,
        CertFont.sans,
        13,
        CertInk.ink,
      ),
      CertText(
        c.eventTitle,
        cx,
        474,
        440,
        66,
        CertFont.title,
        titleSize(c.eventTitle),
        CertInk.navy,
        maxLines: titleSize(c.eventTitle) < 18 ? 3 : 2,
      ),
      CertText(
        CertificateLogic.longDate(c.date),
        cx,
        566,
        300,
        20,
        CertFont.sans,
        13,
        CertInk.ink,
      ),
      CertText(
        'Organized by ${c.issuer}',
        cx,
        590,
        420,
        16,
        CertFont.sans,
        9.5,
        CertInk.muted,
        fit: true,
      ),
      CertText(
        c.organizerName,
        180,
        634,
        190,
        46,
        CertFont.script,
        28,
        CertInk.navy,
        fit: true,
      ),
      CertText(
        c.organizerName,
        180,
        688,
        190,
        15,
        CertFont.sansBold,
        10,
        CertInk.ink,
        fit: true,
      ),
      const CertText(
        'Event Organizer',
        180,
        704,
        190,
        14,
        CertFont.sans,
        9,
        CertInk.muted,
      ),
      CertText('U', sx, sy - 19, 40, 30, CertFont.heading, 22, CertInk.gold),
      CertText('360', sx, sy + 5, 40, 14, CertFont.sansBold, 9.5, CertInk.gold),
      CertText(
        'Certificate ID:  ${c.code}',
        cx,
        756,
        360,
        16,
        CertFont.sans,
        10,
        CertInk.ink,
        fit: true,
      ),
    ];
    final glyphs = [
      ..._arc(
        'UNIEVENT 360',
        sx,
        sy,
        36,
        -math.pi * 0.86,
        -math.pi * 0.14,
        bottom: false,
      ),
      ..._arc(
        'EMPOWERING EVENTS',
        sx,
        sy,
        36,
        math.pi * 0.90,
        math.pi * 0.10,
        bottom: true,
      ),
    ];
    return CertLayout(w, h, shapes, texts, glyphs);
  }

  /// Small landscape card for the grid (screen only).
  static CertLayout thumb(CertificateModel c) {
    const w = thumbWidth, h = thumbHeight, cx = thumbWidth / 2;
    final shapes = <CertShape>[
      CertShape(rect(0, 0, w, h), CertInk.navy),
      CertShape(octagon(10, 10, w - 10, h - 10, 18), CertInk.cream),
      CertShape(octagon(10, 10, w - 10, h - 10, 18), CertInk.gold, stroke: 2),
      CertShape(octagon(15, 15, w - 15, h - 15, 15), CertInk.gold, stroke: 0.6),
      CertShape([
        (w - 70, h),
        (w, h - 70),
        (w, h - 60),
        (w - 60, h),
      ], CertInk.gold),
      CertShape([(w - 46, h), (w, h - 46), (w, h)], CertInk.navyDeep),
      CertShape([(0, 60), (60, 0), (50, 0), (0, 50)], CertInk.gold),
      CertShape([(0, 36), (36, 0), (0, 0)], CertInk.navyDeep),
      ...emblem(cx, 30, 0.42),
      ...divider(cx, 128, 70),
    ];
    final texts = <CertText>[
      const CertText(
        'CERTIFICATE',
        cx,
        44,
        220,
        22,
        CertFont.heading,
        17,
        CertInk.navy,
        spacing: 1,
      ),
      const CertText(
        'OF PARTICIPATION',
        cx,
        65,
        200,
        11,
        CertFont.heading,
        7,
        CertInk.gold,
        spacing: 1,
      ),
      CertText(
        c.holderName,
        cx,
        80,
        220,
        44,
        CertFont.script,
        30,
        CertInk.navy,
        fit: true,
      ),
      const CertText(
        'has successfully participated in',
        cx,
        135,
        220,
        10,
        CertFont.sans,
        6.5,
        CertInk.muted,
      ),
      CertText(
        c.eventTitle,
        cx,
        146,
        230,
        14,
        CertFont.title,
        9,
        CertInk.ink,
        fit: true,
      ),
      CertText(
        CertificateLogic.longDate(c.date),
        cx,
        162,
        200,
        10,
        CertFont.sans,
        6.5,
        CertInk.muted,
      ),
    ];
    return CertLayout(w, h, shapes, texts, const []);
  }
}

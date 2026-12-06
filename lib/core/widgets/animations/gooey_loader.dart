import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';

/// "Liquid" two-dot loader: the dots slide through each other and melt
/// together in the middle (a metaball / gooey effect), then split again.
///
/// Used for slow, important work: "Booking your ticket…", "Processing
/// payment…", "Creating your account…". Short button spinners stay normal.
///
/// How it works: one [AnimationController] repeats 0 → 1. Each frame a
/// [CustomPainter] draws two circles that move in opposite directions and
/// change size. When they get close, a smooth "bridge" (two cubic curves) is
/// drawn between them, so they look like one liquid drop.
class GooeyLoader extends StatefulWidget {
  const GooeyLoader({
    super.key,
    this.size = 56,
    this.color,
    this.duration = const Duration(milliseconds: 1400),
  });

  /// Width of the loader. Height is half of it.
  final double size;
  final Color? color;
  final Duration duration;

  @override
  State<GooeyLoader> createState() => _GooeyLoaderState();
}

class _GooeyLoaderState extends State<GooeyLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduce-motion: keep a still frame (dots apart) instead of looping.
    if (AppMotion.reduced(context)) {
      _c
        ..stop()
        ..value = 0.25;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.size, widget.size / 2),
          painter: _GooeyPainter(
            progress: _c,
            color: widget.color ?? AppColors.primary,
          ),
        ),
      ),
    );
  }
}

class _GooeyPainter extends CustomPainter {
  _GooeyPainter({required this.progress, required this.color})
    : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value * 2 * math.pi;
    final center = size.center(Offset.zero);
    final base = size.height * 0.30; // normal dot radius
    final travel = size.width * 0.28; // how far each dot moves from centre

    // Opposite directions; one grows while the other shrinks.
    final c1 = center + Offset(-travel * math.cos(t), 0);
    final c2 = center + Offset(travel * math.cos(t), 0);
    final r1 = base * (1 + 0.28 * math.sin(t));
    final r2 = base * (1 - 0.28 * math.sin(t));

    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    canvas
      ..drawCircle(c1, r1, paint)
      ..drawCircle(c2, r2, paint);

    final bridge = metaballBridge(c1, r1, c2, r2, maxDistance: base * 4.2);
    if (bridge != null) canvas.drawPath(bridge, paint);
  }

  @override
  bool shouldRepaint(_GooeyPainter old) => old.color != color;
}

/// Classic metaball "bridge" between two circles (based on the well-known
/// algorithm by Hiroyuki Sato). Returns `null` when the circles are too far
/// apart (no bridge) or one fully contains the other (nothing to join).
///
/// [spread] (0–1) controls how wide the neck is; [handle] how round it is.
Path? metaballBridge(
  Offset c1,
  double r1,
  Offset c2,
  double r2, {
  required double maxDistance,
  double spread = 0.5,
  double handle = 2.4,
}) {
  final d = (c1 - c2).distance;
  if (r1 <= 0 || r2 <= 0 || d > maxDistance || d <= (r1 - r2).abs()) {
    return null;
  }

  double safeAcos(double x) => math.acos(x.clamp(-1.0, 1.0));
  Offset polar(Offset c, double angle, double r) =>
      c + Offset(math.cos(angle) * r, math.sin(angle) * r);

  // How much the circles already overlap (0 when they don't touch).
  var u1 = 0.0;
  var u2 = 0.0;
  if (d < r1 + r2) {
    u1 = safeAcos((r1 * r1 + d * d - r2 * r2) / (2 * r1 * d));
    u2 = safeAcos((r2 * r2 + d * d - r1 * r1) / (2 * r2 * d));
  }

  final between = math.atan2(c2.dy - c1.dy, c2.dx - c1.dx);
  final maxSpread = safeAcos((r1 - r2) / d);

  final a1 = between + u1 + (maxSpread - u1) * spread;
  final a2 = between - u1 - (maxSpread - u1) * spread;
  final a3 = between + math.pi - u2 - (math.pi - u2 - maxSpread) * spread;
  final a4 = between - math.pi + u2 + (math.pi - u2 - maxSpread) * spread;

  final p1 = polar(c1, a1, r1);
  final p2 = polar(c1, a2, r1);
  final p3 = polar(c2, a3, r2);
  final p4 = polar(c2, a4, r2);

  // Handle length shrinks as the circles move apart → the neck "snaps".
  final total = r1 + r2;
  final d2 =
      math.min(spread * handle, (p1 - p3).distance / total) *
      math.min(1.0, d * 2 / total);
  final h1 = polar(p1, a1 - math.pi / 2, r1 * d2);
  final h2 = polar(p2, a2 + math.pi / 2, r1 * d2);
  final h3 = polar(p3, a3 + math.pi / 2, r2 * d2);
  final h4 = polar(p4, a4 - math.pi / 2, r2 * d2);

  return Path()
    ..moveTo(p1.dx, p1.dy)
    ..cubicTo(h1.dx, h1.dy, h3.dx, h3.dy, p3.dx, p3.dy)
    ..lineTo(p4.dx, p4.dy)
    ..cubicTo(h4.dx, h4.dy, h2.dx, h2.dy, p2.dx, p2.dy)
    ..close();
}

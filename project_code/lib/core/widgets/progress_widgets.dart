import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';

/// Animated circular progress (e.g. "72% checked in"). [value] is 0..1.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 96,
    this.strokeWidth = 10,
    this.color = AppColors.primary,
    this.center,
  });

  final double value;
  final double size;
  final double strokeWidth;
  final Color color;

  /// Widget in the middle; defaults to the percentage text.
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: v),
      duration: AppMotion.of(context, AppMotion.slow),
      curve: AppMotion.enter,
      builder: (context, animated, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            progress: animated,
            color: color,
            track: p.surfaceVariant,
            stroke: strokeWidth,
          ),
          child: Center(
            child:
                center ??
                FittedBox(
                  child: Padding(
                    padding: EdgeInsets.all(strokeWidth),
                    child: Text(
                      '${(animated * 100).round()}%',
                      style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                    ),
                  ),
                ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.track,
    required this.stroke,
  });
  final double progress;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(r, 0, math.pi * 2, false, base);
    if (progress <= 0) return;
    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * progress, false, fg);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

/// "VIP · 45/50 sold" style bar with label + trailing text.
class LabeledProgressBar extends StatelessWidget {
  const LabeledProgressBar({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    this.trailing,
    this.color = AppColors.primary,
    this.height = 8,
  });

  final String label;
  final num value;
  final num max;

  /// Defaults to "value/max".
  final String? trailing;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ratio = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            AppSpacing.h8,
            Text(
              trailing ?? '$value/$max',
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ],
        ),
        AppSpacing.v8,
        ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: ratio),
            duration: AppMotion.of(context, AppMotion.slow),
            curve: AppMotion.enter,
            builder: (_, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: height,
              color: color,
              backgroundColor: p.surfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

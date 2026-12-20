import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_text_styles.dart';
import '../../theme/app_spacing.dart';

/// Confetti burst + animated check mark (booking confirmed, payment success,
/// certificate earned, badge unlocked). Plays once when first built.
class SuccessCelebration extends StatefulWidget {
  const SuccessCelebration({
    super.key,
    this.title,
    this.message,
    this.size = 96,
    this.color = AppColors.success,
    this.confetti = true,
    this.child,
  });

  final String? title;
  final String? message;

  /// Diameter of the check circle.
  final double size;
  final Color color;
  final bool confetti;

  /// Optional extra content under the message (e.g. buttons).
  final Widget? child;

  @override
  State<SuccessCelebration> createState() => _SuccessCelebrationState();
}

class _SuccessCelebrationState extends State<SuccessCelebration>
    with SingleTickerProviderStateMixin {
  late final ConfettiController _confetti = ConfettiController(
    duration: const Duration(milliseconds: 1200),
  );
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final Animation<double> _circle = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, 0.5, curve: Curves.easeOutBack),
  );
  late final Animation<double> _check = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.4, 1, curve: Curves.easeOutCubic),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _c.value = 1;
    } else {
      _c.forward();
      if (widget.confetti) _confetti.play();
    }
    HapticFeedback.mediumImpact();
  }

  @override
  void dispose() {
    _confetti.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) => Transform.scale(
                  scale: _circle.value,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: widget.color.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    padding: EdgeInsets.all(widget.size * 0.14),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: widget.color,
                        shape: BoxShape.circle,
                      ),
                      child: CustomPaint(
                        painter: _CheckPainter(progress: _check.value),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.title != null) ...[
              AppSpacing.v20,
              Text(
                widget.title!,
                style: AppTextStyles.h2,
                textAlign: TextAlign.center,
              ),
            ],
            if (widget.message != null) ...[
              AppSpacing.v8,
              Text(
                widget.message!,
                style: AppTextStyles.body.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (widget.child != null) ...[AppSpacing.v20, widget.child!],
          ],
        ),
        if (widget.confetti)
          Positioned(
            top: widget.size / 2,
            child: ConfettiWidget(
              confettiController: _confetti,
              blastDirectionality: BlastDirectionality.explosive,
              blastDirection: -pi / 2,
              emissionFrequency: 0.06,
              numberOfParticles: 18,
              maxBlastForce: 22,
              minBlastForce: 8,
              gravity: 0.25,
              colors: const [
                AppColors.primary,
                AppColors.accent,
                AppColors.success,
                AppColors.warning,
                Color(0xFF7C3AED),
              ],
            ),
          ),
      ],
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = size.width * 0.1;
    final path = Path()
      ..moveTo(size.width * 0.27, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.68)
      ..lineTo(size.width * 0.74, size.height * 0.36);
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CheckPainter old) => old.progress != progress;
}

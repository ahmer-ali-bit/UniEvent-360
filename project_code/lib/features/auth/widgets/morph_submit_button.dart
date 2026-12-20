import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';

/// The 3 looks of [MorphSubmitButton].
enum SubmitState { idle, loading, success }

/// ✨ Submit button that MORPHS:
/// idle (full-width button) → loading (shrinks into a circle with the
/// gooey two-dot loader) → success (turns green and draws a ✓).
///
/// The label is clipped while the width shrinks, so it can never overflow.
class MorphSubmitButton extends StatelessWidget {
  const MorphSubmitButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.state = SubmitState.idle,
    this.icon,
    this.color,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;
  final SubmitState state;
  final IconData? icon;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final collapsed = state != SubmitState.idle;
    final enabled = onPressed != null && state == SubmitState.idle;
    final bg = state == SubmitState.success
        ? AppColors.success
        : (color ?? AppColors.primary);
    final d = AppMotion.of(context, const Duration(milliseconds: 420));

    return LayoutBuilder(
      builder: (context, c) {
        final full = c.maxWidth.isFinite ? c.maxWidth : 320.0;
        final label = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: Colors.white),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  this.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.button.copyWith(
                    fontSize: 15,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );

        final Widget content = switch (state) {
          SubmitState.idle => ClipRect(
            key: const ValueKey('idle'),
            // Lets the label keep its full width while the pill shrinks.
            child: OverflowBox(minWidth: 0, maxWidth: full, child: label),
          ),
          SubmitState.loading => GooeyLoader(
            key: const ValueKey('loading'),
            size: height * 0.58,
            color: Colors.white,
          ),
          SubmitState.success => DrawnCheck(
            key: const ValueKey('success'),
            size: height * 0.46,
          ),
        };

        return Semantics(
          button: true,
          enabled: enabled,
          label: switch (state) {
            SubmitState.idle => null,
            SubmitState.loading => 'Please wait',
            SubmitState.success => 'Done',
          },
          child: Center(
            child: AnimatedOpacity(
              duration: AppMotion.fast,
              opacity: onPressed == null && !collapsed ? 0.5 : 1,
              child: AppPressable(
                onTap: enabled ? onPressed : null,
                enabled: enabled,
                child: AnimatedContainer(
                  duration: d,
                  curve: Curves.easeInOutCubic,
                  width: collapsed ? height : full,
                  height: height,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(
                      collapsed ? height / 2 : AppRadius.md,
                    ),
                    boxShadow: isDark || !enabled && !collapsed
                        ? null
                        : [
                            BoxShadow(
                              color: bg.withValues(alpha: 0.32),
                              blurRadius: collapsed ? 18 : 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                  ),
                  child: AnimatedSwitcher(
                    duration: AppMotion.of(context, AppMotion.normal),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, a) => FadeTransition(
                      opacity: a,
                      child: ScaleTransition(scale: a, child: child),
                    ),
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// ✨ A ✓ that draws itself stroke-by-stroke with a small pop.
class DrawnCheck extends StatelessWidget {
  const DrawnCheck({
    super.key,
    this.size = 24,
    this.color = Colors.white,
    this.strokeWidth = 3.2,
  });

  final double size;
  final Color color;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.of(context, const Duration(milliseconds: 520)),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => Transform.scale(
        scale: 0.7 + 0.3 * Curves.easeOutBack.transform(t),
        child: CustomPaint(
          size: Size.square(size),
          painter: _CheckPainter(t, color, strokeWidth),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.t, this.color, this.strokeWidth);
  final double t;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(s.width * 0.16, s.height * 0.54)
      ..lineTo(s.width * 0.42, s.height * 0.78)
      ..lineTo(s.width * 0.86, s.height * 0.26);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.t != t || old.color != color;
}

/// ✨ Shakes its child left-right every time [trigger] changes
/// (wrong password, invalid form, "not verified yet").
class ShakeOnTrigger extends StatefulWidget {
  const ShakeOnTrigger({
    super.key,
    required this.trigger,
    required this.child,
    this.amount = 10,
  });

  /// Increase this number (e.g. `_shake++`) to play the shake once.
  final int trigger;
  final Widget child;

  /// Max sideways movement in pixels.
  final double amount;

  @override
  State<ShakeOnTrigger> createState() => _ShakeOnTriggerState();
}

class _ShakeOnTriggerState extends State<ShakeOnTrigger>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
  );

  @override
  void didUpdateWidget(ShakeOnTrigger old) {
    super.didUpdateWidget(old);
    if (widget.trigger != old.trigger && !AppMotion.reduced(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value;
        // 4 swings that get smaller and smaller.
        final dx = math.sin(t * math.pi * 8) * widget.amount * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}

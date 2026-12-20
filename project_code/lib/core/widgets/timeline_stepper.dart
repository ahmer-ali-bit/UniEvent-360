import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'animations/staggered_item.dart';

enum TimelineStepState { done, current, upcoming, failed }

class TimelineStep {
  const TimelineStep({
    required this.title,
    this.subtitle,
    this.trailing,
    this.icon,
    this.state = TimelineStepState.upcoming,
  });
  final String title;
  final String? subtitle;

  /// Right side text (e.g. a time "May 20, 10:00 AM").
  final String? trailing;

  /// Overrides the default dot icon of the [state].
  final IconData? icon;
  final TimelineStepState state;
}

/// Vertical timeline (approval tracking, booking status, event lifecycle).
/// Done = green ✓, current = amber pulsing dot + dashed line, failed = red,
/// upcoming = grey. A state change animates the dot, title and line.
class TimelineStepper extends StatelessWidget {
  const TimelineStepper({super.key, required this.steps});
  final List<TimelineStep> steps;

  static Color colorOf(BuildContext context, TimelineStepState s) =>
      switch (s) {
        TimelineStepState.done => AppColors.success,
        TimelineStepState.current => AppColors.warning,
        TimelineStepState.failed => AppColors.error,
        TimelineStepState.upcoming => context.palette.textHint,
      };

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _StepRow(
            step: steps[i],
            next: i < steps.length - 1 ? steps[i + 1].state : null,
          ).staggered(i),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.next});

  final TimelineStep step;

  /// State of the next step (null = last step, no line).
  final TimelineStepState? next;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = step.state;
    final color = TimelineStepper.colorOf(context, s);
    final duration = AppMotion.of(context, AppMotion.normal);
    final next = this.next;
    final reached =
        s == TimelineStepState.done && next != TimelineStepState.upcoming;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                _StepDot(step: step),
                if (next != null)
                  Expanded(
                    child: _Connector(
                      color: reached
                          ? AppColors.success
                          : s == TimelineStepState.current
                          ? AppColors.warning
                          : p.border,
                      dashed: !reached,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: next != null ? 18 : 0, top: 3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AnimatedDefaultTextStyle(
                          duration: duration,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: s == TimelineStepState.upcoming
                                ? p.textSecondary
                                : color,
                            fontWeight: s == TimelineStepState.upcoming
                                ? FontWeight.w500
                                : FontWeight.w700,
                          ),
                          child: Text(step.title),
                        ),
                      ),
                      if (step.trailing case final t?) ...[
                        const SizedBox(width: 8),
                        Text(
                          t,
                          style: AppTextStyles.caption.copyWith(
                            color: p.textHint,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (step.subtitle case final sub?)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        sub,
                        style: AppTextStyles.caption.copyWith(
                          color: s == TimelineStepState.current
                              ? AppColors.warning
                              : p.textSecondary,
                          fontWeight: s == TimelineStepState.current
                              ? FontWeight.w600
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.step});
  final TimelineStep step;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = step.state;
    final color = TimelineStepper.colorOf(context, s);
    final icon =
        step.icon ??
        switch (s) {
          TimelineStepState.done => Icons.check_rounded,
          TimelineStepState.current => Icons.hourglass_top_rounded,
          TimelineStepState.failed => Icons.close_rounded,
          TimelineStepState.upcoming => Icons.crop_square_rounded,
        };
    final Widget dot = switch (s) {
      TimelineStepState.done || TimelineStepState.failed => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icon, size: 16, color: Colors.white),
      ),
      TimelineStepState.current => _Pulse(
        color: color,
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 15, color: Colors.white),
        ),
      ),
      TimelineStepState.upcoming => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: p.surface,
          shape: BoxShape.circle,
          border: Border.all(color: p.border, width: 1.6),
        ),
        child: Icon(icon, size: 13, color: p.textHint),
      ),
    };
    return SizedBox.square(
      dimension: 30,
      child: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.slow),
        switchInCurve: AppMotion.bounce,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: a, child: child),
        ),
        child: Center(key: ValueKey((s, icon)), child: dot),
      ),
    );
  }
}

/// Soft ring that breathes around the current step.
class _Pulse extends StatelessWidget {
  const _Pulse({required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.25),
              ),
            )
            .animate(onPlay: (c) => c.repeat())
            .scaleXY(begin: 1, end: 1.55, duration: 1400.ms)
            .fadeOut(duration: 1400.ms, curve: Curves.easeOut),
        child,
      ],
    );
  }
}

class _Connector extends StatelessWidget {
  const _Connector({required this.color, required this.dashed});
  final Color color;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: AppMotion.of(context, AppMotion.slow),
        builder: (context, c, _) => CustomPaint(
          painter: _LinePainter(color: c ?? color, dashed: dashed),
          child: const SizedBox(width: 2, height: double.infinity),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({required this.color, required this.dashed});
  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final x = size.width / 2;
    if (!dashed) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      return;
    }
    for (var y = 0.0; y < size.height; y += 7) {
      final end = (y + 4).clamp(0, size.height).toDouble();
      canvas.drawLine(Offset(x, y), Offset(x, end), paint);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.color != color || old.dashed != dashed;
}

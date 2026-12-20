import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Indigo gradient header used on dashboards / profile tops.
/// Content sits inside SafeArea; decorative circles add depth.
class GradientHeader extends StatelessWidget {
  const GradientHeader({
    super.key,
    required this.child,
    this.gradient = AppColors.primaryGradient,
    this.bottomRadius = AppRadius.xl,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.page,
      AppSpacing.md,
      AppSpacing.page,
      AppSpacing.xxl,
    ),
    this.safeTop = true,
  });

  final Widget child;
  final Gradient gradient;
  final double bottomRadius;
  final EdgeInsets padding;
  final bool safeTop;

  /// Simple "Hello, Ahmer 👋 / subtitle" variant.
  factory GradientHeader.greeting({
    Key? key,
    required String title,
    String? subtitle,
    Widget? trailing,
    Widget? bottom,
  }) {
    return GradientHeader(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.h2.copyWith(color: Colors.white),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTextStyles.body.copyWith(
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          if (bottom != null) ...[AppSpacing.v16, bottom],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.vertical(
        bottom: Radius.circular(bottomRadius),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: gradient),
        child: Stack(
          children: [
            Positioned(right: -40, top: -30, child: _circle(140, 0.08)),
            Positioned(right: 60, bottom: -50, child: _circle(110, 0.06)),
            SafeArea(
              top: safeTop,
              bottom: false,
              child: Padding(padding: padding, child: child),
            ),
          ],
        ),
      ),
    );
  }

  Widget _circle(double s, double a) => IgnorePointer(
    child: Container(
      width: s,
      height: s,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: a),
      ),
    ),
  );
}

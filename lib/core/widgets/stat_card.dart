import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'animations/animated_count.dart';
import 'app_card.dart';

/// Dashboard stat tile: icon, animated value, label and optional trend %.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    this.value,
    this.valueText,
    this.icon,
    this.color = AppColors.primary,
    this.trend,
    this.formatter,
    this.onTap,
    this.compact = false,
  }) : assert(value != null || valueText != null, 'Provide value or valueText');

  final String label;

  /// Numeric value (animated count-up).
  final num? value;

  /// Plain text value when not numeric (e.g. "4.8★").
  final String? valueText;
  final IconData? icon;
  final Color color;

  /// Percentage change: 12.5 → "↑ 12.5%", -3 → "↓ 3%".
  final double? trend;
  final String Function(num)? formatter;
  final VoidCallback? onTap;

  /// Centered layout without icon row (as in "12 My Tickets" tiles).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final valueStyle = AppTextStyles.stat.copyWith(color: p.textPrimary);
    final valueWidget = value != null
        ? AnimatedCount(value: value!, style: valueStyle, formatter: formatter)
        : Text(
            valueText!,
            style: valueStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );

    if (compact) {
      return AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.lg,
          horizontal: AppSpacing.sm,
        ),
        child: _FitIfBounded(
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(child: valueWidget),
              AppSpacing.v4,
              Text(
                label,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
    }

    final up = (trend ?? 0) >= 0;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      child: _FitIfBounded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (icon != null)
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                const Spacer(),
                if (trend != null)
                  Flexible(
                    child: Text(
                      '${up ? '↑' : '↓'} ${trend!.abs().toStringAsFixed(trend!.abs() < 10 ? 1 : 0)}%',
                      style: AppTextStyles.label.copyWith(
                        color: up ? AppColors.success : AppColors.error,
                      ),
                      maxLines: 1,
                    ),
                  ),
              ],
            ),
            AppSpacing.v12,
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: valueWidget,
            ),
            AppSpacing.v4,
            Text(
              label,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// Inside fixed-size grid cells, scales content down instead of overflowing
/// (big system font / tiny phones). In unbounded parents it does nothing.
class _FitIfBounded extends StatelessWidget {
  const _FitIfBounded({
    required this.child,
    this.alignment = Alignment.topLeft,
  });
  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (!c.hasBoundedHeight || !c.hasBoundedWidth) return child;
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: SizedBox(width: c.maxWidth, child: child),
        );
      },
    );
  }
}

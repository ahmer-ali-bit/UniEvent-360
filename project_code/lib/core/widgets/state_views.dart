import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'animations/staggered_item.dart';
import 'app_button.dart';
import 'clean_widgets.dart';

/// Friendly empty state: tinted icon circle, title, message, optional
/// action. Full-size states sit inside a soft dashed box.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
    this.color = AppColors.primary,
    this.compact = false,
  });

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color color;

  /// Smaller version for inside cards / sections.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = compact ? 64.0 : 96.0;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: _frame(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: color.withValues(
                      alpha: context.isDark ? 0.18 : 0.10,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: size * 0.45, color: color),
                ),
                AppSpacing.v16,
                Text(
                  title,
                  style: (compact ? AppTextStyles.title : AppTextStyles.h3)
                      .copyWith(color: p.textPrimary),
                  textAlign: TextAlign.center,
                ),
                if (message != null) ...[
                  AppSpacing.v8,
                  Text(
                    message!,
                    style: AppTextStyles.body.copyWith(color: p.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (actionLabel != null && onAction != null) ...[
                  AppSpacing.v20,
                  AppButton(
                    label: actionLabel!,
                    onPressed: onAction,
                    fullWidth: false,
                    size: AppButtonSize.md,
                  ),
                ],
              ],
            ),
          ).fadeInUp(),
        ),
      ),
    );
  }

  /// Full-size states sit in a soft dashed box (clean style).
  Widget _frame(Widget child) => compact
      ? child
      : DashedBox(
          color: color.withValues(alpha: 0.3),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.xxl,
            AppSpacing.xl,
            AppSpacing.xxl,
          ),
          child: child,
        );
}

/// Error state with a Retry button.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    this.title = 'Something went wrong',
    this.message,
    this.onRetry,
    this.compact = false,
  });

  final String title;
  final String? message;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      title: title,
      message:
          message ?? 'Please check your internet connection and try again.',
      icon: Icons.wifi_off_rounded,
      color: AppColors.error,
      actionLabel: onRetry == null ? null : 'Retry',
      onAction: onRetry,
      compact: compact,
    );
  }
}

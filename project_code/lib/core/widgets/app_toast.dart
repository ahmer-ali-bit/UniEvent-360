import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

enum ToastType { success, error, info, warning }

/// Floating SnackBar toast with an icon. Replaces the current toast.
abstract final class AppToast {
  static void success(BuildContext context, String message) =>
      show(context, message, type: ToastType.success);
  static void error(BuildContext context, String message) =>
      show(context, message, type: ToastType.error);
  static void info(BuildContext context, String message) =>
      show(context, message, type: ToastType.info);
  static void warning(BuildContext context, String message) =>
      show(context, message, type: ToastType.warning);

  static void show(
    BuildContext context,
    String message, {
    ToastType type = ToastType.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final (IconData icon, Color color) = switch (type) {
      ToastType.success => (Icons.check_circle_rounded, AppColors.success),
      ToastType.error => (Icons.error_rounded, AppColors.error),
      ToastType.warning => (Icons.warning_amber_rounded, AppColors.warning),
      ToastType.info => (Icons.info_rounded, AppColors.info),
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.brMd),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          content: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              AppSpacing.h12,
              Expanded(
                child: Text(
                  message,
                  style: AppTextStyles.bodyMedium.copyWith(color: Colors.white),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          action: actionLabel == null
              ? null
              : SnackBarAction(
                  label: actionLabel,
                  textColor: const Color(0xFFA5B4FC),
                  onPressed: onAction ?? () {},
                ),
        ),
      );
  }
}

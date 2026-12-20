import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';

enum BannerType { info, warning, error, success }

/// Tinted inline banner (e.g. "Your department will be auto-detected").
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.message,
    this.title,
    this.type = BannerType.info,
    this.icon,
    this.onClose,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? title;
  final BannerType type;
  final IconData? icon;
  final VoidCallback? onClose;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (Color c, Color bg, IconData ic) = switch (type) {
      BannerType.info => (
        AppColors.info,
        p.infoSoft,
        Icons.info_outline_rounded,
      ),
      BannerType.warning => (
        AppColors.warning,
        p.warningSoft,
        Icons.warning_amber_rounded,
      ),
      BannerType.error => (
        AppColors.error,
        p.errorSoft,
        Icons.error_outline_rounded,
      ),
      BannerType.success => (
        AppColors.success,
        p.successSoft,
        Icons.check_circle_outline_rounded,
      ),
    };
    final fg = context.isDark ? Color.lerp(c, Colors.white, 0.35)! : c;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.brLg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: context.isDark
                  ? c.withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.85),
              shape: BoxShape.circle,
            ),
            child: Icon(icon ?? ic, color: fg, size: 18),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title == null)
                  const SizedBox(height: 6)
                else ...[
                  const SizedBox(height: 4),
                  Text(
                    title!,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  message,
                  style: AppTextStyles.caption.copyWith(
                    color: p.textPrimary,
                    fontSize: 12.5,
                  ),
                ),
                if (actionLabel != null && onAction != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: InkWell(
                      onTap: onAction,
                      child: Text(
                        actionLabel!,
                        style: AppTextStyles.label.copyWith(
                          color: fg,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onClose != null)
            InkWell(
              onTap: onClose,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: p.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

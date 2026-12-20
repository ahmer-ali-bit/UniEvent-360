import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';

/// Section title row: optional leading icon/emoji, title, small subtitle, "See all".
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actionLabel = 'See all',
    this.onAction,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.page),
  });

  final String title;

  /// Small grey text after the title, e.g. "(based on interest tags)".
  final String? subtitle;

  /// Icon or emoji widget, e.g. `Text('🔥')` or `Icon(...)`.
  final Widget? leading;
  final String actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, AppSpacing.h8],
          Expanded(
            child: Text.rich(
              TextSpan(
                text: title,
                style: AppTextStyles.title.copyWith(
                  color: p.textPrimary,
                  fontSize: 17,
                  letterSpacing: -0.2,
                ),
                children: [
                  if (subtitle != null)
                    TextSpan(
                      text: '  $subtitle',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(44, 36),
                foregroundColor: context.isDark
                    ? const Color(0xFFA5B4FC)
                    : AppColors.primary,
              ),
              child: Text(
                actionLabel,
                style: AppTextStyles.bodyMedium.copyWith(fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import 'account_web_kit.dart';

/// One row of the profile menu.
class ProfileMenuItem {
  const ProfileMenuItem({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.danger = false,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool danger;
  final bool showChevron;
}

/// Small grey heading + a soft white card holding [items].
/// ✨ Rows slide in one after another ([startIndex] continues the stagger
/// across several sections).
class ProfileMenuSection extends StatelessWidget {
  const ProfileMenuSection({
    super.key,
    required this.items,
    this.title,
    this.startIndex = 0,
  });

  final String? title;
  final List<ProfileMenuItem> items;
  final int startIndex;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xs,
              0,
              AppSpacing.xs,
              AppSpacing.sm,
            ),
            child: Text(
              title!.toUpperCase(),
              style: AppTextStyles.micro.copyWith(
                color: p.textHint,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
          ),
        Container(
          decoration: accountCardDecoration(context),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: 68,
                    color: p.border.withValues(alpha: 0.5),
                  ),
                StaggeredItem(
                  index: startIndex + i,
                  offsetY: 0.25,
                  child: ProfileMenuTile(item: items[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// ✨ Hover tint (web), press squeeze, chevron nudges right on hover.
class ProfileMenuTile extends StatefulWidget {
  const ProfileMenuTile({super.key, required this.item});
  final ProfileMenuItem item;

  @override
  State<ProfileMenuTile> createState() => _ProfileMenuTileState();
}

class _ProfileMenuTileState extends State<ProfileMenuTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final item = widget.item;
    final color = item.danger ? AppColors.error : AppColors.primary;
    final duration = AppMotion.of(context, AppMotion.fast);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AppPressable(
        scale: 0.98,
        semanticLabel: item.title,
        onTap: () {
          HapticFeedback.selectionClick();
          item.onTap();
        },
        child: AnimatedContainer(
          duration: duration,
          color: _hover
              ? color.withValues(alpha: context.isDark ? 0.10 : 0.05)
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: duration,
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _hover
                      ? color
                      : color.withValues(alpha: context.isDark ? 0.18 : 0.08),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(
                  item.icon,
                  size: 20,
                  color: _hover ? Colors.white : color,
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: item.danger ? AppColors.error : p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (item.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (item.showChevron)
                AnimatedSlide(
                  duration: duration,
                  offset: Offset(_hover ? 0.25 : 0, 0),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: _hover ? color : p.textHint,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

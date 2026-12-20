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

/// Grey uppercase title + a soft white card holding [children] with thin
/// dividers between them (Settings screen sections).
/// ✨ Rows slide in one after another, continuing from [startIndex].
class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    required this.title,
    required this.children,
    this.startIndex = 0,
  });

  final String title;
  final List<Widget> children;
  final int startIndex;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            0,
            AppSpacing.xs,
            AppSpacing.sm,
          ),
          child: Text(
            title.toUpperCase(),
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
              for (var i = 0; i < children.length; i++) ...[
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
                  child: children[i],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One on/off row: Indigo icon square, title + subtitle, switch.
///
/// ✨ The icon flips between its ON and OFF version with a little spin and
/// the square fades to grey when switched off. The whole row is tappable.
class SettingsSwitchTile extends StatelessWidget {
  const SettingsSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.offIcon,
    this.subtitle,
  });

  final IconData icon;
  final IconData? offIcon;
  final String title;
  final String? subtitle;
  final bool value;

  /// Null = disabled (e.g. while saving).
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    const color = AppColors.primary;
    final c = value ? color : p.textHint;
    final enabled = onChanged != null;

    return MergeSemantics(
      child: InkWell(
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onChanged!(!value);
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: d,
                curve: AppMotion.enter,
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.withValues(alpha: value ? 0.1 : 0.08),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: AnimatedSwitcher(
                  duration: d,
                  transitionBuilder: (child, a) => RotationTransition(
                    turns: Tween<double>(begin: 0.85, end: 1).animate(a),
                    child: ScaleTransition(scale: a, child: child),
                  ),
                  child: Icon(
                    value ? icon : (offIcon ?? icon),
                    key: ValueKey(value),
                    size: 20,
                    color: c,
                  ),
                ),
              ),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              AppSpacing.h8,
              Switch(
                value: value,
                onChanged: enabled
                    ? (v) {
                        HapticFeedback.selectionClick();
                        onChanged!(v);
                      }
                    : null,
                activeThumbColor: Colors.white,
                activeTrackColor: color,
                thumbIcon: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? Icon(Icons.check_rounded, size: 16, color: color)
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ✨ System / Light / Dark picker with a pill that SLIDES behind the
/// selected option (the icons spin in). Changes the theme instantly.
class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  static const _options = [
    (ThemeMode.system, Icons.brightness_auto_rounded, 'System'),
    (ThemeMode.light, Icons.light_mode_rounded, 'Light'),
    (ThemeMode.dark, Icons.dark_mode_rounded, 'Dark'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    final index = _options.indexWhere((o) => o.$1 == mode);

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Container(
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: p.surfaceVariant,
          borderRadius: BorderRadius.circular(40),
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth / _options.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: d,
                  curve: AppMotion.emphasized,
                  left: w * index,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(40),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (m, icon, label) in _options)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: m == mode,
                          label: '$label theme',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (m == mode) return;
                              HapticFeedback.selectionClick();
                              onChanged(m);
                            },
                            child: _ThemeOption(
                              icon: icon,
                              label: label,
                              selected: m == mode,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.icon,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    final color = selected ? Colors.white : p.textSecondary;
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedRotation(
                duration: d,
                curve: AppMotion.emphasized,
                turns: selected ? 1 : 0,
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 6),
              AnimatedDefaultTextStyle(
                duration: d,
                style: AppTextStyles.label.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
                child: Text(label, maxLines: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'animations/app_pressable.dart';

enum AppButtonVariant { primary, secondary, outline, danger, text }

enum AppButtonSize {
  lg(52, 15, 20),
  md(44, 14, 18),
  sm(36, 13, 16);

  const AppButtonSize(this.height, this.fontSize, this.iconSize);
  final double height;
  final double fontSize;
  final double iconSize;
}

/// The one button of the app. Shows a spinner + blocks taps while [isLoading].
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.lg,
    this.icon,
    this.trailingIcon,
    this.isLoading = false,
    this.fullWidth = true,
    this.color,
  });

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = AppButtonSize.lg,
    this.icon,
    this.trailingIcon,
    this.isLoading = false,
    this.fullWidth = true,
    this.color,
  }) : variant = AppButtonVariant.secondary;

  const AppButton.outline({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = AppButtonSize.lg,
    this.icon,
    this.trailingIcon,
    this.isLoading = false,
    this.fullWidth = true,
    this.color,
  }) : variant = AppButtonVariant.outline;

  const AppButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = AppButtonSize.lg,
    this.icon,
    this.trailingIcon,
    this.isLoading = false,
    this.fullWidth = true,
    this.color,
  }) : variant = AppButtonVariant.danger;

  const AppButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = AppButtonSize.md,
    this.icon,
    this.trailingIcon,
    this.isLoading = false,
    this.fullWidth = false,
    this.color,
  }) : variant = AppButtonVariant.text;

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool isLoading;
  final bool fullWidth;

  /// Overrides the main colour (e.g. orange accent CTA as in the designs).
  final Color? color;

  bool get _enabled => onPressed != null && !isLoading;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isDark = context.isDark;
    final main =
        color ??
        (variant == AppButtonVariant.danger
            ? AppColors.error
            : AppColors.primary);
    final linkColor =
        color ?? (isDark ? const Color(0xFFA5B4FC) : AppColors.primary);

    final (Color bg, Color fg, BorderSide? side) = switch (variant) {
      AppButtonVariant.primary ||
      AppButtonVariant.danger => (main, Colors.white, null),
      AppButtonVariant.secondary => (
        isDark ? main.withValues(alpha: 0.18) : p.primarySoft,
        isDark ? const Color(0xFFC7D2FE) : main,
        null,
      ),
      AppButtonVariant.outline => (
        Colors.transparent,
        linkColor,
        BorderSide(color: linkColor, width: 1.2),
      ),
      AppButtonVariant.text => (Colors.transparent, linkColor, null),
    };

    final textStyle = AppTextStyles.button.copyWith(
      fontSize: size.fontSize,
      color: fg,
    );
    final content = AnimatedSwitcher(
      duration: AppMotion.fast,
      child: isLoading
          ? SizedBox(
              key: const ValueKey('loading'),
              width: size.iconSize,
              height: size.iconSize,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: fg,
                backgroundColor: fg.withValues(alpha: 0.25),
                strokeCap: StrokeCap.round,
              ),
            )
          : Row(
              key: const ValueKey('label'),
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: size.iconSize, color: fg),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: textStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (trailingIcon != null) ...[
                  const SizedBox(width: 8),
                  Icon(trailingIcon, size: size.iconSize, color: fg),
                ],
              ],
            ),
    );

    final hasShadow =
        (variant == AppButtonVariant.primary ||
            variant == AppButtonVariant.danger) &&
        _enabled &&
        !isDark;
    final button = AnimatedOpacity(
      duration: AppMotion.fast,
      opacity: onPressed == null && !isLoading ? 0.5 : 1,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        height: size.height,
        constraints: BoxConstraints(minWidth: size.height),
        padding: EdgeInsets.symmetric(
          horizontal: variant == AppButtonVariant.text ? 8 : 24,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: AppRadius.brPill,
          border: side == null ? null : Border.fromBorderSide(side),
          boxShadow: hasShadow
              ? [
                  BoxShadow(
                    color: main.withValues(alpha: 0.32),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: content,
      ),
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: fullWidth ? double.infinity : null,
        child: AppPressable(
          onTap: _enabled ? onPressed : null,
          borderRadius: AppRadius.brPill,
          child: button,
        ),
      ),
    );
  }
}

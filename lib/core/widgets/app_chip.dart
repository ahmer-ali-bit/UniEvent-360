import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'animations/app_pressable.dart';

/// Small tinted pill (tags like "Workshop", "Free", "Rs. 500").
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.icon,
    this.color,
    this.filled = false,
    this.onTap,
    this.dense = false,
  });

  final String label;
  final IconData? icon;

  /// Tint colour. Default primary.
  final Color? color;

  /// Solid background with white text (e.g. price chips on images).
  final bool filled;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.primary;
    final isDark = context.isDark;
    final bg = filled ? c : c.withValues(alpha: isDark ? 0.18 : 0.10);
    final fg = filled
        ? Colors.white
        : (isDark ? Color.lerp(c, Colors.white, 0.35)! : c);
    final chip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 12,
        vertical: dense ? 3 : 6,
      ),
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.brPill),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12 : 14, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: (dense ? AppTextStyles.micro : AppTextStyles.label)
                  .copyWith(color: fg),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
    return onTap == null ? chip : AppPressable(onTap: onTap, child: chip);
  }
}

/// Selectable pill (filters: "BSIT ✓", "This Week"). Grey when idle,
/// solid primary with a soft glow when selected.
class SelectableChip extends StatelessWidget {
  const SelectableChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.selectedColor = AppColors.primary,
    this.showCheck = false,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;
  final Color selectedColor;

  /// Shows a ✓ after the label when selected (multi-select style).
  final bool showCheck;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = selected ? Colors.white : p.textPrimary;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: AppPressable(
        onTap: onSelected == null ? null : () => onSelected!(!selected),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.enter,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? selectedColor : p.surfaceVariant,
            borderRadius: AppRadius.brPill,
            boxShadow: selected && !context.isDark
                ? [
                    BoxShadow(
                      color: selectedColor.withValues(alpha: 0.28),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: fg,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (showCheck && selected) ...[
                const SizedBox(width: 6),
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Wrap of [SelectableChip]s with single or multi selection.
class ChipGroup<T> extends StatelessWidget {
  const ChipGroup({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.labelOf,
    this.multiSelect = false,
    this.allowEmpty = true,
    this.selectedColor = AppColors.primary,
    this.spacing = 8,
  });

  final List<T> options;
  final Set<T> selected;
  final ValueChanged<Set<T>> onChanged;
  final String Function(T) labelOf;
  final bool multiSelect;

  /// In single-select mode, whether tapping the selected chip clears it.
  final bool allowEmpty;
  final Color selectedColor;
  final double spacing;

  void _toggle(T item) {
    final next = Set<T>.of(selected);
    if (multiSelect) {
      next.contains(item) ? next.remove(item) : next.add(item);
    } else {
      if (next.contains(item)) {
        if (allowEmpty) next.clear();
      } else {
        next
          ..clear()
          ..add(item);
      }
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: [
        for (final o in options)
          SelectableChip(
            label: labelOf(o),
            selected: selected.contains(o),
            onSelected: (_) => _toggle(o),
            selectedColor: selectedColor,
            showCheck: multiSelect,
          ),
      ],
    );
  }
}

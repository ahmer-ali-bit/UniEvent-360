import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_text_styles.dart';

/// One bottom-nav destination.
class AppNavItem {
  const AppNavItem({
    required this.icon,
    required this.label,
    IconData? activeIcon,
    this.badgeCount = 0,
  }) : activeIcon = activeIcon ?? icon;

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badgeCount;
}

/// Floating "pill" bottom navigation (phones, < 600 px).
///
/// - A dark indigo capsule floats above the bottom edge with a soft shadow.
/// - The selected tab is a white pill with icon + label; the others are
///   round icon buttons.
/// - Changing tab animates the widths, so the white pill looks like it
///   *slides and stretches* to the new tab. The icon also does a small pop.
///
/// Widths are calculated from the real available width (LayoutBuilder), so
/// it never overflows — even 5 tabs on a 320 px phone with big text.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<AppNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  static const double barHeight = 64;
  static const Color barColor = Color(0xFF1E1B4B); // indigo-950

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, math.max(bottomInset, 12)),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Container(
            height: barHeight,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(barHeight / 2),
              border: dark
                  ? Border.all(color: Colors.white.withValues(alpha: 0.08))
                  : null,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: dark ? 0.0 : 0.28),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: LayoutBuilder(builder: (context, c) => _row(context, c)),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, BoxConstraints c) {
    final n = items.length;
    final itemH = c.maxHeight;
    // Round buttons are as tall as the bar, but shrink on tiny screens.
    final inactiveW = math.min(itemH, c.maxWidth / (n + 1.4));
    // The selected pill takes the leftover space (max 150 px).
    final activeW = math.min(150.0, c.maxWidth - inactiveW * (n - 1));
    final duration = AppMotion.of(context, const Duration(milliseconds: 380));

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < n; i++)
          _NavPill(
            item: items[i],
            selected: i == currentIndex,
            activeWidth: activeW,
            inactiveWidth: inactiveW,
            height: itemH,
            duration: duration,
            onTap: () {
              if (i != currentIndex) HapticFeedback.selectionClick();
              onTap(i);
            },
          ),
      ],
    );
  }
}

class _NavPill extends StatelessWidget {
  const _NavPill({
    required this.item,
    required this.selected,
    required this.activeWidth,
    required this.inactiveWidth,
    required this.height,
    required this.duration,
    required this.onTap,
  });

  final AppNavItem item;
  final bool selected;
  final double activeWidth;
  final double inactiveWidth;
  final double height;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.primary : Colors.white;
    Widget icon = Icon(
      selected ? item.activeIcon : item.icon,
      size: 21,
      color: selected ? fg : fg.withValues(alpha: 0.72),
    );
    if (item.badgeCount > 0) {
      icon = Badge(
        backgroundColor: AppColors.error,
        label: Text(item.badgeCount > 9 ? '9+' : '${item.badgeCount}'),
        child: icon,
      );
    }
    // Small "pop" every time this tab becomes selected.
    icon = TweenAnimationBuilder<double>(
      key: ValueKey(selected),
      tween: Tween(begin: selected ? 0.7 : 1.0, end: 1.0),
      duration: duration,
      curve: Curves.easeOutBack,
      builder: (_, s, child) => Transform.scale(scale: s, child: child),
      child: icon,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // `v` goes 0 → 1 when this tab becomes selected (1 → 0 for the old
          // one). Widths are built from the *current* sizes every frame, and
          // the old + new tab always add up to the same total → no overflow,
          // even while the window is being resized.
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: selected ? 1.0 : 0.0),
            duration: duration,
            curve: AppMotion.emphasized,
            builder: (context, v, child) => Container(
              width: inactiveWidth + (activeWidth - inactiveWidth) * v,
              height: height,
              decoration: BoxDecoration(
                color: Color.lerp(
                  Colors.white.withValues(alpha: 0.07),
                  Colors.white,
                  v,
                ),
                borderRadius: BorderRadius.circular(height / 2),
              ),
              child: child,
            ),
            // LayoutBuilder sees the *animated* width, so the label only
            // appears once the pill is wide enough (no overflow mid-way).
            child: LayoutBuilder(
              builder: (context, c) {
                final showLabel = selected && c.maxWidth >= 84;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(height / 2),
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: showLabel ? 12 : 0,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          icon,
                          if (showLabel) ...[
                            const SizedBox(width: 6),
                            Flexible(child: _label(fg)),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(Color fg) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: AppMotion.enter,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(8 * (1 - v), 0),
          child: child,
        ),
      ),
      // Big system text: shrink the label a little instead of cutting it.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          item.label,
          maxLines: 1,
          style: AppTextStyles.label.copyWith(
            color: fg,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

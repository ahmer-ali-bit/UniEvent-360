import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';

/// Pill-style segmented control with a sliding indicator
/// (e.g. Upcoming / Past / Cancelled). Optional counts show as "Upcoming (3)".
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    this.counts,
  });

  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final List<int?>? counts;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, c) {
        // Inner width = total − horizontal padding (4 + 4).
        final segW = (c.maxWidth - 8) / tabs.length;
        return Container(
          height: 46,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: p.surfaceVariant,
            borderRadius: AppRadius.brPill,
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: AppMotion.of(context, AppMotion.normal),
                curve: AppMotion.emphasized,
                left: segW * selectedIndex,
                top: 0,
                bottom: 0,
                width: segW,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: AppRadius.brPill,
                    boxShadow: context.isDark
                        ? null
                        : [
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
                  for (var i = 0; i < tabs.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: i == selectedIndex,
                        button: true,
                        child: InkWell(
                          borderRadius: AppRadius.brPill,
                          onTap: () {
                            if (i == selectedIndex) return;
                            HapticFeedback.selectionClick();
                            onChanged(i);
                          },
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: AnimatedDefaultTextStyle(
                                duration: AppMotion.fast,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  fontSize: 13,
                                  fontWeight: i == selectedIndex
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: i == selectedIndex
                                      ? Colors.white
                                      : p.textSecondary,
                                ),
                                child: Text(
                                  counts != null &&
                                          i < counts!.length &&
                                          counts![i] != null
                                      ? '${tabs[i]} (${counts![i]})'
                                      : tabs[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

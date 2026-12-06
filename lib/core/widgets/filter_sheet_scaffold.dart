import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'app_button.dart';

/// Layout for filter bottom sheets: "Filters" + Reset, sections, sticky Apply button.
/// Use inside `AppBottomSheet.show(child: FilterSheetScaffold(...))`.
class FilterSheetScaffold extends StatelessWidget {
  const FilterSheetScaffold({
    super.key,
    required this.sections,
    required this.onApply,
    this.onReset,
    this.title = 'Filters',
    this.applyLabel = 'Apply Filters',
    this.applyColor = AppColors.accent,
  });

  final List<FilterSection> sections;
  final VoidCallback onApply;
  final VoidCallback? onReset;
  final String title;
  final String applyLabel;
  final Color applyColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: AppTextStyles.h2.copyWith(color: p.textPrimary),
              ),
            ),
            if (onReset != null)
              TextButton(
                onPressed: onReset,
                style: TextButton.styleFrom(foregroundColor: AppColors.accent),
                child: const Text('Reset'),
              ),
          ],
        ),
        for (final s in sections) ...[
          Divider(color: p.border, height: AppSpacing.xxl),
          Text(
            s.title.toUpperCase(),
            style: AppTextStyles.label.copyWith(
              color: p.textPrimary,
              letterSpacing: 0.6,
            ),
          ),
          AppSpacing.v12,
          s.child,
        ],
        AppSpacing.v24,
        AppButton(label: applyLabel, onPressed: onApply, color: applyColor),
      ],
    );
  }
}

class FilterSection {
  const FilterSection({required this.title, required this.child});
  final String title;
  final Widget child;
}

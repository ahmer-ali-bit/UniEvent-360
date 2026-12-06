import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';

/// − [ 2 ] + stepper for ticket quantity.
class QuantitySelector extends StatelessWidget {
  const QuantitySelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 10,
  });

  final int value;
  final ValueChanged<int>? onChanged;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget btn(IconData icon, bool enabled, int next, String label) =>
        IconButton(
          tooltip: label,
          visualDensity: VisualDensity.compact,
          onPressed: enabled && onChanged != null
              ? () {
                  HapticFeedback.selectionClick();
                  onChanged!(next);
                }
              : null,
          icon: Icon(icon, size: 18),
          color: AppColors.primary,
          disabledColor: p.textHint,
        );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: p.border),
        borderRadius: AppRadius.brMd,
        color: p.surface,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.remove_rounded, value > min, value - 1, 'Decrease'),
          SizedBox(
            width: 32,
            child: AnimatedSwitcher(
              duration: AppMotion.fast,
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Text(
                '$value',
                key: ValueKey(value),
                textAlign: TextAlign.center,
                style: AppTextStyles.title.copyWith(color: p.textPrimary),
              ),
            ),
          ),
          btn(Icons.add_rounded, value < max, value + 1, 'Increase'),
        ],
      ),
    );
  }
}

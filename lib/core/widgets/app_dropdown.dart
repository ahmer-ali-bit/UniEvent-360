import 'package:material_ui/material_ui.dart';

import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';

/// Themed dropdown with the label above (e.g. Department, Venue, Category).
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
    this.value,
    this.label,
    this.hint = 'Select',
    this.prefixIcon,
    this.validator,
    this.enabled = true,
  });

  final List<T> items;
  final String Function(T item) itemLabel;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final String? label;
  final String hint;
  final IconData? prefixIcon;
  final String? Function(T?)? validator;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
        ],
        DropdownButtonFormField<T>(
          // Key forces a rebuild when the parent changes [value] (controlled field).
          key: ValueKey<T?>(value),
          initialValue: items.contains(value) ? value : null,
          isExpanded: true,
          validator: validator,
          onChanged: enabled ? onChanged : null,
          borderRadius: AppRadius.brMd,
          dropdownColor: p.surface,
          icon: Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
          style: AppTextStyles.body.copyWith(color: p.textPrimary),
          hint: Text(
            hint,
            style: AppTextStyles.body.copyWith(color: p.textHint),
            overflow: TextOverflow.ellipsis,
          ),
          decoration: InputDecoration(
            prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 20),
            fillColor: enabled ? p.surfaceVariant : p.fieldLocked,
          ),
          items: [
            for (final item in items)
              DropdownMenuItem<T>(
                value: item,
                child: Text(
                  itemLabel(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

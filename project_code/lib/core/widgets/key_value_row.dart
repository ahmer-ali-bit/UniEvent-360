import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'app_toast.dart';

/// "Booking ID ........ BK-123" row. Long values wrap; optional copy button.
class KeyValueRow extends StatelessWidget {
  const KeyValueRow({
    super.key,
    required this.label,
    required this.value,
    this.valueStyle,
    this.copyable = false,
    this.icon,
    this.padding = const EdgeInsets.symmetric(vertical: 6),
  });

  final String label;
  final String value;
  final TextStyle? valueStyle;
  final bool copyable;
  final IconData? icon;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: p.textSecondary),
            AppSpacing.h8,
          ],
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: AppTextStyles.body.copyWith(color: p.textSecondary),
            ),
          ),
          AppSpacing.h12,
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style:
                  valueStyle ??
                  AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
            ),
          ),
          if (copyable)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                AppToast.success(context, '$label copied');
              },
              child: Padding(
                padding: const EdgeInsets.only(left: 6, top: 2),
                child: Icon(
                  Icons.copy_rounded,
                  size: 16,
                  color: p.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

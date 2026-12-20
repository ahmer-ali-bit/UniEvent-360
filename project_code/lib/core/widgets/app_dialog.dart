import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'app_button.dart';
import 'app_text_field.dart';

/// Themed dialogs. All return `true` when confirmed.
abstract final class AppDialog {
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    String? message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    IconData icon = Icons.help_outline_rounded,
    Color color = AppColors.primary,
  }) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (_) => _AppDialogView(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        icon: icon,
        color: color,
      ),
    );
    return r ?? false;
  }

  /// Red dialog for dangerous actions. If [confirmText] is set (e.g. `DELETE`),
  /// the user must type it exactly before the button enables.
  static Future<bool> destructive(
    BuildContext context, {
    required String title,
    String? message,
    String confirmLabel = 'Delete',
    String cancelLabel = 'Cancel',
    String? confirmText,
    IconData icon = Icons.warning_amber_rounded,
  }) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (_) => _AppDialogView(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        icon: icon,
        color: AppColors.error,
        danger: true,
        confirmText: confirmText,
      ),
    );
    return r ?? false;
  }

  /// Simple info dialog with one OK button.
  static Future<void> info(
    BuildContext context, {
    required String title,
    String? message,
    String okLabel = 'OK',
    IconData icon = Icons.info_outline_rounded,
    Color color = AppColors.info,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => _AppDialogView(
        title: title,
        message: message,
        confirmLabel: okLabel,
        icon: icon,
        color: color,
      ),
    );
  }
}

class _AppDialogView extends StatefulWidget {
  const _AppDialogView({
    required this.title,
    required this.confirmLabel,
    required this.icon,
    required this.color,
    this.message,
    this.cancelLabel,
    this.danger = false,
    this.confirmText,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final String? cancelLabel;
  final IconData icon;
  final Color color;
  final bool danger;
  final String? confirmText;

  @override
  State<_AppDialogView> createState() => _AppDialogViewState();
}

class _AppDialogViewState extends State<_AppDialogView> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _canConfirm =>
      widget.confirmText == null || _ctrl.text.trim() == widget.confirmText;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxl,
        vertical: AppSpacing.xxl,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.brXl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: widget.color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(widget.icon, color: widget.color, size: 30),
              ),
              AppSpacing.v16,
              Text(
                widget.title,
                style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                textAlign: TextAlign.center,
              ),
              if (widget.message != null) ...[
                AppSpacing.v8,
                Text(
                  widget.message!,
                  style: AppTextStyles.body.copyWith(color: p.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
              if (widget.confirmText != null) ...[
                AppSpacing.v16,
                AppTextField(
                  controller: _ctrl,
                  label: 'Type ${widget.confirmText} to confirm',
                  hint: widget.confirmText,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.done,
                ),
              ],
              AppSpacing.v24,
              Row(
                children: [
                  if (widget.cancelLabel != null) ...[
                    Expanded(
                      child: AppButton.outline(
                        label: widget.cancelLabel!,
                        size: AppButtonSize.md,
                        color: widget.danger ? p.textSecondary : null,
                        onPressed: () => Navigator.of(context).pop(false),
                      ),
                    ),
                    AppSpacing.h12,
                  ],
                  Expanded(
                    child: AppButton(
                      label: widget.confirmLabel,
                      size: AppButtonSize.md,
                      variant: widget.danger
                          ? AppButtonVariant.danger
                          : AppButtonVariant.primary,
                      onPressed: _canConfirm
                          ? () => Navigator.of(context).pop(true)
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

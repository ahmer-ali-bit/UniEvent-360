import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';

/// Text input with the label ABOVE the field (as in the designs).
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    this.label,
    this.hint,
    this.controller,
    this.initialValue,
    this.prefixIcon,
    this.suffix,
    this.obscure = false,
    this.validator,
    this.readOnly = false,
    this.locked = false,
    this.enabled = true,
    this.maxLength,
    this.showCounter = true,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.focusNode,
    this.autofillHints,
    this.inputFormatters,
    this.helperText,
    this.autofocus = false,
    this.isRequired = false,
  });

  final String? label;
  final String? hint;
  final TextEditingController? controller;
  final String? initialValue;
  final IconData? prefixIcon;
  final Widget? suffix;

  /// Obscured text with an eye toggle.
  final bool obscure;
  final String? Function(String?)? validator;
  final bool readOnly;

  /// Grey fill + lock icon + read-only (e.g. email, roll number).
  final bool locked;
  final bool enabled;
  final int? maxLength;
  final bool showCounter;
  final int maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final FocusNode? focusNode;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final String? helperText;
  final bool autofocus;

  /// Adds a red `*` after the label.
  final bool isRequired;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _hidden = widget.obscure;
  TextEditingController? _own;
  TextEditingController get _controller =>
      widget.controller ??
      (_own ??= TextEditingController(text: widget.initialValue));

  @override
  void initState() {
    super.initState();
    if (widget.maxLength != null) _controller.addListener(_onText);
  }

  void _onText() => setState(() {});

  @override
  void dispose() {
    _controller.removeListener(_onText);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locked = widget.locked;
    final count = _controller.text.characters.length;

    Widget? suffix = widget.suffix;
    if (widget.obscure) {
      suffix = IconButton(
        tooltip: _hidden ? 'Show password' : 'Hide password',
        onPressed: () => setState(() => _hidden = !_hidden),
        icon: Icon(
          _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          size: 20,
        ),
      );
    } else if (locked) {
      suffix = Icon(Icons.lock_outline_rounded, size: 18, color: p.textHint);
    }

    final field = TextFormField(
      controller: _controller,
      focusNode: widget.focusNode,
      obscureText: _hidden,
      enableSuggestions: !widget.obscure,
      autocorrect: !widget.obscure,
      validator: widget.validator,
      readOnly: widget.readOnly || locked,
      enabled: widget.enabled,
      maxLength: widget.maxLength,
      maxLines: widget.obscure ? 1 : widget.maxLines,
      minLines: widget.minLines,
      keyboardType:
          widget.keyboardType ??
          (widget.maxLines > 1 ? TextInputType.multiline : null),
      textInputAction:
          widget.textInputAction ??
          (widget.maxLines > 1
              ? TextInputAction.newline
              : TextInputAction.next),
      textCapitalization: widget.textCapitalization,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onSubmitted,
      onTap: widget.onTap,
      autofillHints: widget.autofillHints,
      inputFormatters: widget.inputFormatters,
      autofocus: widget.autofocus,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      scrollPadding: const EdgeInsets.only(bottom: 120),
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      style: AppTextStyles.body.copyWith(
        color: locked ? p.textSecondary : p.textPrimary,
      ),
      decoration: InputDecoration(
        hintText: widget.hint,
        helperText: widget.helperText,
        helperMaxLines: 2,
        counterText: '',
        filled: true,
        fillColor: locked || !widget.enabled ? p.fieldLocked : p.surfaceVariant,
        prefixIcon: widget.prefixIcon == null
            ? null
            : Icon(widget.prefixIcon, size: 20),
        suffixIcon: suffix,
        alignLabelWithHint: true,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          Text.rich(
            TextSpan(
              text: widget.label,
              children: [
                if (widget.isRequired)
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(color: AppColors.error),
                  ),
              ],
            ),
            style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          AppSpacing.v8,
        ],
        field,
        if (widget.maxLength != null && widget.showCounter)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '$count/${widget.maxLength}',
                style: AppTextStyles.caption.copyWith(
                  color: count >= widget.maxLength!
                      ? AppColors.error
                      : p.textHint,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

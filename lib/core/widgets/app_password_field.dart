import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import '../utils/validators.dart';
import 'app_text_field.dart';

/// Password input (eye toggle + lock prefix) with an optional live strength meter.
class AppPasswordField extends StatefulWidget {
  const AppPasswordField({
    super.key,
    required this.controller,
    this.label = 'Password',
    this.hint = 'Enter password',
    this.validator,
    this.showStrength = false,
    this.showChecklist = false,
    this.textInputAction,
    this.onSubmitted,
    this.focusNode,
    this.autofillHints = const [AutofillHints.password],
  });

  final TextEditingController controller;
  final String? label;
  final String hint;
  final String? Function(String?)? validator;
  final bool showStrength;
  final bool showChecklist;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final Iterable<String>? autofillHints;

  @override
  State<AppPasswordField> createState() => _AppPasswordFieldState();
}

class _AppPasswordFieldState extends State<AppPasswordField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          controller: widget.controller,
          label: widget.label,
          hint: widget.hint,
          prefixIcon: Icons.lock_outline_rounded,
          obscure: true,
          validator: widget.validator,
          textInputAction: widget.textInputAction,
          onSubmitted: widget.onSubmitted,
          focusNode: widget.focusNode,
          autofillHints: widget.autofillHints,
        ),
        if (widget.showStrength) ...[
          AppSpacing.v8,
          PasswordStrengthMeter(password: text),
        ],
        if (widget.showChecklist) ...[
          AppSpacing.v12,
          PasswordRulesChecklist(password: text),
        ],
      ],
    );
  }
}

/// 4-segment meter: Weak / Fair / Good / Strong.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.password});
  final String password;

  static Color colorOf(PasswordStrength s) => switch (s) {
    PasswordStrength.empty => Colors.transparent,
    PasswordStrength.weak => AppColors.error,
    PasswordStrength.fair => AppColors.warning,
    PasswordStrength.good => AppColors.info,
    PasswordStrength.strong => AppColors.success,
  };

  @override
  Widget build(BuildContext context) {
    final s = PasswordStrength.of(password);
    final color = colorOf(s);
    final p = context.palette;
    return Semantics(
      label: 'Password strength ${s.label}',
      child: Row(
        children: [
          for (var i = 0; i < 4; i++) ...[
            Expanded(
              child: AnimatedContainer(
                duration: AppMotion.normal,
                curve: AppMotion.enter,
                height: 4,
                decoration: BoxDecoration(
                  color: i < s.segments ? color : p.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            if (i < 3) AppSpacing.h8,
          ],
          AppSpacing.h12,
          SizedBox(
            width: 48,
            child: AnimatedSwitcher(
              duration: AppMotion.fast,
              child: Text(
                s.label,
                key: ValueKey(s),
                textAlign: TextAlign.right,
                style: AppTextStyles.label.copyWith(color: color),
                maxLines: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Live checklist of password rules with animated green ticks.
class PasswordRulesChecklist extends StatelessWidget {
  const PasswordRulesChecklist({
    super.key,
    required this.password,
    this.title = 'Password must contain:',
  });
  final String password;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null) ...[
          Text(
            title!,
            style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
        ],
        for (final rule in PasswordRule.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: AppMotion.fast,
                  transitionBuilder: (c, a) =>
                      ScaleTransition(scale: a, child: c),
                  child: rule.check(password)
                      ? const Icon(
                          Icons.check_circle_rounded,
                          key: ValueKey(true),
                          color: AppColors.success,
                          size: 18,
                        )
                      : Icon(
                          Icons.radio_button_unchecked_rounded,
                          key: const ValueKey(false),
                          color: p.textHint,
                          size: 18,
                        ),
                ),
                AppSpacing.h8,
                Expanded(
                  child: Text(
                    rule.label,
                    style: AppTextStyles.caption.copyWith(
                      color: rule.check(password)
                          ? p.textPrimary
                          : p.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

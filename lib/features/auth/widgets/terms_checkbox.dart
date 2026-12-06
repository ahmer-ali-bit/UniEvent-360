import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/widgets.dart';

/// "☐ I agree to Terms & Privacy Policy". Tapping the link opens the terms
/// in a bottom sheet (phone) or a dialog (tablet / web). Shakes red when
/// [showError] is set (user pressed Create without ticking it).
class TermsCheckbox extends StatefulWidget {
  const TermsCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.showError = false,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool showError;

  @override
  State<TermsCheckbox> createState() => _TermsCheckboxState();
}

class _TermsCheckboxState extends State<TermsCheckbox> {
  late final TapGestureRecognizer _tap = TapGestureRecognizer()
    ..onTap = () => showTerms(context);

  @override
  void dispose() {
    _tap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final errorColor = widget.showError && !widget.value;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 32,
          height: 32,
          child: Checkbox.adaptive(
            value: widget.value,
            onChanged: (v) => widget.onChanged(v ?? false),
            side: BorderSide(
              color: errorColor ? AppColors.error : p.textHint,
              width: 1.5,
            ),
          ),
        ),
        AppSpacing.h8,
        Expanded(
          child: GestureDetector(
            onTap: () => widget.onChanged(!widget.value),
            child: Text.rich(
              TextSpan(
                text: 'I agree to ',
                style: AppTextStyles.caption.copyWith(
                  color: errorColor ? AppColors.error : p.textSecondary,
                ),
                children: [
                  TextSpan(
                    text: 'Terms & Privacy Policy',
                    recognizer: _tap,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    if (AppMotion.reduced(context)) return row;
    // Shakes left-right once when the error turns on.
    return row
        .animate(target: errorColor ? 1 : 0)
        .shakeX(hz: 5, amount: 6, duration: 450.ms);
  }
}

/// Opens the terms text (sheet on phones, dialog on wide screens).
Future<void> showTerms(BuildContext context) {
  const body = _TermsBody();
  if (context.screenWidth >= 600) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Terms & Privacy Policy'),
        content: const SizedBox(
          width: 520,
          child: SingleChildScrollView(child: body),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }
  return AppBottomSheet.show<void>(
    context,
    title: 'Terms & Privacy Policy',
    child: const SingleChildScrollView(child: body),
  );
}

class _TermsBody extends StatelessWidget {
  const _TermsBody();

  static const _items = [
    (
      'Your account',
      'Use your real name and your own IUB roll number. One roll number can only be used by one account.',
    ),
    (
      'Tickets',
      'Every ticket has an encrypted QR code that works once. Sharing or copying tickets is not allowed.',
    ),
    (
      'Payments',
      'Payments follow the event organizer\'s refund policy. Test (sandbox) payments are never charged.',
    ),
    (
      'Your data',
      'We store your name, email, phone, roll number and bookings only to run campus events. We never sell your data.',
    ),
    (
      'Conduct',
      'Abusive questions, fake reviews or misuse can lead to your account being deactivated by an admin.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < _items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.lg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: p.primarySoft,
                  child: Text(
                    '${i + 1}',
                    style: AppTextStyles.micro.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                AppSpacing.h12,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _items[i].$1,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                      AppSpacing.v4,
                      Text(
                        _items[i].$2,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ).animate().fadeIn(delay: (i * 60).ms, duration: AppMotion.normal),
          ),
        Text(
          'Questions? Contact ${AppConfig.supportEmail}',
          style: AppTextStyles.caption.copyWith(color: p.textHint),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../logic/auth_validators.dart';

/// Pakistani mobile input: fixed "🇵🇰 +92" prefix + 10 digits (3XXXXXXXXX).
/// The flag is painted in code so it looks the same on every platform
/// (emoji flags don't render on Windows browsers).
class PkPhoneField extends StatelessWidget {
  const PkPhoneField({
    super.key,
    required this.controller,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    this.focusNode,
  });

  final TextEditingController controller;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: p.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PakistanFlag(width: 24),
              AppSpacing.h8,
              Text(
                '+92',
                style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
              ),
            ],
          ),
        ),
        AppSpacing.h8,
        Expanded(
          child: AppTextField(
            controller: controller,
            focusNode: focusNode,
            hint: '3XX XXXXXXX',
            keyboardType: TextInputType.phone,
            textInputAction: textInputAction,
            onSubmitted: onSubmitted,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(11),
            ],
            validator: AuthValidators.mobile,
            // Green tick pops in (elastic) as soon as the number is valid.
            suffix: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, v, _) =>
                  _ValidTick(visible: AuthValidators.mobile(v.text) == null),
            ),
          ),
        ),
      ],
    );
  }
}

/// Small green check that pops in with an elastic bounce.
class _ValidTick extends StatelessWidget {
  const _ValidTick({required this.visible});
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: visible ? 1 : 0,
      duration: AppMotion.of(context, AppMotion.slow),
      curve: visible ? Curves.elasticOut : Curves.easeIn,
      child: const Icon(
        Icons.check_circle_rounded,
        color: AppColors.success,
        size: 20,
      ),
    );
  }
}

/// Tiny Pakistan flag (white band + green field + crescent & star).
class PakistanFlag extends StatelessWidget {
  const PakistanFlag({super.key, this.width = 24});
  final double width;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: CustomPaint(
        size: Size(width, width * 2 / 3),
        painter: _FlagPainter(),
      ),
    );
  }
}

class _FlagPainter extends CustomPainter {
  static const _green = Color(0xFF01411C);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);
    canvas.drawRect(
      Rect.fromLTWH(w * 0.25, 0, w * 0.75, h),
      Paint()..color = _green,
    );
    final c = Offset(w * 0.62, h * 0.5);
    final white = Paint()..color = Colors.white;
    canvas.drawCircle(c, h * 0.3, white);
    canvas.drawCircle(
      c.translate(h * 0.09, -h * 0.07),
      h * 0.25,
      Paint()..color = _green,
    );
    canvas.drawCircle(c.translate(h * 0.2, -h * 0.12), h * 0.07, white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

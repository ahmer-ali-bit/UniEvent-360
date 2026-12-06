import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';

/// Two-tone auth title: dark [main] + soft grey [soft] ("Welcome back.").
class AuthTitle extends StatelessWidget {
  const AuthTitle({
    super.key,
    required this.main,
    required this.soft,
    this.center = false,
    this.size,
  });

  final String main;
  final String soft;
  final bool center;

  /// Font size (default: display, 28).
  final double? size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTextStyles.display.copyWith(
      fontSize: size,
      height: 1.15,
      letterSpacing: -0.6,
    );
    return Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$main ',
              style: style.copyWith(color: p.textPrimary),
            ),
            TextSpan(
              text: soft,
              style: style.copyWith(color: p.textHint),
            ),
          ],
        ),
        textAlign: center ? TextAlign.center : TextAlign.start,
      ),
    );
  }
}

/// Two-tone title + grey subtitle at the top of an auth form.
/// ✨ Fades + rises in.
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.title,
    required this.soft,
    this.subtitle,
    this.center = false,
  });

  final String title;
  final String soft;
  final String? subtitle;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final column = Column(
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        AuthTitle(main: title, soft: soft, center: center),
        if (subtitle != null) ...[
          AppSpacing.v8,
          Text(
            subtitle!,
            textAlign: center ? TextAlign.center : TextAlign.start,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
        ],
      ],
    );
    if (AppMotion.reduced(context)) return column;
    return column
        .animate()
        .fadeIn(duration: AppMotion.slow)
        .slideY(begin: 0.15, end: 0, curve: AppMotion.enter);
  }
}

/// "Don't have an account? **Register**" style footer link.
class AuthFooterLink extends StatelessWidget {
  const AuthFooterLink({
    super.key,
    required this.text,
    required this.action,
    required this.onTap,
  });

  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(text, style: AppTextStyles.body.copyWith(color: p.textSecondary)),
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            minimumSize: const Size(48, 40),
          ),
          child: Text(
            action,
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

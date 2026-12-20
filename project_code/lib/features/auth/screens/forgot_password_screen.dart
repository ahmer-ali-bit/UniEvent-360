import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/auth_provider.dart';
import '../logic/auth_error_text.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_layout.dart';
import '../widgets/morph_submit_button.dart';

/// "Reset Password" — sends Firebase's free password-reset email.
/// The email typed on Login is carried over (`?email=`).
///
/// ✨ Motion: the lock icon spins in, a wrong email shakes the field, and
/// the button morphs loader → ✓ before moving to "Check your inbox".
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});
  final String? initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  SubmitState _submit = SubmitState.idle;
  int _shake = 0;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_submit != SubmitState.idle) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      HapticFeedback.mediumImpact();
      setState(() => _shake++);
      return;
    }
    context.unfocus();
    setState(() => _submit = SubmitState.loading);
    final email = _email.text.trim().toLowerCase();
    try {
      await context.read<AuthProvider>().sendPasswordReset(email);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _submit = SubmitState.success);
      // Let the ✓ draw, then move on.
      await Future<void>.delayed(
        AppMotion.of(context, const Duration(milliseconds: 700)),
      );
      if (!mounted) return;
      context.pushReplacement(
        Uri(
          path: RouteNames.resetLinkSent,
          queryParameters: {'email': email},
        ).toString(),
      );
    } catch (e, st) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _submit = SubmitState.idle);
      context.showToast(authErrorText(e, st), type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget lockIcon = Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: p.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: const Icon(
        Icons.lock_reset_rounded,
        size: 36,
        color: AppColors.primary,
      ),
    );
    if (!AppMotion.reduced(context)) {
      lockIcon = lockIcon
          .animate()
          .scale(
            begin: const Offset(0.5, 0.5),
            curve: Curves.easeOutBack,
            duration: 600.ms,
          )
          .rotate(begin: -0.35, curve: Curves.easeOutBack, duration: 700.ms);
    }
    return AuthLayout(
      showBack: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: lockIcon),
            const SizedBox(height: AppSpacing.xl),
            const AuthHeader(
              title: 'Reset',
              soft: 'password.',
              subtitle:
                  "Enter your email and we'll send you a link to set "
                  'a new password.',
              center: true,
            ),
            const SizedBox(height: AppSpacing.xxl),
            ShakeOnTrigger(
              trigger: _shake,
              child: StaggeredItem(
                index: 0,
                child: AppTextField(
                  controller: _email,
                  hint: 'Email',
                  prefixIcon: Icons.mail_outline_rounded,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.send,
                  autofillHints: const [AutofillHints.email],
                  validator: Validators.email,
                  onSubmitted: (_) => _send(),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            StaggeredItem(
              index: 1,
              child: MorphSubmitButton(
                label: 'Send Reset Link',
                icon: Icons.send_rounded,
                state: _submit,
                onPressed: _send,
              ),
            ),
            AppSpacing.v16,
            Center(
              child: TextButton(
                onPressed: () => context.canPop()
                    ? context.pop()
                    : context.go(RouteNames.login),
                child: Text(
                  'Back to Login',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/auth_provider.dart';
import '../logic/auth_error_text.dart';
import '../logic/email_action_link.dart';
import '../widgets/auth_illustrations.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_layout.dart';
import '../widgets/email_link_sheet.dart';
import '../widgets/resend_row.dart';

/// "Check your inbox" after requesting a reset link.
/// The new password is set on our secure web page, or right here with the
/// pasted link; this screen shows the tips for a strong password.
///
/// ✨ Motion: envelope → ✓, and each rule's tick pops in one by one.
class ResetLinkSentScreen extends StatelessWidget {
  const ResetLinkSentScreen({super.key, required this.email});
  final String email;

  static const _rules = [
    'At least 8 characters',
    'At least 1 uppercase letter',
    'At least 1 number',
    'At least 1 special character (e.g. @ # !)',
  ];

  Future<void> _pasteLink(BuildContext context) async {
    final done = await EmailLinkSheet.show(
      context,
      EmailActionMode.resetPassword,
    );
    if (done != true || !context.mounted) return;
    context.showToast(
      'Password changed! Log in with your new password.',
      type: ToastType.success,
    );
    context.go(RouteNames.login);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AuthLayout(
      showBack: true,
      onBack: () => context.go(RouteNames.login),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: MailIllustration(size: 150, success: true)),
          AppSpacing.v16,
          const AuthTitle(
            main: 'Check your',
            soft: 'inbox.',
            center: true,
          ).animate().fadeIn(delay: 150.ms).slideY(begin: 0.2),
          AppSpacing.v8,
          Text.rich(
            TextSpan(
              text: 'If an account exists for ',
              children: [
                TextSpan(
                  text: email.isEmpty ? 'your email' : email,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const TextSpan(
                  text: ", we've sent a link to create a new password.",
                ),
              ],
            ),
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xl),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: p.surfaceVariant,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: p.border.withValues(alpha: 0.6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your new password must contain:',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
                AppSpacing.v12,
                for (var i = 0; i < _rules.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: StaggeredItem(
                      index: i,
                      child: Row(
                        children: [
                          const Icon(
                                Icons.check_circle_rounded,
                                size: 18,
                                color: AppColors.success,
                              )
                              .animate(delay: (400 + i * 140).ms)
                              .scale(
                                begin: Offset.zero,
                                end: const Offset(1, 1),
                                curve: Curves.easeOutBack,
                                duration: 450.ms,
                              ),
                          AppSpacing.h8,
                          Expanded(
                            child: Text(
                              _rules[i],
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            label: 'Back to Login',
            icon: Icons.login_rounded,
            onPressed: () => context.go(RouteNames.login),
          ),
          AppSpacing.v12,
          ResendRow(
            onResend: () async {
              try {
                await context.read<AuthProvider>().sendPasswordReset(email);
                if (context.mounted) {
                  context.showToast(
                    'Reset link sent again',
                    type: ToastType.success,
                  );
                }
                return true;
              } catch (e, st) {
                if (context.mounted) {
                  context.showToast(
                    authErrorText(e, st),
                    type: ToastType.error,
                  );
                }
                return false;
              }
            },
          ),
          Center(
            child: TextButton.icon(
              onPressed: () => _pasteLink(context),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Link not working? Paste it here'),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () => context.go(
                Uri(
                  path: RouteNames.forgotPassword,
                  queryParameters: email.isEmpty ? null : {'email': email},
                ).toString(),
              ),
              child: Text(
                'Wrong email? Try again',
                style: TextStyle(color: p.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

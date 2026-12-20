import 'dart:async';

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
import '../../../core/widgets/widgets.dart';
import '../../../providers/auth_provider.dart';
import '../logic/auth_error_text.dart';
import '../logic/email_action_link.dart';
import '../widgets/auth_illustrations.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_layout.dart';
import '../widgets/email_link_sheet.dart';
import '../widgets/morph_submit_button.dart';
import '../widgets/resend_row.dart';

/// "Verify Your Email" — after email sign-up (or an unverified login).
///
/// Firebase (free plan) verifies with a LINK, not an OTP code. So instead
/// of typing a code, the app checks automatically:
/// - every 5 seconds while this screen is open, and
/// - the moment the user comes back to the app from their mail app.
/// When verified, the router moves on by itself.
///
/// ✨ Motion: envelope turns into a ✓, the button morphs loader → ✓,
/// and the status pill shakes when "I've Verified" is tapped too early.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen>
    with WidgetsBindingObserver {
  Timer? _poll;
  bool _checking = false;
  bool _manualCheck = false;
  bool _verified = false;
  int _shake = 0;

  /// Admin-made accounts get their first link here (once per session).
  static final Set<String> _autoSent = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final uid = auth.authUser?.uid;
      if (!auth.staffVerifying || uid == null || !_autoSent.add(uid)) return;
      _resend();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  /// Back from Gmail → check straight away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check({bool manual = false}) async {
    if (_checking || _verified) return;
    _checking = true;
    if (manual) setState(() => _manualCheck = true);
    try {
      final auth = context.read<AuthProvider>();
      if (!auth.isFirebaseEnabled) return;
      final ok = await auth.checkEmailVerified();
      if (!mounted) return;
      if (ok) {
        _poll?.cancel();
        HapticFeedback.lightImpact();
        setState(() => _verified = true);
        context.showToast('Email verified! 🎉', type: ToastType.success);
      } else if (manual) {
        HapticFeedback.mediumImpact();
        setState(() => _shake++);
        context.showToast(
          'Not verified yet — tap the link in your email first.',
          type: ToastType.info,
        );
      }
    } catch (e, st) {
      if (manual && mounted) {
        context.showToast(authErrorText(e, st), type: ToastType.error);
      }
    } finally {
      _checking = false;
      if (mounted && manual) setState(() => _manualCheck = false);
    }
  }

  Future<bool> _resend() async {
    try {
      await context.read<AuthProvider>().resendVerificationEmail();
      if (mounted) {
        context.showToast('Verification email sent', type: ToastType.success);
      }
      return true;
    } catch (e, st) {
      if (mounted) {
        context.showToast(authErrorText(e, st), type: ToastType.error);
      }
      return false;
    }
  }

  /// The email's button failed → finish with the pasted link.
  Future<void> _pasteLink() async {
    final email = context.read<AuthProvider>().authUser?.email ?? '';
    final done = await EmailLinkSheet.show(
      context,
      EmailActionMode.verifyEmail,
    );
    if (!mounted || done == null) return;
    if (done) {
      await _check(manual: true);
    } else {
      context.showToast(
        'That link is for another account. Use the one sent to $email.',
        type: ToastType.warning,
      );
    }
  }

  Future<void> _changeEmail() async {
    final auth = context.read<AuthProvider>();
    final router = GoRouter.of(context);
    final ok = await AppDialog.destructive(
      context,
      title: 'Change email?',
      message:
          'This unverified account will be removed so you can sign up '
          'again with the correct email.',
      confirmLabel: 'Remove & restart',
      icon: Icons.alternate_email_rounded,
    );
    if (!ok || !mounted) return;
    try {
      await auth.deleteUnverifiedAccount();
      router.go(RouteNames.register);
    } catch (e, st) {
      if (mounted) {
        context.showToast(authErrorText(e, st), type: ToastType.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final email = context.select<AuthProvider, String>(
      (a) => a.authUser?.email ?? '',
    );
    final staff = context.select<AuthProvider, bool>((a) => a.staffVerifying);

    return AuthLayout(
      canPop: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: MailIllustration(size: 160, success: _verified)),
          AppSpacing.v16,
          const AuthTitle(
            main: 'Verify your',
            soft: 'email.',
            center: true,
          ).animate().fadeIn(delay: 150.ms).slideY(begin: 0.2),
          AppSpacing.v8,
          Text(
            "We've sent a verification link to",
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v4,
          Text(
            email,
            textAlign: TextAlign.center,
            style: AppTextStyles.h3.copyWith(color: p.textPrimary),
          ),
          if (staff) ...[
            AppSpacing.v12,
            const InfoBanner(
              type: BannerType.info,
              message:
                  'Your admin created this account. Verify your email first, '
                  'then you will set your own password.',
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          const _StepsCard(),
          AppSpacing.v16,
          ShakeOnTrigger(
            trigger: _shake,
            child: _WaitingPill(verified: _verified),
          ),
          const SizedBox(height: AppSpacing.xl),
          MorphSubmitButton(
            label: "I've Verified",
            icon: Icons.verified_rounded,
            state: _verified
                ? SubmitState.success
                : _manualCheck
                ? SubmitState.loading
                : SubmitState.idle,
            onPressed: () => _check(manual: true),
          ),
          AppSpacing.v12,
          ResendRow(onResend: _resend),
          Center(
            child: TextButton.icon(
              onPressed: _verified ? null : _pasteLink,
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Link not working? Paste it here'),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              if (!staff)
                TextButton(
                  onPressed: _changeEmail,
                  child: const Text(
                    'Change Email',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              TextButton(
                onPressed: () => context.read<AuthProvider>().signOut(),
                child: Text(
                  'Use another account',
                  style: TextStyle(color: p.textSecondary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepsCard extends StatelessWidget {
  const _StepsCard();

  static const _steps = [
    (Icons.inbox_rounded, 'Open your inbox', 'Check spam / promotions too.'),
    (Icons.ads_click_rounded, 'Tap the link', '"Verify your email" button.'),
    (Icons.autorenew_rounded, 'Come back here', "We'll detect it instantly."),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: p.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < _steps.length; i++)
            Padding(
              padding: EdgeInsets.only(
                bottom: i == _steps.length - 1 ? 0 : AppSpacing.md,
              ),
              child: StaggeredItem(
                index: i,
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: p.primarySoft,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Icon(
                        _steps[i].$1,
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${i + 1}. ${_steps[i].$2}',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textPrimary,
                            ),
                          ),
                          Text(
                            _steps[i].$3,
                            style: AppTextStyles.caption.copyWith(
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small live status: pulsing dot "Waiting for verification…" → green ✓.
class _WaitingPill extends StatelessWidget {
  const _WaitingPill({required this.verified});
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = verified ? AppColors.success : AppColors.warning;
    Widget dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    if (!verified && !AppMotion.reduced(context)) {
      dot = dot
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .fadeOut(duration: 700.ms);
    }
    return Center(
      child: AnimatedContainer(
        duration: AppMotion.normal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            dot,
            AppSpacing.h8,
            Flexible(
              child: Text(
                verified
                    ? 'Verified — taking you in…'
                    : 'Waiting for verification…',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

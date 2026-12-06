import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../shell/debug_role_switcher.dart';
import '../logic/auth_error_text.dart';
import '../logic/auth_validators.dart';
import '../logic/login_attempt_limiter.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_layout.dart';
import '../widgets/login_hero.dart';
import '../widgets/morph_submit_button.dart';

/// Email + password login (no Google sign-in), links to Forgot / Register.
///
/// After a successful sign-in this screen does NOT navigate itself:
/// AuthProvider changes → the router's redirect sends the user to the
/// right place (verify email / complete profile / role home).
///
/// ✨ Motion: gradient [LoginHero] on top (floating QR tickets, light
/// sweep, spinning logo); Login button morphs into a gooey loader → green ✓ on
/// success; the email + password fields shake on a wrong password.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  final _limiter = LoginAttemptLimiter();

  SubmitState _submit = SubmitState.idle;
  bool _showDev = false;
  int _cooldown = 0;
  int _shake = 0;
  Timer? _ticker;
  Timer? _successReset;

  bool get _loading => _submit != SubmitState.idle;
  bool get _busy => _loading;

  @override
  void dispose() {
    _ticker?.cancel();
    _successReset?.cancel();
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  /// Counts the cooldown down once per second ("Try again in 29s").
  void _startCooldownTicker() {
    _ticker?.cancel();
    setState(() => _cooldown = _limiter.secondsLeft);
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      final left = _limiter.secondsLeft;
      setState(() => _cooldown = left);
      if (left == 0) t.cancel();
    });
  }

  /// Plays the shake + a stronger vibration.
  void _fail() {
    HapticFeedback.mediumImpact();
    setState(() => _shake++);
  }

  Future<void> _login() async {
    if (_busy || _cooldown > 0) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      _fail();
      return;
    }
    context.unfocus();
    setState(() => _submit = SubmitState.loading);
    try {
      await context.read<AuthProvider>().signInWithEmail(
        _email.text,
        _password.text,
      );
      _limiter.reset();
      TextInput.finishAutofillContext();
      if (!mounted) return;
      // ✓ shows while the router takes the user to their home.
      setState(() => _submit = SubmitState.success);
      _successReset = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _submit = SubmitState.idle);
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _submit = SubmitState.idle);
      if (isCredentialError(e)) _fail();
      if (isCredentialError(e) && _limiter.recordFailure()) {
        _startCooldownTicker();
        context.showToast(
          'Too many wrong attempts. Please wait '
          '${_limiter.cooldown.inSeconds} seconds.',
          type: ToastType.warning,
        );
      } else {
        context.showToast(authErrorText(e, st), type: ToastType.error);
      }
    }
  }

  void _forgot() {
    final email = _email.text.trim();
    final uri = Uri(
      path: RouteNames.forgotPassword,
      queryParameters: Validators.email(email) == null
          ? {'email': email}
          : null,
    );
    context.push(uri.toString());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maintenance = context.select<SettingsProvider, bool>(
      (s) => s.maintenanceMode,
    );

    return AuthLayout(
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The web layout shows the brand in its navbar instead.
              if (!AuthLayout.isWeb(context)) ...[
                const LoginHero(),
                const SizedBox(height: AppSpacing.xxl),
              ],
              const AuthHeader(
                title: 'Welcome',
                soft: 'back.',
                subtitle: 'Login to continue to your account',
              ),
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.normal),
                child: maintenance
                    ? const Padding(
                        padding: EdgeInsets.only(top: AppSpacing.lg),
                        child: InfoBanner(
                          type: BannerType.warning,
                          icon: Icons.construction_rounded,
                          title: 'Under maintenance',
                          message:
                              'The app is being updated. Only admins can '
                              'sign in right now — please try again soon.',
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              const SizedBox(height: AppSpacing.xxl),
              ShakeOnTrigger(
                trigger: _shake,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StaggeredItem(
                      index: 0,
                      child: AppTextField(
                        controller: _email,
                        hint: 'Email',
                        prefixIcon: Icons.mail_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [
                          AutofillHints.email,
                          AutofillHints.username,
                        ],
                        validator: Validators.email,
                        onSubmitted: (_) => _passwordFocus.requestFocus(),
                      ),
                    ),
                    AppSpacing.v16,
                    StaggeredItem(
                      index: 1,
                      child: AppPasswordField(
                        controller: _password,
                        focusNode: _passwordFocus,
                        label: null,
                        hint: 'Password',
                        validator: AuthValidators.loginPassword,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _login(),
                      ),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy ? null : _forgot,
                  child: Text(
                    'Forgot Password?',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              AppSpacing.v8,
              StaggeredItem(
                index: 2,
                child: MorphSubmitButton(
                  label: _cooldown > 0 ? 'Try again in ${_cooldown}s' : 'Login',
                  icon: _cooldown > 0 ? Icons.lock_clock_rounded : null,
                  state: _submit,
                  onPressed: _cooldown > 0 ? null : _login,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              AuthFooterLink(
                text: "Don't have an account?",
                action: 'Register',
                onTap: () => context.push(RouteNames.register),
              ),
              if (kDebugMode) ...[
                AppSpacing.v16,
                Center(
                  child: TextButton.icon(
                    onPressed: () => setState(() => _showDev = !_showDev),
                    icon: AnimatedRotation(
                      turns: _showDev ? 0.5 : 0,
                      duration: AppMotion.fast,
                      child: Icon(Icons.expand_more_rounded, color: p.textHint),
                    ),
                    label: Text(
                      'Developer preview',
                      style: AppTextStyles.caption.copyWith(color: p.textHint),
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: AppMotion.of(context, AppMotion.normal),
                  curve: AppMotion.enter,
                  child: _showDev
                      ? const DebugRoleSwitcher().animate().fadeIn(
                          duration: AppMotion.normal,
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

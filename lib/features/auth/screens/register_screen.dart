import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/settings_provider.dart';
import '../logic/auth_error_text.dart';
import '../logic/auth_validators.dart';
import '../logic/register_data.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_layout.dart';
import '../widgets/iub_email_detect_card.dart';
import '../widgets/morph_submit_button.dart';
import '../widgets/pk_phone_field.dart';
import '../widgets/terms_checkbox.dart';

/// Create Account: name, university email, phone, password with live
/// strength meter, terms. ONLY IUB student emails can sign up (no Google,
/// no other emails). There is NO roll-number field: the roll number +
/// department are read from the email (`s23binft1m01017@iub.edu.pk`).
///
/// On success the account + profile are created and a verification email
/// is sent → the router moves to Verify Email automatically.
/// Wide screens (tablet / web) use a 2-column form.
///
/// ✨ Motion: fields shake when something is wrong; the button morphs
/// into a gooey loader → green ✓ when the account is created.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _confirmFocus = FocusNode();

  bool _terms = false;
  bool _termsError = false;
  SubmitState _submit = SubmitState.idle;
  int _shake = 0;
  Timer? _successReset;

  bool get _loading => _submit != SubmitState.idle;

  @override
  void dispose() {
    _successReset?.cancel();
    for (final c in [_name, _email, _phone, _password, _confirm]) {
      c.dispose();
    }
    _confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    if (_loading) return;
    final formOk = _formKey.currentState?.validate() ?? false;
    setState(() => _termsError = !_terms);
    if (!formOk) {
      HapticFeedback.mediumImpact();
      setState(() => _shake++);
      return;
    }
    if (!_terms) {
      HapticFeedback.mediumImpact();
      context.showToast(
        'Please accept the Terms & Privacy Policy',
        type: ToastType.warning,
      );
      return;
    }
    context.unfocus();
    setState(() => _submit = SubmitState.loading);
    try {
      final data = RegisterData.fromForm(
        name: _name.text,
        email: _email.text,
        phoneDigits: _phone.text,
        password: _password.text,
      );
      await context.read<AuthProvider>().register(data);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _submit = SubmitState.success);
      _successReset = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _submit = SubmitState.idle);
      });
      context.showToast(
        'Account created! Check your inbox to verify.',
        type: ToastType.success,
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
    final open = context.select<SettingsProvider, bool>(
      (s) => s.registrationOpen,
    );
    final wideForm = context.screenWidth >= 600;

    // ── Individual fields ──
    final name = AppTextField(
      controller: _name,
      hint: 'Full Name',
      prefixIcon: Icons.person_outline_rounded,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.name],
      validator: AuthValidators.fullName,
    );
    // Email + live "IUB Student detected" card (roll number comes from here).
    final email = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _email,
          hint: 'University Email',
          prefixIcon: Icons.school_outlined,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          validator: AuthValidators.universityEmail,
        ),
        IubEmailDetectCard(email: _email),
      ],
    );
    final phone = PkPhoneField(controller: _phone);
    final password = AppPasswordField(
      controller: _password,
      label: null,
      hint: 'Password',
      showStrength: true,
      validator: Validators.password,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.newPassword],
      onSubmitted: (_) => _confirmFocus.requestFocus(),
    );
    final confirm = AppPasswordField(
      controller: _confirm,
      focusNode: _confirmFocus,
      label: null,
      hint: 'Confirm Password',
      validator: Validators.confirmPassword(() => _password.text),
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.newPassword],
      onSubmitted: (_) => _onSubmit(),
    );
    // Rules list only while the password is still missing something.
    final checklist = ValueListenableBuilder<TextEditingValue>(
      valueListenable: _password,
      builder: (context, v, _) {
        final show = v.text.isNotEmpty && Validators.password(v.text) != null;
        return AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.enter,
          alignment: Alignment.topCenter,
          child: show
              ? Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: PasswordRulesChecklist(password: v.text),
                )
              : const SizedBox(width: double.infinity),
        );
      },
    );

    Widget pair(Widget a, Widget b) => wideForm
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              AppSpacing.h16,
              Expanded(child: b),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [a, AppSpacing.v16, b],
          );

    // Wide: name + phone side by side, email full width (its detect card
    // needs the room), then the two passwords.
    final fields = <Widget>[
      if (wideForm) pair(name, phone) else name,
      email,
      if (!wideForm) phone,
      pair(password, confirm),
    ];

    return AuthLayout(
      showBack: true,
      maxFormWidth: wideForm ? 620 : 460,
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthHeader(
                title: 'Create your',
                soft: 'account.',
                subtitle: 'Join UniEvent 360 and never miss a campus event.',
              ),
              if (!open) ...[
                AppSpacing.v16,
                const InfoBanner(
                  type: BannerType.warning,
                  icon: Icons.lock_outline_rounded,
                  title: 'Registration is closed',
                  message:
                      'New sign-ups are paused by the admin. '
                      'Please check back later.',
                ).animate().fadeIn().shakeX(hz: 3, amount: 3),
              ],
              const SizedBox(height: AppSpacing.xxl),
              ShakeOnTrigger(
                trigger: _shake,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < fields.length; i++) ...[
                      if (i > 0) AppSpacing.v16,
                      StaggeredItem(index: i, child: fields[i]),
                    ],
                  ],
                ),
              ),
              checklist,
              AppSpacing.v16,
              TermsCheckbox(
                value: _terms,
                showError: _termsError,
                onChanged: (v) => setState(() {
                  _terms = v;
                  if (v) _termsError = false;
                }),
              ),
              const SizedBox(height: AppSpacing.xl),
              MorphSubmitButton(
                label: 'Create Account',
                state: _submit,
                onPressed: open ? _onSubmit : null,
              ),
              const SizedBox(height: AppSpacing.xl),
              AuthFooterLink(
                text: 'Already registered?',
                action: 'Login',
                onTap: () => context.canPop()
                    ? context.pop()
                    : context.go(RouteNames.login),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

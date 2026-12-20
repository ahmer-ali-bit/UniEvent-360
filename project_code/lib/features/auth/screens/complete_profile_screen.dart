import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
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

/// Safety screen: the user is signed in (email verified) but has no
/// profile document (rare — e.g. it was removed). They confirm name +
/// phone and the profile is created again. The roll number + department
/// are read from the university email, so there is nothing else to type.
///
/// ✨ Motion: avatar pops in, fields shake on errors, and "Finish Setup"
/// morphs loader → ✓ while the router opens the home screen.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  final _phone = TextEditingController();
  bool _terms = false;
  bool _termsError = false;
  SubmitState _submit = SubmitState.idle;
  int _shake = 0;
  Timer? _successReset;

  @override
  void initState() {
    super.initState();
    final info = context.read<AuthProvider>().authUser;
    _name = TextEditingController(text: info?.displayName ?? '');
  }

  @override
  void dispose() {
    _successReset?.cancel();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    if (_submit != SubmitState.idle) return;
    final ok = _formKey.currentState?.validate() ?? false;
    setState(() => _termsError = !_terms);
    if (!ok || !_terms) {
      HapticFeedback.mediumImpact();
      if (!ok) setState(() => _shake++);
      return;
    }
    context.unfocus();
    final auth = context.read<AuthProvider>();
    final info = auth.authUser;
    if (info == null) return;
    final data = RegisterData.fromForm(
      name: _name.text,
      email: info.email,
      phoneDigits: _phone.text,
      photoUrl: info.photoUrl,
    );
    // e.g. an old account whose email is not a university roll-number email.
    final problem = data.validate(requirePassword: false);
    if (problem != null) {
      HapticFeedback.mediumImpact();
      context.showToast(problem, type: ToastType.error);
      return;
    }
    setState(() => _submit = SubmitState.loading);
    try {
      await auth.completeProfile(data);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _submit = SubmitState.success);
      _successReset = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _submit = SubmitState.idle);
      });
      context.showToast('Welcome to UniEvent 360! 🎉', type: ToastType.success);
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
    final info = context.select<AuthProvider, (String, String?, String?)>(
      (a) => (
        a.authUser?.email ?? '',
        a.authUser?.displayName,
        a.authUser?.photoUrl,
      ),
    );
    final open = context.select<SettingsProvider, bool>(
      (s) => s.registrationOpen,
    );
    final firstName = (info.$2 ?? '').trim().split(' ').first;

    return AuthLayout(
      canPop: false,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: AppAvatar(
                imageUrl: info.$3,
                name: info.$2 ?? info.$1,
                size: 84,
                borderColor: AppColors.primary,
              ),
            ).animate().scale(curve: Curves.easeOutBack, duration: 500.ms),
            AppSpacing.v16,
            AuthTitle(
              main: firstName.isEmpty ? 'Almost' : 'Almost there,',
              soft: firstName.isEmpty ? 'there.' : '$firstName.',
              center: true,
            ).animate().fadeIn(delay: 120.ms).slideY(begin: 0.2),
            AppSpacing.v8,
            Text(
              'Just a few details to set up your account.',
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(color: p.textSecondary),
            ),
            if (!open) ...[
              AppSpacing.v16,
              const InfoBanner(
                type: BannerType.warning,
                icon: Icons.lock_outline_rounded,
                title: 'Registration is closed',
                message: 'New sign-ups are paused by the admin right now.',
              ),
            ],
            const SizedBox(height: AppSpacing.xxl),
            ShakeOnTrigger(
              trigger: _shake,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StaggeredItem(
                    index: 0,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppTextField(
                          initialValue: info.$1,
                          hint: 'Email',
                          prefixIcon: Icons.mail_outline_rounded,
                          locked: true,
                        ),
                        // Roll number + department straight from the email.
                        IubEmailDetectView(email: info.$1),
                      ],
                    ),
                  ),
                  AppSpacing.v16,
                  StaggeredItem(
                    index: 1,
                    child: AppTextField(
                      controller: _name,
                      hint: 'Full Name',
                      prefixIcon: Icons.person_outline_rounded,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      validator: AuthValidators.fullName,
                    ),
                  ),
                  AppSpacing.v16,
                  StaggeredItem(
                    index: 2,
                    child: PkPhoneField(
                      controller: _phone,
                      textInputAction: TextInputAction.done,
                    ),
                  ),
                ],
              ),
            ),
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
              label: 'Finish Setup',
              icon: Icons.check_circle_rounded,
              state: _submit,
              onPressed: open ? _onSubmit : null,
            ),
            AppSpacing.v8,
            Center(
              child: TextButton(
                onPressed: () => context.read<AuthProvider>().signOut(),
                child: Text(
                  'Not you? Sign out',
                  style: TextStyle(color: p.textSecondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

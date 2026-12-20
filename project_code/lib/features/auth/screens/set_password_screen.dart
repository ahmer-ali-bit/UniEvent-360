import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/auth_provider.dart';
import '../../profile/logic/account_logic.dart';
import '../widgets/auth_header.dart';
import '../widgets/auth_layout.dart';
import '../widgets/morph_submit_button.dart';

/// M29 — first sign-in of a staff account created by an Admin.
///
/// Temporary password (re-checked by Firebase) → own strong password.
/// When saved, the live profile flips `mustChangePassword` and the router
/// opens the role's home by itself.
/// ✨ Key icon swings in, fields stagger, morphing button (→ loader → ✓).
class SetPasswordScreen extends StatefulWidget {
  const SetPasswordScreen({super.key});

  @override
  State<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends State<SetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _temp = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  final _newFocus = FocusNode();
  final _confirmFocus = FocusNode();

  SubmitState _submit = SubmitState.idle;
  String? _tempError;
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    _temp.addListener(() {
      if (_tempError != null) setState(() => _tempError = null);
    });
    _new.addListener(_refresh);
  }

  @override
  void dispose() {
    _temp.dispose();
    _new.dispose();
    _confirm.dispose();
    _newFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  Future<void> _save() async {
    context.unfocus();
    if (!(_form.currentState?.validate() ?? false)) {
      HapticFeedback.mediumImpact();
      return;
    }
    setState(() => _submit = SubmitState.loading);
    try {
      await context.read<AuthProvider>().completePasswordSetup(
        tempPassword: _temp.text,
        newPassword: _new.text,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _submit = SubmitState.success);
      context.showToast('Password set — welcome!', type: ToastType.success);
    } catch (e, st) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final err = ErrorMapper.map(e, st);
      setState(() => _submit = SubmitState.idle);
      if (AccountLogic.isWrongPassword(err.code)) {
        setState(() {
          _tempError = 'Temporary password is incorrect';
          _shake++;
        });
        _form.currentState?.validate();
      } else {
        context.showToast(err.message, type: ToastType.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = context.select<AuthProvider, ({String name, String email})?>(
      (a) => switch (a.pendingUser) {
        final u? => (name: u.name, email: u.email),
        null => null,
      },
    );
    final firstName = (user?.name ?? '').split(' ').first;
    final busy = _submit != SubmitState.idle;

    Widget icon = Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: const Icon(Icons.key_rounded, color: Colors.white, size: 46),
    );
    if (!AppMotion.reduced(context)) {
      icon = icon
          .animate()
          .scale(curve: Curves.elasticOut, duration: 900.ms)
          .rotate(begin: -0.08, curve: Curves.elasticOut, duration: 900.ms);
    }

    return AuthLayout(
      canPop: false,
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: icon),
              AppSpacing.v20,
              AuthTitle(
                main: firstName.isEmpty ? 'Set your' : 'Welcome,',
                soft: firstName.isEmpty ? 'password.' : '$firstName.',
                center: true,
              ).animate().fadeIn(delay: 120.ms).slideY(begin: 0.2),
              AppSpacing.v8,
              Text(
                'Your account was created by the university admin. Replace '
                'the temporary password with your own to continue.',
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ),
              if (user != null) ...[
                AppSpacing.v16,
                Center(
                  child: AppChip(
                    label: user.email,
                    icon: Icons.mail_outline_rounded,
                    color: AppColors.primary,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xxl),
              ShakeOnTrigger(
                trigger: _shake,
                child: AppPasswordField(
                  controller: _temp,
                  label: 'Temporary Password',
                  hint: 'From the admin',
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _newFocus.requestFocus(),
                  validator: (v) {
                    if (_tempError != null) return _tempError;
                    return (v ?? '').isEmpty
                        ? 'Please enter the temporary password'
                        : null;
                  },
                ),
              ).staggered(0),
              AppSpacing.v16,
              AppPasswordField(
                controller: _new,
                focusNode: _newFocus,
                label: 'New Password',
                hint: 'At least 8 characters',
                showStrength: true,
                showChecklist: true,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _confirmFocus.requestFocus(),
                validator: AccountLogic.newPasswordValidator(() => _temp.text),
              ).staggered(1),
              AppSpacing.v16,
              AppPasswordField(
                controller: _confirm,
                focusNode: _confirmFocus,
                label: 'Confirm New Password',
                hint: 'Type the new password again',
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                validator: Validators.confirmPassword(() => _new.text),
              ).staggered(2),
              const SizedBox(height: AppSpacing.xl),
              MorphSubmitButton(
                label: 'Save & Continue',
                icon: Icons.lock_rounded,
                state: _submit,
                onPressed: busy ? null : _save,
              ).staggered(3),
              AppSpacing.v8,
              Center(
                child: TextButton(
                  onPressed: busy
                      ? null
                      : () => context.read<AuthProvider>().signOut(),
                  child: Text(
                    'Not you? Sign out',
                    style: TextStyle(color: p.textSecondary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

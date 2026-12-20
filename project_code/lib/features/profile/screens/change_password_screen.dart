import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/profile_provider.dart';
import '../../auth/widgets/morph_submit_button.dart';
import '../logic/account_logic.dart';
import '../widgets/account_web_kit.dart';

/// M02 — Change Password.
///
/// Current password (Firebase re-checks it = re-authentication), new
/// password with a live strength meter + checklist, confirm.
/// A wrong current password shows under that field and the field shakes.
/// Other devices are signed out automatically by Firebase.
///
/// Phone: one column (checklist card under the fields, like the design).
/// Web: Account-center page — ring + checklist on the left, the form on
/// the right, a normal-size button and good-habit tips (see [_web]).
/// ✨ Strength ring fills as rules pass, lock icon snaps shut when ready,
/// field shake on error, morphing Update button (→ loader → ✓).
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  final _newFocus = FocusNode();
  final _confirmFocus = FocusNode();

  SubmitState _submit = SubmitState.idle;
  String? _currentError;
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    _current.addListener(_onCurrentChanged);
    _new.addListener(_refresh);
    _confirm.addListener(_refresh);
  }

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    _newFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  void _onCurrentChanged() {
    if (_currentError != null) _currentError = null;
    setState(() {});
  }

  int get _passed =>
      PasswordRule.values.where((r) => r.check(_new.text)).length;

  bool get _matches => _confirm.text.isNotEmpty && _confirm.text == _new.text;

  bool get _different => _new.text.isNotEmpty && _new.text != _current.text;

  bool get _ready =>
      _current.text.isNotEmpty &&
      _passed == PasswordRule.values.length &&
      _matches &&
      _different;

  Future<void> _save() async {
    context.unfocus();
    if (!(_form.currentState?.validate() ?? false)) {
      HapticFeedback.mediumImpact();
      return;
    }
    if (!_ready) return;
    setState(() => _submit = SubmitState.loading);
    try {
      await context.read<ProfileProvider>().changePassword(
        currentPassword: _current.text,
        newPassword: _new.text,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _submit = SubmitState.success);
      context.showToast('Password updated', type: ToastType.success);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted && context.canPop()) context.pop();
    } catch (e, st) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final err = ErrorMapper.map(e, st);
      setState(() => _submit = SubmitState.idle);
      if (AccountLogic.isWrongPassword(err.code)) {
        setState(() {
          _currentError = 'Current password is incorrect';
          _shake++;
        });
        _form.currentState?.validate();
      } else {
        context.showToast(err.message, type: ToastType.error);
      }
    }
  }

  bool get _dirty =>
      _current.text.isNotEmpty ||
      _new.text.isNotEmpty ||
      _confirm.text.isNotEmpty;

  /// Web sub-menu guard: typed something → ask before leaving.
  Future<bool> _canLeave() async {
    if (!_dirty || _submit != SubmitState.idle) return true;
    return AppDialog.confirm(
      context,
      title: 'Discard changes?',
      message: 'The passwords you typed will be cleared.',
      confirmLabel: 'Discard',
      icon: Icons.delete_sweep_rounded,
      color: AppColors.error,
    );
  }

  String get _strengthLabel => switch (_passed) {
    0 => 'Not set',
    1 || 2 => 'Weak',
    3 || 4 => 'Okay',
    _ => _ready ? 'Strong · ready' : 'Strong',
  };

  /// ✨ WEB: Account-center page. Left column = title, help text, the
  /// live lock ring and the checklist; right = the form with a
  /// normal-size button (not full width); good-habit tips below.
  Widget _web({
    required Widget fields,
    required Widget checklist,
    required Widget button,
    required Widget note,
  }) {
    final p = context.palette;
    final progress = _passed / PasswordRule.values.length;
    final ring = Row(
      children: [
        Transform.scale(
          scale: 0.8,
          alignment: Alignment.centerLeft,
          child: _LockRing(progress: progress, locked: _ready),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Strength',
                style: AppTextStyles.micro.copyWith(color: p.textHint),
              ),
              AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.fast),
                child: Text(
                  _strengthLabel,
                  key: ValueKey(_strengthLabel),
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.w700,
                    color: _ready
                        ? AppColors.success
                        : (_passed == 0 ? p.textSecondary : p.textPrimary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final form = Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: p.border.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          fields,
          AppSpacing.v24,
          Divider(height: 1, color: p.border.withValues(alpha: 0.5)),
          AppSpacing.v20,
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(width: 220, child: button),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: note,
              ),
            ],
          ),
        ],
      ),
    );

    return AccountWebLayout(
      current: AccountPage.password,
      title: 'Password & security',
      description: 'Change your password. You stay signed in on this browser.',
      canLeave: _canLeave,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AccountSection(
            index: 0,
            title: 'Update your password',
            description:
                'Enter your current password, then choose a new strong '
                'one. The ring fills as each rule passes.',
            footer: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [ring, AppSpacing.v12, checklist],
            ),
            child: form,
          ),
          AccountSection.divider(context),
          const AccountSection(
            index: 1,
            title: 'Good habits',
            description: 'Simple ways to keep your account safe.',
            child: WebPanel(
              children: [
                WebRow(
                  icon: Icons.short_text_rounded,
                  iconColor: AppColors.primary,
                  title: 'Use a passphrase',
                  subtitle:
                      'Three or more random words are easy to remember '
                      'and hard to guess.',
                ),
                WebRow(
                  icon: Icons.key_rounded,
                  iconColor: AppColors.warning,
                  title: 'One password per account',
                  subtitle:
                      'Never reuse your UniEvent password on other sites.',
                ),
                WebRow(
                  icon: Icons.help_outline_rounded,
                  iconColor: AppColors.info,
                  title: 'Forgot your current password?',
                  subtitle:
                      'Log out and use "Forgot password" on the sign-in '
                      'screen to get a reset link.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _submit != SubmitState.idle;

    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShakeOnTrigger(
          trigger: _shake,
          child: AppPasswordField(
            controller: _current,
            label: 'Current Password',
            hint: 'Enter your current password',
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _newFocus.requestFocus(),
            validator: (v) {
              if (_currentError != null) return _currentError;
              return (v ?? '').isEmpty
                  ? 'Please enter your current password'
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
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _confirmFocus.requestFocus(),
          validator: AccountLogic.newPasswordValidator(() => _current.text),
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
      ],
    );

    final checklist = _RulesCard(
      password: _new.text,
      matches: _matches,
      different: _different,
    );

    final button = MorphSubmitButton(
      label: 'Update Password',
      icon: Icons.lock_reset_rounded,
      state: _submit,
      onPressed: _ready && !busy ? _save : null,
    );

    const note = _InfoNote(
      'For your safety, other devices signed in to this account will be '
      'signed out.',
    );

    return Scaffold(
      appBar: const AppAppBar(title: 'Change Password'),
      body: SafeArea(
        top: false,
        child: Form(
          key: _form,
          child: AutofillGroup(
            child: LayoutBuilder(
              builder: (context, c) {
                // Inside the web frame → always the web layout.
                if (c.maxWidth < 900 && !WebFrameScope.active(context)) {
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.lg,
                      AppSpacing.page,
                      AppSpacing.xxxl,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: _LockRing(
                                progress: _passed / PasswordRule.values.length,
                                locked: _ready,
                              ),
                            ),
                            AppSpacing.v16,
                            fields,
                            AppSpacing.v20,
                            checklist.staggered(3),
                            AppSpacing.v24,
                            button.staggered(4),
                            AppSpacing.v12,
                            note,
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return _web(
                  fields: fields,
                  checklist: checklist,
                  button: button,
                  note: note,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// ✨ Ring around a lock: fills (red → green) as rules pass; the lock
/// snaps shut with a bounce when everything is ready.
class _LockRing extends StatelessWidget {
  const _LockRing({required this.progress, required this.locked});
  final double progress;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.slow);
    final color = Color.lerp(
      AppColors.error,
      AppColors.success,
      progress.clamp(0, 1),
    )!;

    return SizedBox(
      width: 92,
      height: 92,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: progress),
              duration: d,
              curve: AppMotion.emphasized,
              builder: (context, v, _) => CircularProgressIndicator(
                value: v,
                strokeWidth: 5,
                strokeCap: StrokeCap.round,
                backgroundColor: p.border,
                color: progress == 0 ? p.border : color,
              ),
            ),
          ),
          AnimatedContainer(
            duration: d,
            curve: AppMotion.enter,
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: locked
                  ? const LinearGradient(
                      colors: [AppColors.success, Color(0xFF22C55E)],
                    )
                  : AppColors.primaryGradient,
              boxShadow: [
                BoxShadow(
                  color: (locked ? AppColors.success : AppColors.primary)
                      .withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: AnimatedSwitcher(
              duration: d,
              transitionBuilder: (child, a) => ScaleTransition(
                scale: CurvedAnimation(parent: a, curve: Curves.elasticOut),
                child: child,
              ),
              child: Icon(
                locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                key: ValueKey(locked),
                color: Colors.white,
                size: 30,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Soft card with the 5 password rules + "matches" + "different".
class _RulesCard extends StatelessWidget {
  const _RulesCard({
    required this.password,
    required this.matches,
    required this.different,
  });

  final String password;
  final bool matches;
  final bool different;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.primarySoft.withValues(alpha: context.isDark ? 0.5 : 0.6),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          PasswordRulesChecklist(password: password),
          _Check(label: 'Both new passwords match', ok: matches),
          _Check(label: 'Different from your current password', ok: different),
        ],
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.label, required this.ok});
  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.fast),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: ok
                ? const Icon(
                    Icons.check_circle_rounded,
                    key: ValueKey(true),
                    color: AppColors.success,
                    size: 18,
                  )
                : Icon(
                    Icons.radio_button_unchecked_rounded,
                    key: const ValueKey(false),
                    color: p.textHint,
                    size: 18,
                  ),
          ),
          AppSpacing.h8,
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: ok ? p.textPrimary : p.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  const _InfoNote(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 16, color: p.textHint),
        AppSpacing.h8,
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
      ],
    );
  }
}

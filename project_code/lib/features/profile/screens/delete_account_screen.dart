import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../auth/widgets/morph_submit_button.dart';
import '../logic/account_logic.dart';
import '../widgets/account_web_kit.dart';

enum _Step { password, confirm }

/// M02 — Delete Account (2 safe steps, like the design).
///
/// 1. Warning + "this will permanently delete" list + current password
///    (checked with Firebase right away).
/// 2. "Are you sure?" + type DELETE exactly → Yes, delete.
///
/// Then: profile doc + roll-number lock are deleted (one batch) and the
/// Firebase login is removed. The auth status is frozen meanwhile, so the
/// app goes straight to Login (no "Complete profile" flash).
/// The Super Admin account is protected and sees an explanation instead.
///
/// Web: Account-center page (see [_DeleteAccountScreenState._web]) —
/// danger banner, what gets deleted, a 2-step card with a vertical step
/// tracker, and gentler alternatives (notifications, privacy, support).
///
/// ✨ Steps morph into each other, warning icon pulses, field shakes on a
/// wrong password, DELETE field turns green when typed, red morph button.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _passForm = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  _Step _step = _Step.password;
  SubmitState _submit = SubmitState.idle;
  String? _passError;
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    _password.addListener(() {
      if (_passError != null) _passError = null;
      setState(() {});
    });
    _confirm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _busy => _submit != SubmitState.idle;

  void _wrongPassword() {
    setState(() {
      _step = _Step.password;
      _submit = SubmitState.idle;
      _passError = 'Incorrect password';
      _shake++;
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _passForm.currentState?.validate(),
    );
  }

  void _fail(Object e, StackTrace st) {
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    final err = ErrorMapper.map(e, st);
    if (AccountLogic.isWrongPassword(err.code)) {
      _wrongPassword();
    } else {
      setState(() => _submit = SubmitState.idle);
      context.showToast(err.message, type: ToastType.error);
    }
  }

  /// Step 1 → check the password with Firebase, then show step 2.
  Future<void> _continue() async {
    context.unfocus();
    if (!(_passForm.currentState?.validate() ?? false)) {
      HapticFeedback.mediumImpact();
      setState(() => _shake++);
      return;
    }
    setState(() => _submit = SubmitState.loading);
    try {
      await context.read<ProfileProvider>().verifyPassword(_password.text);
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() {
        _submit = SubmitState.idle;
        _step = _Step.confirm;
      });
    } catch (e, st) {
      _fail(e, st);
    }
  }

  /// Step 2 → delete for good.
  Future<void> _delete() async {
    context.unfocus();
    if (!AccountLogic.isDeleteConfirmed(_confirm.text)) return;
    setState(() => _submit = SubmitState.loading);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await context.read<ProfileProvider>().deleteAccount(
        _password.text,
        onDeleted: () async {
          if (mounted) setState(() => _submit = SubmitState.success);
          HapticFeedback.heavyImpact();
          messenger?.hideCurrentSnackBar();
          if (mounted) {
            context.showToast(
              'Your account has been deleted. Goodbye!',
              type: ToastType.success,
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 1200));
        },
      );
    } catch (e, st) {
      _fail(e, st);
    }
  }

  void _back() {
    if (_busy) return;
    if (_step == _Step.confirm) {
      setState(() {
        _step = _Step.password;
        _confirm.clear();
      });
      return;
    }
    context.canPop() ? context.pop() : context.go('/');
  }

  /// Web sub-menu guard: never leave in the middle of a delete.
  Future<bool> _canLeave() async => !_busy;

  /// Web "gentler option" rows → sibling account pages.
  void _openSibling(String path) {
    if (_busy) return;
    context.pushReplacement(path);
  }

  /// ✨ WEB: Account-center page.
  /// Danger banner → what gets deleted → 2-step card (step tracker on the
  /// left) → "Need a break instead?" alternatives.
  Widget _web(UserModel user) {
    final confirm = _step == _Step.confirm;
    final overview = AccountWebLayout.overviewPath(user.role);

    final stepView = MorphSwitcher(
      child: confirm
          ? _WebConfirmStep(
              key: const ValueKey('web-confirm'),
              controller: _confirm,
              submit: _submit,
              onDelete: _delete,
              onBack: _back,
            )
          : _WebPasswordStep(
              key: const ValueKey('web-pass'),
              formKey: _passForm,
              password: _password,
              error: _passError,
              shake: _shake,
              submit: _submit,
              onContinue: _continue,
              onCancel: () =>
                  context.canPop() ? context.pop() : context.go(overview),
            ),
    );

    return AccountWebLayout(
      current: AccountPage.deleteAccount,
      title: 'Delete account',
      description:
          'Permanently remove your UniEvent 360 account and all of its '
          'data.',
      canLeave: _canLeave,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _DangerBanner().fadeInUp(),
          AppSpacing.v32,
          AccountSection(
            index: 0,
            title: 'Before you go',
            description:
                'Tickets for upcoming events stop working. Refunds follow '
                'each event’s refund policy.',
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              decoration: _panelDecoration(context, danger: true),
              child: const _DeleteList(),
            ),
          ),
          AccountSection.divider(context),
          AccountSection(
            index: 1,
            title: confirm ? 'Final confirmation' : 'Confirm it’s you',
            description: confirm
                ? 'Type ${AccountLogic.deleteWord} to unlock the button. '
                      'This is the last step.'
                : 'Enter your password. We check it before anything is '
                      'deleted.',
            footer: _StepTracker(confirm: confirm),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              decoration: _panelDecoration(context),
              child: stepView,
            ),
          ),
          AccountSection.divider(context),
          AccountSection(
            index: 2,
            title: 'Need a break instead?',
            description: 'You can stay without the noise.',
            child: WebPanel(
              children: [
                WebRow(
                  icon: Icons.notifications_off_outlined,
                  iconColor: AppColors.primary,
                  title: 'Turn off notifications',
                  subtitle: 'Keep your tickets, stop the alerts.',
                  onTap: () => _openSibling(RouteNames.settings),
                ),
                WebRow(
                  icon: Icons.visibility_off_outlined,
                  iconColor: AppColors.info,
                  title: 'Hide my profile',
                  subtitle: 'Others won’t see you in attendee lists.',
                  onTap: () => _openSibling(RouteNames.settings),
                ),
                WebRow(
                  icon: Icons.support_agent_outlined,
                  iconColor: AppColors.success,
                  title: 'Talk to support',
                  subtitle: 'Tell us what went wrong — we read every message.',
                  onTap: () => _openSibling(RouteNames.help),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// WEB, Super Admin: deletion is blocked (inside the account center).
  Widget _webProtected() {
    return const AccountWebLayout(
      current: AccountPage.deleteAccount,
      title: 'Delete account',
      description: 'This account cannot be deleted.',
      child: WebPanel(
        children: [
          WebRow(
            icon: Icons.shield_rounded,
            iconColor: AppColors.primary,
            title: 'Protected account',
            subtitle:
                'The Super Admin account cannot be deleted. It is needed to '
                'manage admins and the whole system.',
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, UserModel?>((a) => a.user);
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final allowed = AccountLogic.canDeleteAccount(user.role);

    return PopScope(
      canPop: _step == _Step.password && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppAppBar(
          titleWidget: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.delete_forever_rounded,
                color: AppColors.error,
                size: 22,
              ),
              AppSpacing.h8,
              Flexible(
                child: Text(
                  'Delete Account',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.h3.copyWith(color: AppColors.error),
                ),
              ),
            ],
          ),
          onBack: _back,
        ),
        body: SafeArea(
          top: false,
          child: !allowed
              ? LayoutBuilder(
                  builder: (context, c) =>
                      c.maxWidth >= 900 || WebFrameScope.active(context)
                      ? _webProtected()
                      : const _ProtectedView(),
                )
              : LayoutBuilder(
                  builder: (context, c) {
                    // Inside the web frame → always the web layout.
                    if (c.maxWidth >= 900 || WebFrameScope.active(context)) {
                      return _web(user);
                    }
                    final stepView = MorphSwitcher(
                      child: _step == _Step.password
                          ? _PasswordStep(
                              key: const ValueKey('pass'),
                              formKey: _passForm,
                              password: _password,
                              error: _passError,
                              shake: _shake,
                              submit: _submit,
                              showList: c.maxWidth < 900,
                              onContinue: _continue,
                            )
                          : _ConfirmStep(
                              key: const ValueKey('confirm'),
                              controller: _confirm,
                              submit: _submit,
                              onDelete: _delete,
                              onCancel: _back,
                            ),
                    );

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
                          child: stepView,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

// ───────────────────────────── Step 1 ─────────────────────────────

class _PasswordStep extends StatelessWidget {
  const _PasswordStep({
    super.key,
    required this.formKey,
    required this.password,
    required this.error,
    required this.shake,
    required this.submit,
    required this.showList,
    required this.onContinue,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController password;
  final String? error;
  final int shake;
  final SubmitState submit;
  final bool showList;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _DangerBanner().staggered(0),
          if (showList) ...[AppSpacing.v24, const _DeleteList()],
          AppSpacing.v24,
          Text(
            'Please confirm your password to continue',
            style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
          ).staggered(6),
          AppSpacing.v12,
          ShakeOnTrigger(
            trigger: shake,
            child: AppPasswordField(
              controller: password,
              label: 'Password',
              hint: 'Enter your password',
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onContinue(),
              validator: (v) {
                if (error != null) return error;
                return (v ?? '').isEmpty ? 'Password is required' : null;
              },
            ),
          ).staggered(7),
          AppSpacing.v24,
          MorphSubmitButton(
            label: 'Continue',
            icon: Icons.arrow_forward_rounded,
            color: AppColors.error,
            state: submit,
            onPressed: password.text.isEmpty ? null : onContinue,
          ).staggered(8),
          AppSpacing.v12,
          Center(
            child: TextButton.icon(
              onPressed: () => context.push(RouteNames.settings),
              icon: const Icon(Icons.notifications_off_outlined, size: 18),
              label: const Text('Just need a break? Turn off notifications'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DangerBanner extends StatelessWidget {
  const _DangerBanner();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.errorSoft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.error,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.priority_high_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'This action cannot be undone',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'All your data will be permanently deleted.',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "This will permanently delete:" + 5 rows (staggered).
class _DeleteList extends StatelessWidget {
  const _DeleteList();

  static const items = [
    (Icons.person_outline_rounded, 'Your profile information'),
    (Icons.confirmation_number_outlined, 'Your bookings and QR tickets'),
    (Icons.workspace_premium_outlined, 'Your certificates'),
    (Icons.interests_outlined, 'Your interests and settings'),
    (Icons.key_outlined, 'Your login (email and password)'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'This will permanently delete:',
          style: AppTextStyles.title.copyWith(color: p.textPrimary),
        ),
        AppSpacing.v12,
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(
                    items[i].$1,
                    size: 18,
                    color: AppColors.error.withValues(alpha: 0.8),
                  ),
                ),
                AppSpacing.h12,
                Expanded(
                  child: Text(
                    items[i].$2,
                    style: AppTextStyles.body.copyWith(color: p.textSecondary),
                  ),
                ),
              ],
            ),
          ).staggered(i + 1),
      ],
    );
  }
}

// ───────────────────────────── Step 2 ─────────────────────────────

class _ConfirmStep extends StatelessWidget {
  const _ConfirmStep({
    super.key,
    required this.controller,
    required this.submit,
    required this.onDelete,
    required this.onCancel,
  });

  final TextEditingController controller;
  final SubmitState submit;
  final VoidCallback onDelete;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ok = AccountLogic.isDeleteConfirmed(controller.text);
    final busy = submit != SubmitState.idle;
    final d = AppMotion.of(context, AppMotion.normal);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSpacing.v8,
        const Center(child: _PulsingWarning()),
        AppSpacing.v20,
        Text(
          'Are you sure?',
          textAlign: TextAlign.center,
          style: AppTextStyles.h2.copyWith(color: p.textPrimary),
        ).staggered(0),
        AppSpacing.v8,
        Text(
          'This action cannot be undone. All your data will be permanently '
          'deleted.',
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(color: p.textSecondary),
        ).staggered(1),
        AppSpacing.v24,
        Text.rich(
          TextSpan(
            text: 'Type ',
            children: [
              TextSpan(
                text: '"${AccountLogic.deleteWord}"',
                style: const TextStyle(
                  color: AppColors.error,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const TextSpan(text: ' to confirm'),
            ],
          ),
          style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
        ).staggered(2),
        AppSpacing.v8,
        AnimatedContainer(
          duration: d,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            boxShadow: ok
                ? [
                    BoxShadow(
                      color: AppColors.success.withValues(alpha: 0.25),
                      blurRadius: 14,
                    ),
                  ]
                : const [],
          ),
          child: AppTextField(
            controller: controller,
            hint: AccountLogic.deleteWord,
            prefixIcon: Icons.keyboard_rounded,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[],
            onSubmitted: (_) => ok ? onDelete() : null,
            suffix: AnimatedSwitcher(
              duration: d,
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: ok
                  ? const Padding(
                      key: ValueKey('ok'),
                      padding: EdgeInsets.only(right: AppSpacing.md),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.success,
                      ),
                    )
                  : const SizedBox(key: ValueKey('no'), width: 0),
            ),
          ),
        ).staggered(3),
        AppSpacing.v24,
        MorphSubmitButton(
          label: 'Yes, Delete My Account',
          icon: Icons.delete_forever_rounded,
          color: AppColors.error,
          state: submit,
          onPressed: ok ? onDelete : null,
        ).staggered(4),
        AppSpacing.v12,
        AnimatedOpacity(
          duration: d,
          opacity: busy ? 0 : 1,
          child: AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.outline,
            onPressed: busy ? null : onCancel,
          ),
        ).staggered(5),
      ],
    );
  }
}

/// ✨ Red warning triangle: shakes once on arrival, then gently pulses.
class _PulsingWarning extends StatelessWidget {
  const _PulsingWarning();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Widget icon = Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        color: p.errorSoft,
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.error.withValues(alpha: 0.25),
          width: 6,
        ),
      ),
      child: const Icon(
        Icons.warning_amber_rounded,
        color: AppColors.error,
        size: 44,
      ),
    );
    if (AppMotion.reduced(context)) return icon;
    return icon
        .animate()
        .scale(
          begin: const Offset(0.6, 0.6),
          end: const Offset(1, 1),
          duration: 500.ms,
          curve: Curves.elasticOut,
        )
        .then()
        .shake(hz: 4, rotation: 0.06, duration: 450.ms)
        .then()
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .scaleXY(
          begin: 1,
          end: 1.06,
          duration: 900.ms,
          curve: Curves.easeInOut,
        );
  }
}

// ───────────────────────────── Web ─────────────────────────────

/// Web panel look; [danger] = soft red border.
BoxDecoration _panelDecoration(BuildContext context, {bool danger = false}) {
  final p = context.palette;
  return BoxDecoration(
    color: p.surface,
    borderRadius: BorderRadius.circular(AppRadius.lg),
    border: Border.all(
      color: danger
          ? AppColors.error.withValues(alpha: 0.35)
          : p.border.withValues(alpha: 0.7),
    ),
  );
}

/// ✨ Vertical 2-step tracker: step 1 turns into a green ✓ and the line
/// fills down to step 2 (red = current step).
class _StepTracker extends StatelessWidget {
  const _StepTracker({required this.confirm});
  final bool confirm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.slow);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepDot(
          number: 1,
          label: 'Verify password',
          done: confirm,
          active: !confirm,
        ),
        Padding(
          padding: const EdgeInsets.only(left: 13),
          child: Container(
            width: 2,
            height: 24,
            alignment: Alignment.topCenter,
            color: p.border,
            child: AnimatedContainer(
              duration: d,
              curve: Curves.easeInOutCubic,
              width: 2,
              height: confirm ? 24 : 0,
              color: AppColors.success,
            ),
          ),
        ),
        _StepDot(
          number: 2,
          label: 'Type ${AccountLogic.deleteWord}',
          done: false,
          active: confirm,
        ),
      ],
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.number,
    required this.label,
    required this.done,
    required this.active,
  });

  final int number;
  final String label;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    final color = done
        ? AppColors.success
        : (active ? AppColors.error : p.surfaceVariant);
    return Row(
      children: [
        AnimatedContainer(
          duration: d,
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: AnimatedSwitcher(
            duration: d,
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: done
                ? const Icon(
                    Icons.check_rounded,
                    key: ValueKey('done'),
                    size: 16,
                    color: Colors.white,
                  )
                : Text(
                    '$number',
                    key: ValueKey('n$number'),
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : p.textSecondary,
                    ),
                  ),
          ),
        ),
        AppSpacing.h12,
        Expanded(
          child: AnimatedDefaultTextStyle(
            duration: d,
            style: AppTextStyles.bodyMedium.copyWith(
              color: active || done ? p.textPrimary : p.textHint,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
            child: Text(label),
          ),
        ),
      ],
    );
  }
}

/// Web step 1: password + a normal-size red Continue button.
class _WebPasswordStep extends StatelessWidget {
  const _WebPasswordStep({
    super.key,
    required this.formKey,
    required this.password,
    required this.error,
    required this.shake,
    required this.submit,
    required this.onContinue,
    required this.onCancel,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController password;
  final String? error;
  final int shake;
  final SubmitState submit;
  final VoidCallback onContinue;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final busy = submit != SubmitState.idle;
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ShakeOnTrigger(
            trigger: shake,
            child: AppPasswordField(
              controller: password,
              label: 'Password',
              hint: 'Enter your password',
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onContinue(),
              validator: (v) {
                if (error != null) return error;
                return (v ?? '').isEmpty ? 'Password is required' : null;
              },
            ),
          ),
          AppSpacing.v24,
          Divider(height: 1, color: p.border.withValues(alpha: 0.5)),
          AppSpacing.v20,
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 200,
                child: MorphSubmitButton(
                  label: 'Continue',
                  icon: Icons.arrow_forward_rounded,
                  color: AppColors.error,
                  height: 46,
                  state: submit,
                  onPressed: password.text.isEmpty ? null : onContinue,
                ),
              ),
              IntrinsicWidth(
                child: AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.text,
                  size: AppButtonSize.sm,
                  fullWidth: false,
                  onPressed: busy ? null : onCancel,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Web step 2: "Are you sure?" + type DELETE (field glows green) →
/// red "Yes, delete my account".
class _WebConfirmStep extends StatelessWidget {
  const _WebConfirmStep({
    super.key,
    required this.controller,
    required this.submit,
    required this.onDelete,
    required this.onBack,
  });

  final TextEditingController controller;
  final SubmitState submit;
  final VoidCallback onDelete;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ok = AccountLogic.isDeleteConfirmed(controller.text);
    final busy = submit != SubmitState.idle;
    final d = AppMotion.of(context, AppMotion.normal);

    Widget icon = Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(color: p.errorSoft, shape: BoxShape.circle),
      child: const Icon(
        Icons.warning_amber_rounded,
        color: AppColors.error,
        size: 26,
      ),
    );
    if (!AppMotion.reduced(context)) {
      icon = icon
          .animate()
          .scale(
            begin: const Offset(0.6, 0.6),
            end: const Offset(1, 1),
            duration: 450.ms,
            curve: Curves.elasticOut,
          )
          .then()
          .shake(hz: 4, rotation: 0.06, duration: 400.ms);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            icon,
            AppSpacing.h16,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Are you sure?',
                    style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Your password is correct. One more step and '
                    'everything is gone for good.',
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        AppSpacing.v20,
        Text.rich(
          TextSpan(
            text: 'Type ',
            children: [
              TextSpan(
                text: '"${AccountLogic.deleteWord}"',
                style: const TextStyle(
                  color: AppColors.error,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const TextSpan(text: ' to confirm'),
            ],
          ),
          style: AppTextStyles.bodyMedium.copyWith(color: p.textPrimary),
        ),
        AppSpacing.v8,
        AnimatedContainer(
          duration: d,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            boxShadow: ok
                ? [
                    BoxShadow(
                      color: AppColors.success.withValues(alpha: 0.25),
                      blurRadius: 14,
                    ),
                  ]
                : const [],
          ),
          child: AppTextField(
            controller: controller,
            hint: AccountLogic.deleteWord,
            prefixIcon: Icons.keyboard_rounded,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[],
            onSubmitted: (_) => ok ? onDelete() : null,
            suffix: AnimatedSwitcher(
              duration: d,
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: ok
                  ? const Padding(
                      key: ValueKey('ok'),
                      padding: EdgeInsets.only(right: AppSpacing.md),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.success,
                      ),
                    )
                  : const SizedBox(key: ValueKey('no'), width: 0),
            ),
          ),
        ),
        AppSpacing.v24,
        Divider(height: 1, color: p.border.withValues(alpha: 0.5)),
        AppSpacing.v20,
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 260,
              child: MorphSubmitButton(
                label: 'Yes, delete my account',
                icon: Icons.delete_forever_rounded,
                color: AppColors.error,
                height: 46,
                state: submit,
                onPressed: ok ? onDelete : null,
              ),
            ),
            AnimatedOpacity(
              duration: d,
              opacity: busy ? 0 : 1,
              child: IntrinsicWidth(
                child: AppButton.outline(
                  label: 'Back',
                  icon: Icons.arrow_back_rounded,
                  size: AppButtonSize.sm,
                  fullWidth: false,
                  onPressed: busy ? null : onBack,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Super Admin: deletion is blocked.
class _ProtectedView extends StatelessWidget {
  const _ProtectedView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: AppSpacing.pageAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: EmptyState(
            icon: Icons.shield_rounded,
            title: 'Protected account',
            message:
                'The Super Admin account cannot be deleted. It is needed to '
                'manage admins and the whole system.',
            actionLabel: 'Go back',
            onAction: () => context.canPop() ? context.pop() : context.go('/'),
          ),
        ),
      ),
    );
  }
}

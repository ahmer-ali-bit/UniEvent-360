import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/departments.dart';
import '../../../core/constants/enums.dart';
import '../../../core/errors/error_mapper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/roll_number_parser.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../data/repositories/admin_user_repository.dart';
import '../../auth/logic/auth_validators.dart';
import '../../auth/widgets/morph_submit_button.dart';
import '../logic/scope_logic.dart';
import '../logic/user_admin_logic.dart';
import 'scope_picker.dart';

typedef CreateAccountCallback =
    Future<UserModel> Function(NewStaffAccount data);

/// Opens "Create staff account": bottom sheet on phones, dialog on web.
Future<void> showCreateStaffAccount(
  BuildContext context, {
  required UserModel actor,
  required CreateAccountCallback onCreate,
  required bool wide,
}) {
  final form = CreateStaffAccountForm(
    actor: actor,
    onCreate: onCreate,
    wide: wide,
  );
  if (!wide) {
    return AppBottomSheet.show<void>(
      context,
      title: 'Create Staff Account',
      isDismissible: false,
      child: form,
    );
  }
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xxl),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.brXl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const _IconTile(icon: Icons.person_add_alt_1_rounded),
                  AppSpacing.h12,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Create Staff Account',
                          style: AppTextStyles.h3.copyWith(
                            color: ctx.palette.textPrimary,
                          ),
                        ),
                        Text(
                          'They sign in with a temporary password and set '
                          'their own at first sign-in.',
                          style: AppTextStyles.caption.copyWith(
                            color: ctx.palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              AppSpacing.v20,
              form,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Form → credentials card. Talks to the outside only through [onCreate].
class CreateStaffAccountForm extends StatefulWidget {
  const CreateStaffAccountForm({
    super.key,
    required this.actor,
    required this.onCreate,
    this.wide = false,
  });

  /// Who creates the account (decides roles + allowed emails).
  final UserModel actor;
  final CreateAccountCallback onCreate;

  /// Two-column fields (web dialog).
  final bool wide;

  @override
  State<CreateStaffAccountForm> createState() => _CreateStaffAccountFormState();
}

class _CreateStaffAccountFormState extends State<CreateStaffAccountForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _department = TextEditingController();
  late final List<UserRole> _roles = UserAdminLogic.creatableRoles(
    widget.actor.role,
  );
  late UserRole _role = _roles.contains(UserRole.organizer)
      ? UserRole.organizer
      : _roles.first;

  /// Department read from a roll-number email (field locked).
  Department? _rollDepartment;
  StaffScope? _scope;
  String _password = UserAdminLogic.tempPassword();
  String? _emailError;
  SubmitState _submit = SubmitState.idle;
  UserModel? _created;

  @override
  void initState() {
    super.initState();
    _email.addListener(() {
      final d = RollNumberParser.fromEmail(_email.text)?.program?.department;
      if (_emailError != null || d != _rollDepartment) {
        setState(() {
          _emailError = null;
          _rollDepartment = d;
        });
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _department.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    context.unfocus();
    if (!(_form.currentState?.validate() ?? false)) {
      HapticFeedback.mediumImpact();
      return;
    }
    setState(() => _submit = SubmitState.loading);
    try {
      final user = await widget.onCreate(
        NewStaffAccount(
          name: _name.text.trim().replaceAll(RegExp(r'\s+'), ' '),
          email: _email.text,
          phone: AuthValidators.toE164(_phone.text),
          role: _role,
          password: _password,
          department: _department.text,
          scope: _role == UserRole.admin ? _scope : null,
        ),
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _submit = SubmitState.success);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (mounted) setState(() => _created = user);
    } catch (e, st) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final err = ErrorMapper.map(e, st);
      setState(() => _submit = SubmitState.idle);
      if (err.code == 'email-already-in-use' || err.code == 'roll-taken') {
        setState(
          () => _emailError =
              'Already registered — find them in Users and change '
              'their role instead',
        );
        _form.currentState?.validate();
      } else {
        context.showToast(err.message, type: ToastType.error);
      }
    }
  }

  /// Admin role: department / faculty they will approve for.
  Future<void> _pickScope() async {
    context.unfocus();
    final name = _name.text.trim();
    final s = await showScopePicker(
      context,
      adminName: name.isEmpty ? 'This admin' : name,
      wide: widget.wide,
      initial: _scope,
    );
    if (s == null || !mounted) return;
    HapticFeedback.lightImpact();
    setState(() => _scope = s);
    final d = IubDirectory.department(s.departmentCode);
    if (d != null && _department.text.trim().isEmpty) _department.text = d.name;
  }

  /// What the chosen role means for approvals.
  Widget _roleNote(bool busy) {
    final scope = _scope;
    final Widget? note = switch (_role) {
      UserRole.organizer => const InfoBanner(
        title: 'Managed by you',
        message: 'Events they submit come to you for approval.',
        icon: Icons.verified_user_outlined,
      ),
      UserRole.admin => InfoBanner(
        type: scope == null ? BannerType.info : BannerType.success,
        title: scope?.adminTitle ?? 'Approval scope not set',
        message: scope == null
            ? 'Optional — you can also set it later in Admin Scopes. '
                  'Without a scope they cannot create organizers.'
            : 'They approve events of the organizers they create.',
        icon: Icons.account_tree_outlined,
        actionLabel: scope == null ? 'Set approval scope' : 'Change scope',
        onAction: busy ? null : _pickScope,
      ),
      UserRole.superAdmin => const InfoBanner(
        type: BannerType.warning,
        title: 'Full access',
        message:
            'A Super Admin can never be demoted or deactivated — by anyone.',
        icon: Icons.shield_outlined,
      ),
      _ => null,
    };
    return AnimatedSize(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.emphasized,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.fast),
        child: note == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                key: ValueKey('$_role${scope?.code}'),
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: note,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween(begin: 0.96, end: 1.0).animate(a),
          child: child,
        ),
      ),
      child: switch (_created) {
        final u? => _CredentialsView(
          key: const ValueKey('done'),
          user: u,
          password: _password,
        ),
        null => _fields(context),
      },
    );
  }

  Widget _fields(BuildContext context) {
    final busy = _submit != SubmitState.idle;
    final name = AppTextField(
      controller: _name,
      label: 'Full Name',
      hint: 'e.g. Dr. Sana Ahmed',
      prefixIcon: Icons.person_outline_rounded,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      validator: AuthValidators.fullName,
      isRequired: true,
    );
    final rollOnly = UserAdminLogic.needsRollEmail(_role, widget.actor);
    final email = AppTextField(
      controller: _email,
      label: rollOnly ? 'Student email' : 'Email',
      hint: rollOnly ? 's23binft1m01017@iub.edu.pk' : 'name@gmail.com',
      helperText: rollOnly ? 'Their IUB roll-number email' : null,
      prefixIcon: Icons.mail_outline_rounded,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      validator: (v) =>
          _emailError ??
          UserAdminLogic.staffEmailError(v, role: _role, actor: widget.actor),
      isRequired: true,
    );
    final phone = AppTextField(
      controller: _phone,
      label: 'Phone',
      hint: '3XX XXXXXXX',
      prefixIcon: Icons.phone_outlined,
      keyboardType: TextInputType.phone,
      textInputAction: TextInputAction.done,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
        LengthLimitingTextInputFormatter(12),
      ],
      validator: AuthValidators.mobile,
      isRequired: true,
    );
    final department = switch (_rollDepartment) {
      final d? => AppTextField(
        key: ValueKey(d.code),
        initialValue: d.name,
        label: 'Department',
        prefixIcon: Icons.apartment_rounded,
        helperText: 'From the roll number',
        locked: true,
      ),
      null => AppTextField(
        controller: _department,
        label: 'Department (optional)',
        hint: 'Type or pick one',
        prefixIcon: Icons.apartment_rounded,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        maxLength: 60,
        showCounter: false,
        enabled: !busy,
        suffix: PopupMenuButton<Department>(
          tooltip: 'Pick a department',
          icon: const Icon(Icons.arrow_drop_down_rounded),
          enabled: !busy,
          onSelected: (d) => _department.text = d.name,
          itemBuilder: (_) => [
            for (final d in IubDirectory.departments)
              PopupMenuItem(value: d, child: Text(d.name)),
          ],
        ),
      ),
    };

    Widget pair(Widget a, Widget b) => widget.wide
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

    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'ROLE',
            style: AppTextStyles.micro.copyWith(
              color: context.palette.textHint,
              letterSpacing: 1,
            ),
          ),
          AppSpacing.v8,
          _RolePicker(
            roles: _roles,
            selected: _role,
            onChanged: busy ? null : (r) => setState(() => _role = r),
          ).staggered(0),
          _roleNote(busy),
          AppSpacing.v20,
          pair(name, email).staggered(1),
          AppSpacing.v16,
          pair(phone, department).staggered(2),
          AppSpacing.v20,
          _PasswordBox(
            password: _password,
            onRegenerate: busy
                ? null
                : () =>
                      setState(() => _password = UserAdminLogic.tempPassword()),
          ).staggered(3),
          AppSpacing.v20,
          Row(
            children: [
              if (widget.wide) ...[
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.outline,
                  fullWidth: false,
                  onPressed: busy ? null : () => Navigator.pop(context),
                ),
                const Spacer(),
              ],
              Expanded(
                flex: widget.wide ? 0 : 1,
                child: SizedBox(
                  width: widget.wide ? 240 : null,
                  child: MorphSubmitButton(
                    label: 'Create Account',
                    icon: Icons.person_add_alt_1_rounded,
                    state: _submit,
                    onPressed: busy ? null : _save,
                  ),
                ),
              ),
            ],
          ),
          if (!widget.wide) ...[
            AppSpacing.v8,
            Center(
              child: TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: AppColors.primary.withValues(alpha: 0.12),
      borderRadius: AppRadius.brMd,
    ),
    child: Icon(icon, color: AppColors.primary),
  );
}

/// Role cards. ✨ Selected card lifts and fills with the role colour.
class _RolePicker extends StatelessWidget {
  const _RolePicker({
    required this.roles,
    required this.selected,
    required this.onChanged,
  });

  final List<UserRole> roles;
  final UserRole selected;
  final ValueChanged<UserRole>? onChanged;

  static IconData iconOf(UserRole r) => switch (r) {
    UserRole.admin => Icons.admin_panel_settings_rounded,
    UserRole.organizer => Icons.event_note_rounded,
    UserRole.volunteer => Icons.qr_code_scanner_rounded,
    _ => Icons.person_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        for (final (i, r) in roles.indexed) ...[
          if (i > 0) AppSpacing.h8,
          Expanded(
            child: Builder(
              builder: (context) {
                final on = r == selected;
                final color = RoleBadge.colorFor(r.value);
                return Semantics(
                  selected: on,
                  button: true,
                  child: InkWell(
                    borderRadius: AppRadius.brMd,
                    onTap: onChanged == null ? null : () => onChanged!(r),
                    child: AnimatedContainer(
                      duration: AppMotion.of(context, AppMotion.normal),
                      curve: AppMotion.emphasized,
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md,
                        horizontal: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: on ? color.withValues(alpha: 0.12) : p.surface,
                        borderRadius: AppRadius.brMd,
                        border: Border.all(
                          color: on ? color : p.border,
                          width: on ? 1.6 : 1,
                        ),
                        boxShadow: on
                            ? [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.18),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ]
                            : null,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedScale(
                            scale: on ? 1.12 : 1,
                            duration: AppMotion.of(context, AppMotion.normal),
                            curve: Curves.easeOutBack,
                            child: Icon(
                              iconOf(r),
                              color: on ? color : p.textSecondary,
                            ),
                          ),
                          AppSpacing.v4,
                          FittedBox(
                            child: Text(
                              r.label,
                              style: AppTextStyles.caption.copyWith(
                                fontWeight: FontWeight.w700,
                                color: on ? color : p.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Temporary password with regenerate + copy.
class _PasswordBox extends StatelessWidget {
  const _PasswordBox({required this.password, required this.onRegenerate});
  final String password;
  final VoidCallback? onRegenerate;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: p.primarySoft.withValues(alpha: context.isDark ? 0.5 : 0.7),
        borderRadius: AppRadius.brLg,
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          const Icon(Icons.key_rounded, color: AppColors.primary),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Temporary password',
                  style: AppTextStyles.micro.copyWith(color: p.textSecondary),
                ),
                AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.fast),
                  layoutBuilder: (c, prev) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...prev, ?c],
                  ),
                  child: SelectableText(
                    password,
                    key: ValueKey(password),
                    style: AppTextStyles.h3.copyWith(
                      fontFamily: 'monospace',
                      letterSpacing: 1.2,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'New password',
            onPressed: onRegenerate,
            icon: const Icon(Icons.autorenew_rounded),
          ),
          IconButton(
            tooltip: 'Copy',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: password));
              context.showToast('Password copied', type: ToastType.success);
            },
            icon: const Icon(Icons.copy_rounded),
          ),
        ],
      ),
    );
  }
}

/// ✨ Success: check pops in, credentials card slides up.
class _CredentialsView extends StatelessWidget {
  const _CredentialsView({
    super.key,
    required this.user,
    required this.password,
  });

  final UserModel user;
  final String password;

  String get _text => UserAdminLogic.credentialsText(
    name: user.name,
    email: user.email,
    password: password,
    role: user.role,
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget check = Container(
      width: 72,
      height: 72,
      decoration: const BoxDecoration(
        color: AppColors.success,
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.check_rounded, color: Colors.white, size: 40),
    );
    if (!AppMotion.reduced(context)) {
      check = check.animate().scale(curve: Curves.elasticOut, duration: 800.ms);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(child: check),
        AppSpacing.v12,
        Text(
          '${user.role.label} account created',
          textAlign: TextAlign.center,
          style: AppTextStyles.h3.copyWith(color: p.textPrimary),
        ),
        AppSpacing.v4,
        Text(
          'Share these details privately. The password is shown only now.',
          textAlign: TextAlign.center,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v16,
        AppCard(
          child: Column(
            children: [
              KeyValueRow(label: 'Name', value: user.name),
              KeyValueRow(label: 'Email', value: user.email),
              KeyValueRow(label: 'Role', value: user.role.label),
              if (user.scopeLevel != null)
                KeyValueRow(
                  label: 'Scope',
                  value: ScopeLogic.eventScopeOf(user).name,
                ),
              KeyValueRow(label: 'Password', value: password),
            ],
          ),
        ).animate().fadeIn(delay: 150.ms).slideY(begin: 0.15),
        AppSpacing.v16,
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Copy',
                icon: Icons.copy_rounded,
                variant: AppButtonVariant.outline,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _text));
                  context.showToast('Details copied', type: ToastType.success);
                },
              ),
            ),
            AppSpacing.h12,
            Expanded(
              child: AppButton(
                label: 'Share',
                icon: Icons.share_rounded,
                onPressed: () => SharePlus.instance.share(
                  ShareParams(text: _text, subject: 'UniEvent 360 account'),
                ),
              ),
            ),
          ],
        ),
        AppSpacing.v8,
        Center(
          child: TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../logic/user_admin_logic.dart';

/// What the Admin confirmed.
typedef ActionChoice = ({UserRole? role, String reason});

/// Confirm dialog for every user action (single or bulk).
/// Change role → role picker; Deactivate → reason required.
/// [details] shows under the message (e.g. a demoted organizer's
/// upcoming events). Returns null when cancelled.
Future<ActionChoice?> showUserActionDialog(
  BuildContext context, {
  required UserAction action,
  required int count,
  List<UserRole> roles = const [],
  int skipped = 0,
  Widget? details,
}) => showDialog<ActionChoice>(
  context: context,
  builder: (_) => _ActionDialog(
    action: action,
    count: count,
    roles: roles,
    skipped: skipped,
    details: details,
  ),
);

class _ActionDialog extends StatefulWidget {
  const _ActionDialog({
    required this.action,
    required this.count,
    required this.roles,
    required this.skipped,
    this.details,
  });

  final UserAction action;
  final int count;
  final List<UserRole> roles;
  final int skipped;
  final Widget? details;

  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  final _reason = TextEditingController();
  late UserRole? _role = widget.roles.isEmpty ? null : widget.roles.first;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Color get _color => switch (widget.action) {
    UserAction.deactivate => AppColors.error,
    UserAction.reactivate => AppColors.success,
    UserAction.promoteAdmin || UserAction.demote => AppColors.warning,
    UserAction.makeOrganizer || UserAction.changeRole => AppColors.primary,
  };

  IconData get _icon => switch (widget.action) {
    UserAction.deactivate => Icons.block_rounded,
    UserAction.reactivate => Icons.restart_alt_rounded,
    UserAction.promoteAdmin => Icons.warning_amber_rounded,
    UserAction.makeOrganizer => Icons.workspace_premium_rounded,
    UserAction.demote => Icons.person_remove_alt_1_rounded,
    UserAction.changeRole => Icons.swap_horiz_rounded,
  };

  String get _title => switch (widget.action) {
    UserAction.promoteAdmin => 'Promote to Admin',
    UserAction.makeOrganizer => 'Make Organizer',
    UserAction.demote => 'Demote to Student',
    UserAction.changeRole => 'Change Role',
    UserAction.deactivate => 'Deactivate Account',
    UserAction.reactivate => 'Reactivate Account',
  };

  String get _confirmLabel => switch (widget.action) {
    UserAction.promoteAdmin => 'Confirm Promotion',
    UserAction.makeOrganizer => 'Make Organizer',
    UserAction.demote => 'Demote',
    UserAction.changeRole => 'Change Role',
    UserAction.deactivate => 'Deactivate',
    UserAction.reactivate => 'Reactivate',
  };

  void _confirm() {
    final err = UserAdminLogic.reasonError(widget.action, _reason.text);
    if (err != null) {
      HapticFeedback.mediumImpact();
      setState(() => _error = err);
      return;
    }
    Navigator.pop<ActionChoice>(context, (
      role: _role,
      reason: _reason.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final requireReason = widget.action == UserAction.deactivate;
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.brXl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _title,
                      style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              AppSpacing.v8,
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: _color.withValues(alpha: 0.1),
                  borderRadius: AppRadius.brLg,
                  border: Border.all(color: _color.withValues(alpha: 0.25)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(_icon, color: _color).animate().scale(
                      curve: Curves.elasticOut,
                      duration: 700.ms,
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: Text(
                        UserAdminLogic.confirmMessage(
                          widget.action,
                          widget.count,
                          role: _role,
                        ),
                        style: AppTextStyles.body.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.details case final d?) ...[AppSpacing.v12, d],
              if (widget.skipped > 0) ...[
                AppSpacing.v12,
                InfoBanner(
                  type: BannerType.info,
                  message:
                      '${UserAdminLogic.countLabel(widget.skipped)} will be '
                      'skipped (not allowed for your role or already done).',
                ),
              ],
              if (widget.action == UserAction.changeRole) ...[
                AppSpacing.v16,
                Text(
                  'NEW ROLE',
                  style: AppTextStyles.micro.copyWith(
                    color: p.textHint,
                    letterSpacing: 1,
                  ),
                ),
                AppSpacing.v8,
                ChipGroup<UserRole>(
                  options: widget.roles,
                  selected: {?_role},
                  allowEmpty: false,
                  labelOf: (r) => r.label,
                  onChanged: (s) => setState(() => _role = s.firstOrNull),
                ),
              ],
              AppSpacing.v16,
              AppTextField(
                controller: _reason,
                label: requireReason ? 'Reason' : 'Reason (optional)',
                hint: requireReason
                    ? 'Shown to the user and saved in the audit log'
                    : 'Saved in the audit log',
                maxLines: 3,
                minLines: 2,
                maxLength: UserAdminLogic.reasonMax,
                isRequired: requireReason,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.fast),
                child: _error == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          _error!,
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ),
              ),
              AppSpacing.v16,
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.outline,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: AppButton(
                      label: _confirmLabel,
                      variant: widget.action == UserAction.deactivate
                          ? AppButtonVariant.danger
                          : AppButtonVariant.primary,
                      onPressed: _confirm,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

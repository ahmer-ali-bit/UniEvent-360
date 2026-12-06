import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../logic/user_admin_logic.dart';

typedef UserActionCallback = void Function(UserModel user, UserAction action);

/// Role / Status / Date chip rows (design: "Role: All Student …").
class UserFilterBar extends StatelessWidget {
  const UserFilterBar({
    super.key,
    required this.filter,
    required this.onRole,
    required this.onStatus,
    required this.onThisMonth,
    this.compact = false,
  });

  final UserFilter filter;
  final ValueChanged<UserRole?> onRole;
  final ValueChanged<UserStatusFilter> onStatus;
  final ValueChanged<bool> onThisMonth;

  /// Phone: rows scroll sideways.
  final bool compact;

  static const _roles = [
    UserRole.student,
    UserRole.volunteer,
    UserRole.organizer,
    UserRole.admin,
    UserRole.superAdmin,
  ];

  Widget _row(BuildContext context, String label, List<Widget> chips) {
    final p = context.palette;
    final list = [
      for (final (i, c) in chips.indexed) ...[if (i > 0) AppSpacing.h8, c],
    ];
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            label,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
        Expanded(
          child: compact
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: list),
                )
              : Wrap(spacing: AppSpacing.sm, runSpacing: 6, children: chips),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _row(context, 'Role:', [
          SelectableChip(
            label: 'All',
            selected: filter.role == null,
            onSelected: (_) => onRole(null),
          ),
          for (final r in _roles)
            SelectableChip(
              label: r.label,
              selected: filter.role == r,
              onSelected: (_) => onRole(filter.role == r ? null : r),
            ),
        ]),
        AppSpacing.v8,
        _row(context, 'Status:', [
          for (final s in UserStatusFilter.values)
            SelectableChip(
              label: s.label,
              selected: filter.status == s,
              onSelected: (_) => onStatus(s),
            ),
        ]),
        AppSpacing.v8,
        _row(context, 'Date:', [
          SelectableChip(
            label: 'This Month',
            selected: filter.thisMonth,
            onSelected: (_) => onThisMonth(true),
          ),
          SelectableChip(
            label: 'All Time',
            selected: !filter.thisMonth,
            onSelected: (_) => onThisMonth(false),
          ),
        ]),
      ],
    );
  }
}

/// "2,847 total users · +128 new this month" + Export.
class UsersTotalCard extends StatelessWidget {
  const UsersTotalCard({
    super.key,
    required this.total,
    required this.newThisMonth,
    required this.filtered,
    required this.onExport,
    this.exporting = false,
  });

  final int? total;
  final int? newThisMonth;

  /// A filter / search is active → "matching" wording.
  final bool filtered;
  final VoidCallback? onExport;
  final bool exporting;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: AppRadius.brMd,
            ),
            child: const Icon(Icons.groups_rounded, color: AppColors.primary),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (total == null)
                      const Flexible(child: SkeletonBox(width: 48, height: 20))
                    else
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedCount(
                            value: total!,
                            style: AppTextStyles.h2.copyWith(
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    AppSpacing.h4,
                    Flexible(
                      child: Text(
                        filtered ? 'matching users' : 'total users',
                        style: AppTextStyles.body.copyWith(
                          color: p.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (newThisMonth != null)
                  Text(
                    '+${Formatters.number(newThisMonth!)} new this month',
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.success,
                    ),
                  ),
              ],
            ),
          ),
          Tooltip(
            message: 'Download a CSV (max ${UserAdminLogic.exportMax})',
            child: TextButton.icon(
              onPressed: exporting ? null : onExport,
              icon: exporting
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.file_download_outlined, size: 20),
              label: Text(context.screenWidth < 430 ? 'Export' : 'Export List'),
            ),
          ),
        ],
      ),
    );
  }
}

/// ✨ Slides down when users are selected.
class BulkActionBar extends StatelessWidget {
  const BulkActionBar({
    super.key,
    required this.count,
    required this.allSelected,
    required this.onToggleAll,
    required this.onAction,
    required this.onExport,
    required this.onClear,
    required this.canPromote,
  });

  final int count;
  final bool allSelected;
  final VoidCallback onToggleAll;
  final ValueChanged<UserAction> onAction;
  final VoidCallback onExport;
  final VoidCallback onClear;
  final bool canPromote;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final narrow = context.screenWidth < 600;
    final actions = [
      if (canPromote && !narrow)
        (
          UserAction.promoteAdmin,
          Icons.arrow_upward_rounded,
          AppColors.primary,
        ),
      (
        UserAction.makeOrganizer,
        Icons.workspace_premium_rounded,
        AppColors.primary,
      ),
      (UserAction.changeRole, Icons.swap_horiz_rounded, AppColors.info),
      (UserAction.deactivate, Icons.block_rounded, AppColors.error),
      (UserAction.reactivate, Icons.restart_alt_rounded, AppColors.success),
    ];
    final List<Widget> tools;
    if (narrow) {
      // Phone: Export + one ⋮ menu so the count never gets cut.
      tools = [
        IconButton(
          tooltip: 'Export',
          onPressed: onExport,
          icon: Icon(Icons.file_download_outlined, color: p.textSecondary),
        ),
        PopupMenuButton<UserAction>(
          tooltip: 'Bulk actions',
          icon: const Icon(Icons.more_vert_rounded, color: AppColors.primary),
          position: PopupMenuPosition.under,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.brMd),
          onSelected: onAction,
          itemBuilder: (_) => [
            for (final (a, icon, color) in actions)
              PopupMenuItem(
                value: a,
                child: _MenuRow(icon, a.label, color: color),
              ),
          ],
        ),
      ];
    } else {
      tools = [
        for (final (a, icon, color) in actions)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: OutlinedButton.icon(
              onPressed: () => onAction(a),
              icon: Icon(icon, size: 18, color: color),
              label: Text(a.label, style: TextStyle(color: color)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: color.withValues(alpha: 0.4)),
                backgroundColor: color.withValues(alpha: 0.06),
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: onExport,
          icon: Icon(
            Icons.file_download_outlined,
            size: 18,
            color: p.textSecondary,
          ),
          label: Text('Export', style: TextStyle(color: p.textSecondary)),
        ),
      ];
    }
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: p.primarySoft.withValues(alpha: context.isDark ? 0.5 : 0.8),
        borderRadius: AppRadius.brLg,
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Checkbox(value: allSelected, onChanged: (_) => onToggleAll()),
          Expanded(
            child: Text(
              '$count selected',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (narrow)
            ...tools
          else
            Flexible(
              flex: 4,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: tools),
              ),
            ),
          IconButton(
            tooltip: 'Clear selection',
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}

/// ⋮ menu of one user — only the actions the actor may do.
class UserActionsMenu extends StatelessWidget {
  const UserActionsMenu({
    super.key,
    required this.user,
    required this.actor,
    required this.onAction,
    required this.onActivity,
  });

  final UserModel user;
  final UserModel actor;
  final UserActionCallback onAction;
  final VoidCallback onActivity;

  @override
  Widget build(BuildContext context) {
    bool can(UserAction a) => UserAdminLogic.allowed(actor, user, a);
    final roles = UserAdminLogic.rolesFor(actor, user);
    return PopupMenuButton<Object>(
      tooltip: 'Actions',
      icon: const Icon(Icons.more_vert_rounded),
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.brMd),
      onSelected: (v) {
        HapticFeedback.selectionClick();
        if (v is UserAction) {
          onAction(user, v);
        } else {
          onActivity();
        }
      },
      itemBuilder: (_) => [
        if (UserAdminLogic.ownerLock(actor, user) case final lock?)
          PopupMenuItem(
            enabled: false,
            child: _MenuRow(Icons.lock_outline_rounded, lock),
          ),
        if (can(UserAction.promoteAdmin))
          const PopupMenuItem(
            value: UserAction.promoteAdmin,
            child: _MenuRow(Icons.arrow_upward_rounded, 'Promote to Admin'),
          ),
        if (can(UserAction.makeOrganizer))
          const PopupMenuItem(
            value: UserAction.makeOrganizer,
            child: _MenuRow(Icons.workspace_premium_rounded, 'Make Organizer'),
          ),
        if (can(UserAction.demote))
          const PopupMenuItem(
            value: UserAction.demote,
            child: _MenuRow(
              Icons.person_remove_alt_1_rounded,
              'Demote to Student',
              color: AppColors.warning,
            ),
          ),
        if (roles.isNotEmpty)
          const PopupMenuItem(
            value: UserAction.changeRole,
            child: _MenuRow(Icons.swap_horiz_rounded, 'Change role…'),
          ),
        if (can(UserAction.deactivate))
          const PopupMenuItem(
            value: UserAction.deactivate,
            child: _MenuRow(
              Icons.block_rounded,
              'Deactivate',
              color: AppColors.error,
            ),
          ),
        if (can(UserAction.reactivate))
          const PopupMenuItem(
            value: UserAction.reactivate,
            child: _MenuRow(
              Icons.restart_alt_rounded,
              'Reactivate',
              color: AppColors.success,
            ),
          ),
        const PopupMenuItem(
          value: 'activity',
          child: _MenuRow(Icons.visibility_outlined, 'View activity'),
        ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label, {this.color});
  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.textPrimary;
    return Row(
      children: [
        Icon(icon, size: 20, color: c),
        AppSpacing.h12,
        Flexible(
          child: Text(
            label,
            style: AppTextStyles.body.copyWith(color: c),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// "● Active" / "● Deactivated".
class UserStatusDot extends StatelessWidget {
  const UserStatusDot({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.success : AppColors.error;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.normal),
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          active ? 'Active' : 'Deactivated',
          style: AppTextStyles.micro.copyWith(color: color),
        ),
      ],
    );
  }
}

String _rollLine(UserModel u) => u.rollNumber ?? 'Staff account';

String _deptLine(UserModel u) => u.departmentName ?? '—';

/// Phone row: checkbox · avatar · name/email · roll/dept · role · ⋮.
/// ✨ Selected rows tint indigo; role badge cross-fades on change.
class UserTile extends StatelessWidget {
  const UserTile({
    super.key,
    required this.user,
    required this.actor,
    required this.selected,
    required this.selectable,
    required this.onToggle,
    required this.onAction,
    required this.onActivity,
  });

  final UserModel user;
  final UserModel actor;
  final bool selected;
  final bool selectable;
  final VoidCallback onToggle;
  final UserActionCallback onAction;
  final VoidCallback onActivity;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.normal),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      decoration: BoxDecoration(
        color: selected
            ? p.primarySoft.withValues(alpha: context.isDark ? 0.5 : 0.7)
            : p.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.35)
              : p.border.withValues(alpha: 0.7),
        ),
      ),
      child: InkWell(
        borderRadius: AppRadius.brLg,
        onTap: onActivity,
        onLongPress: selectable ? onToggle : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            0,
            AppSpacing.sm,
            0,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: selectable ? (_) => onToggle() : null,
              ),
              AppAvatar(imageUrl: user.photoUrl, name: user.name, size: 42),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      user.email,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    AppSpacing.v4,
                    Text(
                      '${_rollLine(user)} · ${_deptLine(user)}',
                      style: AppTextStyles.micro.copyWith(color: p.textHint),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              AppSpacing.h8,
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AnimatedSwitcher(
                    duration: AppMotion.of(context, AppMotion.normal),
                    child: RoleBadge(
                      key: ValueKey(user.role),
                      role: user.role.value,
                      dense: true,
                    ),
                  ),
                  AppSpacing.v4,
                  UserStatusDot(active: user.isActive),
                ],
              ),
              UserActionsMenu(
                user: user,
                actor: actor,
                onAction: onAction,
                onActivity: onActivity,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Web table (design columns). ✨ Row hover tint, selected rows indigo,
/// the row whose activity is open gets an indigo side bar.
class UserTable extends StatelessWidget {
  const UserTable({
    super.key,
    required this.users,
    required this.actor,
    required this.isSelected,
    required this.canSelect,
    required this.onToggle,
    required this.allSelected,
    required this.onToggleAll,
    required this.onAction,
    required this.onActivity,
    this.openUid,
    this.compact = false,
  });

  final List<UserModel> users;
  final UserModel actor;
  final bool Function(String uid) isSelected;
  final bool Function(UserModel u) canSelect;
  final ValueChanged<UserModel> onToggle;
  final bool allSelected;
  final VoidCallback onToggleAll;
  final UserActionCallback onAction;
  final ValueChanged<UserModel> onActivity;
  final String? openUid;

  /// Side panel open → hide the "Registered" column.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final head = AppTextStyles.caption.copyWith(
      color: p.textSecondary,
      fontWeight: FontWeight.w600,
    );
    return Column(
      children: [
        Container(
          height: 44,
          padding: const EdgeInsets.only(right: AppSpacing.sm),
          decoration: BoxDecoration(
            color: p.surfaceVariant.withValues(alpha: 0.6),
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                child: Checkbox(
                  value: allSelected,
                  onChanged: users.any(canSelect) ? (_) => onToggleAll() : null,
                ),
              ),
              Expanded(flex: 5, child: Text('User', style: head)),
              Expanded(flex: 4, child: Text('Roll No. & Dept', style: head)),
              Expanded(flex: 3, child: Text('Role & Status', style: head)),
              if (!compact)
                Expanded(flex: 2, child: Text('Registered', style: head)),
              SizedBox(width: 48, child: Text('', style: head)),
            ],
          ),
        ),
        for (final (i, u) in users.indexed)
          _TableRow(
            key: ValueKey(u.uid),
            user: u,
            actor: actor,
            selected: isSelected(u.uid),
            selectable: canSelect(u),
            open: u.uid == openUid,
            compact: compact,
            onToggle: () => onToggle(u),
            onAction: onAction,
            onActivity: () => onActivity(u),
          ).staggered(i % UserAdminLogic.pageSize),
      ],
    );
  }
}

class _TableRow extends StatefulWidget {
  const _TableRow({
    super.key,
    required this.user,
    required this.actor,
    required this.selected,
    required this.selectable,
    required this.open,
    required this.compact,
    required this.onToggle,
    required this.onAction,
    required this.onActivity,
  });

  final UserModel user;
  final UserModel actor;
  final bool selected;
  final bool selectable;
  final bool open;
  final bool compact;
  final VoidCallback onToggle;
  final UserActionCallback onAction;
  final VoidCallback onActivity;

  @override
  State<_TableRow> createState() => _TableRowState();
}

class _TableRowState extends State<_TableRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final u = widget.user;
    final bg = widget.selected || widget.open
        ? p.primarySoft.withValues(alpha: context.isDark ? 0.45 : 0.6)
        : _hover
        ? p.surfaceVariant.withValues(alpha: 0.6)
        : p.surface;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onActivity,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          padding: const EdgeInsets.only(right: AppSpacing.sm),
          constraints: const BoxConstraints(minHeight: 64),
          decoration: BoxDecoration(
            color: bg,
            border: Border(
              left: BorderSide(
                color: widget.open ? AppColors.primary : Colors.transparent,
                width: 3,
              ),
              bottom: BorderSide(color: p.border.withValues(alpha: 0.6)),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 45,
                child: Checkbox(
                  value: widget.selected,
                  onChanged: widget.selectable
                      ? (_) => widget.onToggle()
                      : null,
                ),
              ),
              Expanded(
                flex: 5,
                child: Row(
                  children: [
                    AppAvatar(imageUrl: u.photoUrl, name: u.name, size: 38),
                    AppSpacing.h12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            u.name,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            u.email,
                            style: AppTextStyles.caption.copyWith(
                              color: p.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _rollLine(u),
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: p.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        _deptLine(u),
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: AppMotion.of(context, AppMotion.normal),
                      child: RoleBadge(
                        key: ValueKey(u.role),
                        role: u.role.value,
                        dense: true,
                      ),
                    ),
                    AppSpacing.v4,
                    UserStatusDot(active: u.isActive),
                  ],
                ),
              ),
              if (!widget.compact)
                Expanded(
                  flex: 2,
                  child: Text(
                    u.createdAt == null
                        ? 'Just now'
                        : Formatters.date(u.createdAt!),
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ),
              SizedBox(
                width: 48,
                child: UserActionsMenu(
                  user: u,
                  actor: widget.actor,
                  onAction: widget.onAction,
                  onActivity: widget.onActivity,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../data/repositories/admin_user_repository.dart';
import '../../../data/repositories/organizer_repository.dart';
import '../../../providers/admin_scopes_provider.dart';
import '../../../providers/auth_provider.dart';
import '../logic/scope_logic.dart';
import '../widgets/scope_picker.dart';

/// Super Admin — Admin Scopes (`/x/admin-scopes`): which department or
/// faculty each Admin approves events for. Phone → cards, web → KPI row
/// + card grid.
class AdminScopesScreen extends StatelessWidget {
  const AdminScopesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => AdminScopesProvider(
        auth: c.read<AuthProvider>(),
        users: c.read<AdminUserRepository?>(),
        organizers: c.read<OrganizerRepository?>(),
      )..load(),
      child: const _ScopesView(),
    );
  }
}

class _ScopesView extends StatelessWidget {
  const _ScopesView();

  Future<void> _edit(BuildContext context, UserModel admin, bool wide) async {
    final s = context.read<AdminScopesProvider>();
    final scope = await showScopePicker(
      context,
      adminName: admin.name,
      wide: wide,
      initial: ScopeLogic.adminScope(admin),
    );
    if (scope == null || !context.mounted) return;
    try {
      await s.setScope(admin, scope);
      if (!context.mounted) return;
      HapticFeedback.lightImpact();
      context.showToast(
        '${admin.firstName} → ${scope.name}',
        type: ToastType.success,
      );
    } on AppException catch (e) {
      if (context.mounted) {
        context.showToast(e.message, type: ToastType.error);
      }
    }
  }

  List<Widget> _kpis(AdminScopesProvider s, {required bool compact}) => [
    StatCard(
      label: 'Admins',
      value: s.admins.length,
      icon: Icons.admin_panel_settings_rounded,
      compact: compact,
    ),
    StatCard(
      label: 'Department',
      value: s.countOf(ScopeFilter.department),
      icon: Icons.apartment_rounded,
      color: AppColors.info,
      compact: compact,
    ),
    StatCard(
      label: 'Faculty',
      value: s.countOf(ScopeFilter.faculty),
      icon: Icons.account_balance_rounded,
      color: AppColors.success,
      compact: compact,
    ),
    StatCard(
      label: 'Not set',
      value: s.countOf(ScopeFilter.notSet),
      icon: Icons.report_problem_rounded,
      color: AppColors.warning,
      compact: compact,
    ),
  ];

  Widget _filters(AdminScopesProvider s) => ChipGroup<ScopeFilter>(
    options: ScopeFilter.values,
    selected: {s.filter},
    allowEmpty: false,
    labelOf: (f) => '${f.label} (${s.countOf(f)})',
    onChanged: (v) => s.setFilter(v.first),
  );

  Widget _search(AdminScopesProvider s) =>
      AppSearchBar(hint: 'Search admins by name or email', onChanged: s.search);

  /// Preview / loading / error / empty, or null when there are cards.
  Widget? _state(AdminScopesProvider s) {
    final err = s.error;
    if (!s.isAvailable) {
      return const EmptyState(
        icon: Icons.lock_person_outlined,
        title: 'Not available in preview',
        message: 'Sign in with a real Super Admin account.',
      );
    }
    if (!s.loaded) return const ShimmerList(itemCount: 4, shrinkWrap: true);
    if (err != null && s.admins.isEmpty) {
      return ErrorState(message: err.message, onRetry: s.load);
    }
    if (s.admins.isEmpty) {
      return const EmptyState(
        icon: Icons.admin_panel_settings_outlined,
        title: 'No admins yet',
        message: 'Create an Admin from Users, then set its scope here.',
      );
    }
    if (s.visible.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No match',
        message: 'Try another filter or search.',
      );
    }
    return null;
  }

  Widget _phone(BuildContext context, AdminScopesProvider s) {
    final state = _state(s);
    return RefreshIndicator(
      onRefresh: s.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.huge,
        ),
        children: [
          const CleanHeader(
            main: 'Admin',
            soft: 'Scopes',
            subtitle: 'Who approves which organizer’s events',
          ),
          AppSpacing.v20,
          if (s.isAvailable && s.loaded) ...[
            LayoutBuilder(
              builder: (context, c) {
                final w = (c.maxWidth - AppSpacing.md) / 2;
                return Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final (i, k) in _kpis(s, compact: true).indexed)
                      SizedBox(width: w, child: k.staggered(i)),
                  ],
                );
              },
            ),
            AppSpacing.v16,
            _search(s),
            AppSpacing.v12,
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: _filters(s),
            ),
            AppSpacing.v16,
          ],
          state ??
              Column(
                children: [
                  for (final (i, a) in s.visible.indexed)
                    Padding(
                      key: ValueKey(a.uid),
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: _AdminScopeCard(
                        admin: a,
                        organizers: s.managedBy(a.uid),
                        busy: s.busy,
                        onEdit: () => _edit(context, a, false),
                      ).staggered(i),
                    ),
                ],
              ),
        ],
      ),
    );
  }

  Widget _web(BuildContext context, AdminScopesProvider s) {
    final p = context.palette;
    final state = _state(s);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Admin scopes',
                    style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                  ),
                  AppSpacing.v4,
                  Text(
                    'Each Admin approves the events of the organizers it '
                    'creates — department or faculty level.',
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (s.isAvailable)
              IconButton(
                tooltip: 'Refresh',
                onPressed: s.load,
                icon: const Icon(Icons.refresh_rounded),
              ),
          ],
        ),
        AppSpacing.v20,
        if (s.isAvailable && s.loaded) ...[
          Row(
            children: [
              for (final (i, k) in _kpis(s, compact: false).indexed) ...[
                if (i > 0) AppSpacing.h16,
                Expanded(child: k.staggered(i)),
              ],
            ],
          ),
          AppSpacing.v20,
          Row(
            children: [
              SizedBox(width: 360, child: _search(s)),
              AppSpacing.h16,
              Expanded(child: _filters(s)),
            ],
          ),
          AppSpacing.v20,
        ],
        state ??
            LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth >= 1200 ? 3 : 2;
                final w = (c.maxWidth - AppSpacing.lg * (cols - 1)) / cols;
                return Wrap(
                  spacing: AppSpacing.lg,
                  runSpacing: AppSpacing.lg,
                  children: [
                    for (final (i, a) in s.visible.indexed)
                      SizedBox(
                        key: ValueKey(a.uid),
                        width: w,
                        child: _AdminScopeCard(
                          admin: a,
                          organizers: s.managedBy(a.uid),
                          busy: s.busy,
                          onEdit: () => _edit(context, a, true),
                        ).staggered(i),
                      ),
                  ],
                );
              },
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AdminScopesProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide ? _web(context, s) : _phone(context, s),
          ),
        );
      },
    );
  }
}

/// One Admin: avatar, email, scope chip, organizers, Set / Change.
class _AdminScopeCard extends StatelessWidget {
  const _AdminScopeCard({
    required this.admin,
    required this.organizers,
    required this.busy,
    required this.onEdit,
  });

  final UserModel admin;
  final int organizers;
  final bool busy;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scope = ScopeLogic.adminScope(admin);
    final color = switch (scope?.level) {
      EventLevel.department => AppColors.info,
      EventLevel.faculty => AppColors.success,
      _ => AppColors.warning,
    };
    return AppCard(
      onTap: busy ? null : onEdit,
      borderColor: scope == null
          ? AppColors.warning.withValues(alpha: 0.5)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(name: admin.name, imageUrl: admin.photoUrl, size: 46),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      admin.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.title.copyWith(color: p.textPrimary),
                    ),
                    Text(
                      admin.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!admin.isActive)
                const StatusBadge.custom(
                  label: 'Inactive',
                  color: AppColors.error,
                  dense: true,
                ),
            ],
          ),
          AppSpacing.v12,
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              AppChip(
                label: scope?.name ?? 'Scope not set',
                icon: switch (scope?.level) {
                  EventLevel.department => Icons.apartment_rounded,
                  EventLevel.faculty => Icons.account_balance_rounded,
                  _ => Icons.report_problem_rounded,
                },
                color: color,
                dense: true,
              ),
              AppChip(
                label: organizers == 1
                    ? '1 organizer'
                    : '$organizers organizers',
                icon: Icons.workspace_premium_rounded,
                dense: true,
              ),
            ],
          ),
          AppSpacing.v12,
          Align(
            alignment: Alignment.centerRight,
            child: AppButton.outline(
              label: scope == null ? 'Set scope' : 'Change scope',
              icon: Icons.account_tree_rounded,
              color: scope == null ? AppColors.warning : AppColors.primary,
              size: AppButtonSize.sm,
              fullWidth: false,
              onPressed: busy ? null : onEdit,
            ),
          ),
        ],
      ),
    );
  }
}

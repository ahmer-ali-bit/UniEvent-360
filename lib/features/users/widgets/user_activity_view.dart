import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../data/repositories/admin_user_repository.dart';
import '../../../providers/user_activity_provider.dart';
import '../logic/user_admin_logic.dart';
import 'user_list_widgets.dart';

/// Profile summary + activity timeline of one user. Used as the web side
/// panel and as the phone page (`/system/user/:uid/activity`).
class UserActivityView extends StatelessWidget {
  const UserActivityView({
    super.key,
    required this.uid,
    this.initial,
    this.onClose,
  });

  final String uid;
  final UserModel? initial;

  /// Side panel close button (null on the phone page).
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => UserActivityProvider(
        repository: c.read<AdminUserRepository?>(),
        uid: uid,
        initial: initial,
      )..load(),
      child: _Body(onClose: onClose),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({this.onClose});
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = context.watch<UserActivityProvider>();
    final u = a.user;
    final err = a.error;

    if (a.notFound) {
      return const Center(
        child: EmptyState(
          compact: true,
          icon: Icons.person_off_outlined,
          title: 'User not found',
          message: 'This account may have been deleted.',
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          sliver: SliverList.list(
            children: [
              if (onClose != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'User Activity',
                        style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close (Esc)',
                      onPressed: onClose,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              if (u != null) ...[
                _Summary(user: u).animate().fadeIn().slideY(begin: 0.08),
                AppSpacing.v16,
                _Details(user: u),
              ],
              AppSpacing.v20,
              Text(
                'TIMELINE',
                style: AppTextStyles.micro.copyWith(
                  color: p.textHint,
                  letterSpacing: 1,
                ),
              ),
              AppSpacing.v8,
              if (err != null)
                ErrorState(
                  message: err.message,
                  onRetry: context.read<UserActivityProvider>().load,
                )
              else if (a.loading && a.items.isEmpty)
                const ShimmerList(itemCount: 4, shrinkWrap: true)
              else if (a.items.isEmpty)
                const EmptyState(
                  compact: true,
                  icon: Icons.history_rounded,
                  title: 'No activity yet',
                  message: 'Role changes and account events show up here.',
                )
              else
                for (final (i, item) in a.items.indexed)
                  _TimelineRow(
                    item: item,
                    last: i == a.items.length - 1,
                  ).staggered(i),
            ],
          ),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        AppAvatar(
          imageUrl: user.photoUrl,
          name: user.name,
          size: 56,
          borderColor: AppColors.primary,
        ),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user.name,
                style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                user.email,
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              AppSpacing.v4,
              Wrap(
                spacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  RoleBadge(role: user.role.value, dense: true),
                  UserStatusDot(active: user.isActive),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final reason = user.statusReason;
    return AppCard(
      child: Column(
        children: [
          KeyValueRow(label: 'Roll No.', value: user.rollNumber ?? '—'),
          KeyValueRow(label: 'Department', value: user.departmentName ?? '—'),
          KeyValueRow(
            label: 'Phone',
            value: user.phone.isEmpty ? '—' : user.phone,
          ),
          KeyValueRow(
            label: 'Joined',
            value: user.createdAt == null
                ? '—'
                : Formatters.date(user.createdAt!),
          ),
          KeyValueRow(
            label: 'Last sign-in',
            value: user.lastLoginAt == null
                ? 'Never'
                : Formatters.relative(user.lastLoginAt!),
          ),
          if (user.isStaffCreated)
            KeyValueRow(
              label: 'Account',
              value: user.mustChangePassword
                  ? 'Created by staff · temp password'
                  : 'Created by staff',
            ),
          if (!user.isActive && reason != null)
            KeyValueRow(label: 'Reason', value: reason),
        ],
      ),
    );
  }
}

/// ✨ Dot + line timeline; icons pop in one after another.
class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.item, required this.last});
  final ActivityItem item;
  final bool last;

  (IconData, Color) get _style => switch (item.kind) {
    ActivityKind.joined => (Icons.person_add_alt_1_rounded, AppColors.primary),
    ActivityKind.login => (Icons.login_rounded, AppColors.info),
    ActivityKind.role => (Icons.swap_horiz_rounded, AppColors.accent),
    ActivityKind.deactivated => (Icons.block_rounded, AppColors.error),
    ActivityKind.reactivated => (Icons.restart_alt_rounded, AppColors.success),
    ActivityKind.action => (Icons.bolt_rounded, AppColors.warning),
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, color) = _style;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: AppRadius.brMd,
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: p.border,
                  ),
                ),
            ],
          ),
          AppSpacing.h12,
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (item.detail != null)
                    Text(
                      item.detail!,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  Tooltip(
                    message: Formatters.dateTime(item.at),
                    child: Text(
                      Formatters.relative(item.at),
                      style: AppTextStyles.micro.copyWith(color: p.textHint),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

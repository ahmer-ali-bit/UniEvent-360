import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/audit_log_model.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';
import '../logic/organizer_logic.dart';
import '../logic/user_admin_logic.dart';
import 'user_list_widgets.dart';

/// "✓ Active" / "⊘ Deactivated" pill.
class UserStatusChip extends StatelessWidget {
  const UserStatusChip({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      child: AppChip(
        key: ValueKey(active),
        label: active ? 'Active' : 'Deactivated',
        icon: active ? Icons.check_rounded : Icons.block_rounded,
        color: active ? AppColors.success : AppColors.error,
        dense: true,
      ),
    );
  }
}

String _rollDept(UserModel u) =>
    '${u.rollNumber == null ? 'Staff account' : 'Roll: ${u.rollNumber}'}'
    '  |  ${u.departmentName ?? '—'}';

/// Small button that never stretches (Row-safe).
Widget _button(
  String label, {
  required VoidCallback? onPressed,
  AppButtonVariant variant = AppButtonVariant.primary,
  Key? key,
}) => IntrinsicWidth(
  key: key,
  child: AppButton(
    label: label,
    size: AppButtonSize.sm,
    variant: variant,
    fullWidth: false,
    onPressed: onPressed,
  ),
);

// ─────────────────────────── User Search & Promote ───────────────────────────

/// Phone result card (design #57): avatar · name · email · roll | dept,
/// role badge + status, "Make Organizer" or "View Profile", ⋮ for the
/// rest. Long-press selects (bulk); while selecting, tap toggles.
/// ✨ Selected cards tint indigo, the avatar flips to a check.
class PromoteUserCard extends StatelessWidget {
  const PromoteUserCard({
    super.key,
    required this.user,
    required this.actor,
    required this.selected,
    required this.selectable,
    required this.selecting,
    required this.onToggle,
    required this.onAction,
    required this.onOpen,
  });

  final UserModel user;
  final UserModel actor;
  final bool selected;
  final bool selectable;

  /// Some card is selected → taps select instead of opening.
  final bool selecting;
  final VoidCallback onToggle;
  final UserActionCallback onAction;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    final canPromote =
        user.isActive &&
        UserAdminLogic.allowed(actor, user, UserAction.makeOrganizer);
    return AnimatedContainer(
      duration: d,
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
        onTap: selecting && selectable ? onToggle : onOpen,
        onLongPress: selectable ? onToggle : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AnimatedSwitcher(
                    duration: d,
                    transitionBuilder: (c, a) =>
                        ScaleTransition(scale: a, child: c),
                    child: selected
                        ? const CircleAvatar(
                            key: ValueKey('on'),
                            radius: 26,
                            backgroundColor: AppColors.primary,
                            child: Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                            ),
                          )
                        : AppAvatar(
                            key: const ValueKey('off'),
                            imageUrl: user.photoUrl,
                            name: user.name,
                            size: 52,
                          ),
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name,
                          style: AppTextStyles.title.copyWith(
                            color: p.textPrimary,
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
                          _rollDept(user),
                          style: AppTextStyles.micro.copyWith(
                            color: p.textHint,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  UserActionsMenu(
                    user: user,
                    actor: actor,
                    onAction: onAction,
                    onActivity: onOpen,
                  ),
                ],
              ),
              AppSpacing.v12,
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: Row(
                  children: [
                    Flexible(
                      child: Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          AnimatedSwitcher(
                            duration: d,
                            child: RoleBadge(
                              key: ValueKey(user.role),
                              role: user.role.value,
                              dense: true,
                            ),
                          ),
                          UserStatusChip(active: user.isActive),
                        ],
                      ),
                    ),
                    AppSpacing.h8,
                    AnimatedSwitcher(
                      duration: d,
                      child: canPromote
                          ? _button(
                              'Make Organizer',
                              key: const ValueKey('make'),
                              onPressed: () =>
                                  onAction(user, UserAction.makeOrganizer),
                            )
                          : _button(
                              'View Profile',
                              key: const ValueKey('view'),
                              variant: AppButtonVariant.outline,
                              onPressed: onOpen,
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Suggested Users ✨" — active students / volunteers ranked by
/// engagement, each with a quick "Make Organizer".
/// ✨ Cards slide in one after another.
class SuggestedUsersSection extends StatelessWidget {
  const SuggestedUsersSection({
    super.key,
    required this.users,
    required this.onPromote,
    required this.onOpen,
  });

  final List<UserModel> users;
  final ValueChanged<UserModel> onPromote;
  final ValueChanged<UserModel> onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                'Suggested Users',
                style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            AppSpacing.h8,
            const Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: AppColors.primaryLight,
                )
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .scaleXY(begin: 0.85, end: 1.1, duration: 1200.ms),
          ],
        ),
        Text(
          'Active students who could be great organizers (based on '
          'engagement)',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
        AppSpacing.v12,
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, u) in users.indexed) ...[
                  if (i > 0) AppSpacing.h12,
                  _SuggestionCard(
                    user: u,
                    onPromote: () => onPromote(u),
                    onOpen: () => onOpen(u),
                  ).staggered(i, axis: Axis.horizontal),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.user,
    required this.onPromote,
    required this.onOpen,
  });

  final UserModel user;
  final VoidCallback onPromote;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: 216,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppAvatar(imageUrl: user.photoUrl, name: user.name, size: 44),
                AppSpacing.h8,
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
                        user.rollNumber ?? 'Staff account',
                        style: AppTextStyles.micro.copyWith(
                          color: p.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        user.departmentName ?? '—',
                        style: AppTextStyles.micro.copyWith(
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
            AppSpacing.v8,
            Row(
              children: [
                const Icon(
                  Icons.trending_up_rounded,
                  size: 16,
                  color: AppColors.success,
                ),
                AppSpacing.h4,
                Expanded(
                  child: Text(
                    OrganizerLogic.suggestionReason(user),
                    style: AppTextStyles.micro.copyWith(color: p.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const Spacer(),
            AppSpacing.v8,
            AppButton(
              label: 'Make Organizer',
              size: AppButtonSize.sm,
              variant: AppButtonVariant.outline,
              onPressed: onPromote,
            ),
          ],
        ),
      ),
    );
  }
}

/// "Recent Promotions (Audit Log)" strip → View All.
class RecentPromotionStrip extends StatelessWidget {
  const RecentPromotionStrip({
    super.key,
    required this.latest,
    required this.onViewAll,
  });

  final AuditLogModel? latest;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = latest;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: p.primarySoft.withValues(alpha: context.isDark ? 0.35 : 0.55),
        borderRadius: AppRadius.brLg,
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.history_edu_rounded,
            color: AppColors.primary,
            size: 28,
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recent Promotions (Audit Log)',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v4,
                Text(
                  l == null
                      ? 'No promotions yet — make a student an Organizer '
                            'to see it here.'
                      : '${OrganizerLogic.promotionLine(l)} • '
                            '${Formatters.relative(l.createdAt)}',
                  style: AppTextStyles.caption.copyWith(color: p.textPrimary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (l != null)
            TextButton(onPressed: onViewAll, child: const Text('View All')),
        ],
      ),
    );
  }
}

/// "View All" promotions: bottom sheet (phone) / dialog (web).
Future<void> showPromotionsList(
  BuildContext context, {
  required Future<List<AuditLogModel>> Function() load,
  required bool wide,
}) {
  final body = _PromotionsList(load: load);
  if (!wide) {
    return AppBottomSheet.show<void>(
      context,
      title: 'My Recent Promotions',
      child: body,
    );
  }
  return showDialog<void>(
    context: context,
    builder: (ctx) => _PanelDialog(title: 'My Recent Promotions', child: body),
  );
}

class _PromotionsList extends StatefulWidget {
  const _PromotionsList({required this.load});
  final Future<List<AuditLogModel>> Function() load;

  @override
  State<_PromotionsList> createState() => _PromotionsListState();
}

class _PromotionsListState extends State<_PromotionsList> {
  late Future<List<AuditLogModel>> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FutureBuilder<List<AuditLogModel>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const ShimmerList(itemCount: 4, shrinkWrap: true);
        }
        final err = snap.error;
        if (err != null) {
          return ErrorState(
            message: err is AppException ? err.message : 'Could not load',
            onRetry: () => setState(() => _future = widget.load()),
          );
        }
        final logs = snap.data ?? const [];
        if (logs.isEmpty) {
          return const EmptyState(
            compact: true,
            icon: Icons.history_edu_rounded,
            title: 'No promotions yet',
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, l) in logs.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: AppAvatar(name: l.targetName, size: 40),
                title: Text(
                  OrganizerLogic.promotionLine(l),
                  style: AppTextStyles.body.copyWith(color: p.textPrimary),
                ),
                subtitle: Text(
                  [
                    Formatters.dateTime(l.createdAt),
                    if (l.reason case final r? when r.isNotEmpty) '"$r"',
                  ].join(' · '),
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ).staggered(i),
          ],
        );
      },
    );
  }
}

/// Centered dialog with a title row (web versions of sheets).
class _PanelDialog extends StatelessWidget {
  const _PanelDialog({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.brXl),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: AppTextStyles.h3.copyWith(color: p.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.xl,
                ),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── All Organizers ───────────────────────────

/// Green summary: "28 active organizers · They've organized 112 events
/// with an avg. rating of 4.6 ⭐". ✨ Count rolls up.
class OrganizerSummaryCard extends StatelessWidget {
  const OrganizerSummaryCard({super.key, required this.summary});
  final OrganizerSummary summary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = summary;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.successSoft,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: AppColors.success.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.groups_2_outlined,
              color: AppColors.success,
            ),
          ).animate().scale(curve: Curves.elasticOut, duration: 800.ms),
          AppSpacing.h12,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedCount(
                value: s.active,
                style: AppTextStyles.h1.copyWith(color: p.textPrimary),
              ),
              Text(
                s.active == 1 ? 'active organizer' : 'active organizers',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ],
          ),
          AppSpacing.h12,
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: OrganizerLogic.summaryLine(s)),
                  if (s.avgRating != null)
                    const WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Icon(
                          Icons.star_rounded,
                          size: 18,
                          color: AppColors.gold,
                        ),
                      ),
                    ),
                ],
              ),
              textAlign: TextAlign.end,
              style: AppTextStyles.caption.copyWith(color: p.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// By Events / By Rating / By Date Added.
class OrganizerSortChips extends StatelessWidget {
  const OrganizerSortChips({
    super.key,
    required this.sort,
    required this.onChanged,
  });

  final OrganizerSort sort;
  final ValueChanged<OrganizerSort> onChanged;

  static IconData _icon(OrganizerSort s) => switch (s) {
    OrganizerSort.events => Icons.swap_vert_rounded,
    OrganizerSort.rating => Icons.star_outline_rounded,
    OrganizerSort.added => Icons.calendar_today_outlined,
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (i, s) in OrganizerSort.values.indexed) ...[
            if (i > 0) AppSpacing.h8,
            SelectableChip(
              label: s.label,
              icon: _icon(s),
              selected: s == sort,
              onSelected: (_) {
                HapticFeedback.selectionClick();
                onChanged(s);
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// One organizer: avatar · name · department · "24 events | ★ 4.6 |
/// Since Oct 2026" (one line, scales down) · View Events · ⋮ (Demote /
/// Deactivate / Reactivate).
/// ✨ Deactivated cards fade back; hover lifts the card on web.
class OrganizerCard extends StatefulWidget {
  const OrganizerCard({
    super.key,
    required this.user,
    required this.canDemote,
    required this.canSetActive,
    required this.onEvents,
    required this.onAction,
    required this.onActivity,
  });

  final UserModel user;
  final bool canDemote;
  final bool canSetActive;
  final VoidCallback onEvents;
  final ValueChanged<UserAction> onAction;
  final VoidCallback onActivity;

  @override
  State<OrganizerCard> createState() => _OrganizerCardState();
}

class _OrganizerCardState extends State<OrganizerCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final u = widget.user;
    final d = AppMotion.of(context, AppMotion.fast);
    final stats = AppTextStyles.caption.copyWith(color: p.textSecondary);
    Widget sep() => Text('  |  ', style: stats.copyWith(color: p.textHint));

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: d,
        curve: AppMotion.enter,
        transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: AppRadius.brLg,
          border: Border.all(
            color: _hover
                ? AppColors.primary.withValues(alpha: 0.35)
                : p.border.withValues(alpha: 0.7),
          ),
          boxShadow: [
            if (_hover)
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.1),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
          ],
        ),
        child: InkWell(
          borderRadius: AppRadius.brLg,
          onTap: widget.onActivity,
          child: AnimatedOpacity(
            duration: AppMotion.of(context, AppMotion.normal),
            opacity: u.isActive ? 1 : 0.6,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AppAvatar(imageUrl: u.photoUrl, name: u.name, size: 56),
                      AppSpacing.h12,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              u.name,
                              style: AppTextStyles.title.copyWith(
                                color: p.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              u.departmentName ?? 'Department not set',
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (!u.isActive) ...[
                              AppSpacing.v4,
                              const UserStatusChip(active: false),
                            ],
                          ],
                        ),
                      ),
                      _OrganizerMenu(
                        user: u,
                        canDemote: widget.canDemote,
                        canSetActive: widget.canSetActive,
                        onAction: widget.onAction,
                        onActivity: widget.onActivity,
                      ),
                    ],
                  ),
                  AppSpacing.v12,
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                Text(
                                  OrganizerLogic.eventsLabel(u.eventsOrganized),
                                  style: stats,
                                ),
                                sep(),
                                const Icon(
                                  Icons.star_rounded,
                                  size: 16,
                                  color: AppColors.gold,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  OrganizerLogic.ratingLabel(u.avgRating),
                                  style: stats,
                                ),
                                sep(),
                                Text(
                                  OrganizerLogic.sinceLabel(u),
                                  style: stats,
                                ),
                              ],
                            ),
                          ),
                        ),
                        AppSpacing.h8,
                        _button(
                          'View Events',
                          variant: AppButtonVariant.outline,
                          onPressed: widget.onEvents,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrganizerMenu extends StatelessWidget {
  const _OrganizerMenu({
    required this.user,
    required this.canDemote,
    required this.canSetActive,
    required this.onAction,
    required this.onActivity,
  });

  final UserModel user;
  final bool canDemote;
  final bool canSetActive;
  final ValueChanged<UserAction> onAction;
  final VoidCallback onActivity;

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String label, Color color) => Row(
      children: [
        Icon(icon, size: 20, color: color),
        AppSpacing.h12,
        Flexible(
          child: Text(
            label,
            style: AppTextStyles.body.copyWith(color: color),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    final text = context.palette.textPrimary;
    return PopupMenuButton<UserAction?>(
      tooltip: 'Actions',
      icon: const Icon(Icons.more_vert_rounded),
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.brMd),
      onSelected: (a) {
        HapticFeedback.selectionClick();
        a == null ? onActivity() : onAction(a);
      },
      itemBuilder: (_) => [
        if (canDemote)
          PopupMenuItem(
            value: UserAction.demote,
            child: row(
              Icons.person_remove_alt_1_rounded,
              'Demote to Student',
              AppColors.warning,
            ),
          ),
        if (canSetActive)
          user.isActive
              ? PopupMenuItem(
                  value: UserAction.deactivate,
                  child: row(
                    Icons.block_rounded,
                    'Deactivate',
                    AppColors.error,
                  ),
                )
              : PopupMenuItem(
                  value: UserAction.reactivate,
                  child: row(
                    Icons.restart_alt_rounded,
                    'Reactivate',
                    AppColors.success,
                  ),
                ),
        PopupMenuItem(
          value: null,
          child: row(Icons.visibility_outlined, 'View activity', text),
        ),
      ],
    );
  }
}

/// "View Events" of one organizer: bottom sheet (phone) / dialog (web).
Future<void> showOrganizerEvents(
  BuildContext context, {
  required UserModel organizer,
  required Future<List<EventModel>> Function() load,
  required bool wide,
}) {
  final title = "${organizer.firstName}'s Events";
  final body = _EventsList(load: load, name: organizer.firstName);
  if (!wide) {
    return AppBottomSheet.show<void>(context, title: title, child: body);
  }
  return showDialog<void>(
    context: context,
    builder: (_) => _PanelDialog(title: title, child: body),
  );
}

class _EventsList extends StatefulWidget {
  const _EventsList({required this.load, required this.name});
  final Future<List<EventModel>> Function() load;
  final String name;

  @override
  State<_EventsList> createState() => _EventsListState();
}

class _EventsListState extends State<_EventsList> {
  late Future<List<EventModel>> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<EventModel>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const ShimmerList(itemCount: 3, shrinkWrap: true);
        }
        final err = snap.error;
        if (err != null) {
          return ErrorState(
            message: err is AppException ? err.message : 'Could not load',
            onRetry: () => setState(() => _future = widget.load()),
          );
        }
        final events = snap.data ?? const [];
        if (events.isEmpty) {
          return EmptyState(
            compact: true,
            icon: Icons.event_busy_rounded,
            title: 'No events yet',
            message: 'Events ${widget.name} creates will show here.',
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, e) in events.indexed)
              OrganizerEventRow(event: e).staggered(i),
          ],
        );
      },
    );
  }
}

/// Date block · title · venue + time · status badge.
class OrganizerEventRow extends StatelessWidget {
  const OrganizerEventRow({super.key, required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Container(
            width: 48,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: AppRadius.brMd,
            ),
            child: Column(
              children: [
                Text(
                  Formatters.monthShort(e.startAt),
                  style: AppTextStyles.micro.copyWith(color: AppColors.primary),
                ),
                Text(
                  Formatters.dayNumber(e.startAt),
                  style: AppTextStyles.h3.copyWith(color: AppColors.primary),
                ),
              ],
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  [
                    if (e.venueName.isNotEmpty) e.venueName,
                    Formatters.time(e.startAt),
                  ].join(' • '),
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          AppSpacing.h8,
          StatusBadge(status: e.status.value, dense: true),
        ],
      ),
    );
  }
}

/// Demote dialog note: the organizer's live / upcoming events stay.
class ActiveEventsNote extends StatelessWidget {
  const ActiveEventsNote({super.key, required this.events});
  final List<EventModel> events;

  static const int _shown = 4;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = events.length;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.warningSoft,
        borderRadius: AppRadius.brMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            n == 1
                ? '1 upcoming event stays live'
                : '$n upcoming events stay live',
            style: AppTextStyles.bodyMedium.copyWith(
              color: p.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          AppSpacing.v8,
          for (final e in events.take(_shown))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '• ${e.title} — ${Formatters.date(e.startAt)}',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  AppSpacing.h8,
                  StatusBadge(status: e.status.value, dense: true),
                ],
              ),
            ),
          if (n > _shown)
            Text(
              '+ ${n - _shown} more',
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
        ],
      ),
    );
  }
}

/// Footer note of All Organizers.
class OrganizerTrustNote extends StatelessWidget {
  const OrganizerTrustNote({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: AppRadius.brMd,
      ),
      child: Row(
        children: [
          const Icon(
            Icons.verified_user_outlined,
            size: 20,
            color: AppColors.primary,
          ),
          AppSpacing.h8,
          Expanded(
            child: Text(
              'Organizer accounts are trusted with event creation and team '
              'management.',
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Role chips of the Admin Users tab (design: All / Student / Organizer /
/// Volunteer).
class PromoteRoleChips extends StatelessWidget {
  const PromoteRoleChips({super.key, required this.role, required this.onRole});

  final UserRole? role;
  final ValueChanged<UserRole?> onRole;

  static const roles = [
    UserRole.student,
    UserRole.organizer,
    UserRole.volunteer,
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          SelectableChip(
            label: 'All',
            selected: role == null,
            onSelected: (_) => onRole(null),
          ),
          for (final r in roles) ...[
            AppSpacing.h8,
            SelectableChip(
              label: r.label,
              selected: role == r,
              onSelected: (_) => onRole(role == r ? null : r),
            ),
          ],
        ],
      ),
    );
  }
}

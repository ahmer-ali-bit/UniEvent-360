import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_sub_models.dart';
import '../logic/qa_logic.dart';
import '../logic/qa_moderation_logic.dart';
import 'qa_widgets.dart';

BoxDecoration _box(BuildContext context, {Color? border, double width = 1}) {
  final p = context.palette;
  return BoxDecoration(
    color: p.surface,
    borderRadius: AppRadius.brLg,
    border: Border.all(color: border ?? p.border, width: width),
    boxShadow: context.isDark
        ? null
        : const [
            BoxShadow(
              color: Color(0x0F1E1B4B),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
  );
}

// ───────────────────────── Stats ─────────────────────────

/// Icon + number + label; tap = open that filter.
class QaStatTile extends StatelessWidget {
  const QaStatTile({
    super.key,
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    this.selected = false,
    this.dense = false,
    this.onTap,
  });

  final IconData icon;
  final Color color;

  /// Null = still loading.
  final int? value;
  final String label;
  final bool selected;

  /// Narrow cells (small phones): smaller icon + padding.
  final bool dense;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = value;
    final circle = dense ? 32.0 : 40.0;
    return AppPressable(
      onTap: onTap,
      enabled: onTap != null,
      borderRadius: AppRadius.brLg,
      semanticLabel: '$label ${v ?? ''}',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: EdgeInsets.all(dense ? AppSpacing.sm + 2 : AppSpacing.md),
        decoration: _box(
          context,
          border: selected ? color.withValues(alpha: 0.6) : null,
          width: selected ? 1.5 : 1,
        ),
        child: Row(
          children: [
            Container(
              width: circle,
              height: circle,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: dense ? 18 : 21),
            ),
            dense ? AppSpacing.h8 : AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (v == null)
                    const SkeletonBox(width: 32, height: 22)
                  else
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AnimatedCount(
                        value: v,
                        style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                      ),
                    ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Questions · Answered · Pinned · Hidden (4 in a row on wide screens,
/// 2 × 2 on phones, 1 per row below 260 px).
class QaStatsGrid extends StatelessWidget {
  const QaStatsGrid({
    super.key,
    required this.counts,
    required this.filter,
    required this.onFilter,
  });

  final QaModCounts? counts;
  final QaFilter filter;
  final ValueChanged<QaFilter> onFilter;

  @override
  Widget build(BuildContext context) {
    final c = counts;
    final tiles = <QaStatTile Function(bool)>[
      (dense) => QaStatTile(
        dense: dense,
        icon: Icons.help_rounded,
        color: AppColors.roleSuperAdmin,
        value: c?.total,
        label: 'Questions',
        selected: filter == QaFilter.all,
        onTap: () => onFilter(QaFilter.all),
      ),
      (dense) => QaStatTile(
        dense: dense,
        icon: Icons.check_circle_rounded,
        color: AppColors.success,
        value: c?.answered,
        label: 'Answered',
      ),
      (dense) => QaStatTile(
        dense: dense,
        icon: Icons.push_pin_rounded,
        color: AppColors.accent,
        value: c?.pinned,
        label: 'Pinned',
        selected: filter == QaFilter.pinned,
        onTap: () => onFilter(QaFilter.pinned),
      ),
      (dense) => QaStatTile(
        dense: dense,
        icon: Icons.visibility_off_rounded,
        color: AppColors.error,
        value: c?.hidden,
        label: 'Hidden',
        selected: filter == QaFilter.hidden,
        onTap: () => onFilter(QaFilter.hidden),
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final cols = w < 260 ? 1 : (w >= 640 ? 4 : 2);
        const gap = AppSpacing.md;
        final tileW = (w - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, t) in tiles.indexed)
              SizedBox(width: tileW, child: t(tileW < 150).staggered(i)),
          ],
        );
      },
    );
  }
}

// ───────────────────────── Toolbar ─────────────────────────

/// "≡ Newest first ⌄" (disabled on Reported: most reported first).
class QaSortButton extends StatelessWidget {
  const QaSortButton({
    super.key,
    required this.order,
    required this.enabled,
    required this.onChanged,
  });

  final QaOrder order;
  final bool enabled;
  final ValueChanged<QaOrder> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = enabled ? p.textPrimary : p.textHint;
    return PopupMenuButton<QaOrder>(
      tooltip: enabled ? 'Sort questions' : 'Most reported first',
      enabled: enabled,
      initialValue: order,
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.brMd),
      itemBuilder: (_) => [
        for (final o in QaOrder.values)
          CheckedPopupMenuItem(
            value: o,
            checked: o == order,
            child: Text(o.label),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: AppRadius.brMd,
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sort_rounded, size: 18, color: color),
            AppSpacing.h8,
            Text(
              enabled ? order.label : 'Most reported',
              style: AppTextStyles.label.copyWith(color: color),
            ),
            AppSpacing.h4,
            Icon(Icons.expand_more_rounded, size: 18, color: color),
          ],
        ),
      ),
    );
  }
}

/// Filter pills + sort (sort moves under the pills on narrow screens).
class QaModToolbar extends StatelessWidget {
  const QaModToolbar({
    super.key,
    required this.filter,
    required this.order,
    required this.counts,
    required this.onFilter,
    required this.onOrder,
    this.trailing,
  });

  final QaFilter filter;
  final QaOrder order;
  final QaModCounts? counts;
  final ValueChanged<QaFilter> onFilter;
  final ValueChanged<QaOrder> onOrder;

  /// Extra button after sort (web: guide).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pills = PillChipBar<QaFilter>(
      choices: [
        for (final f in QaFilter.values)
          PillChoice(
            f,
            f.label,
            count: QaModerationLogic.filterCount(f, counts),
          ),
      ],
      selected: filter,
      onSelected: onFilter,
    );
    final sort = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        QaSortButton(
          order: order,
          enabled: filter != QaFilter.reported,
          onChanged: onOrder,
        ),
        if (trailing case final t?) ...[AppSpacing.h8, t],
      ],
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              pills,
              AppSpacing.v12,
              Align(alignment: AlignmentDirectional.centerEnd, child: sort),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: pills),
            AppSpacing.h16,
            sort,
          ],
        );
      },
    );
  }
}

// ───────────────────────── Replies ─────────────────────────

enum QaReplyAction { edit, delete }

/// One answer: left accent bar, avatar, name, role pill, time,
/// "(edited)", text and Edit / ⋯ Delete.
class QaModReplyTile extends StatelessWidget {
  const QaModReplyTile({
    super.key,
    required this.reply,
    required this.canEdit,
    required this.canDelete,
    required this.onAction,
  });

  final ReplyModel reply;
  final bool canEdit;
  final bool canDelete;
  final ValueChanged<QaReplyAction> onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = reply;
    final staff = QaLogic.isStaffReply(r);
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 360;

    /// Phones: the text gets the full width under the name row.
    final compact = width < 600;
    final avatar = narrow ? 30.0 : 36.0;
    final head = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppAvatar(name: r.name, size: avatar),
        AppSpacing.h12,
        Expanded(
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                r.name,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (staff)
                SoftPill(
                  label: QaModerationLogic.roleLabel(r.role),
                  color: AppColors.primary,
                ),
              Text(
                Formatters.friendlyDateTime(r.createdAt),
                style: AppTextStyles.caption.copyWith(color: p.textHint),
              ),
              if (r.updatedAt != null)
                Text(
                  '(edited)',
                  style: AppTextStyles.caption.copyWith(
                    color: p.textHint,
                    fontStyle: FontStyle.italic,
                  ),
                ),
            ],
          ),
        ),
        if (canEdit)
          Tooltip(
            message: 'Edit reply',
            child: compact
                ? IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onAction(QaReplyAction.edit),
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  )
                : TextButton.icon(
                    onPressed: () => onAction(QaReplyAction.edit),
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('Edit'),
                  ),
          ),
        if (canDelete)
          PopupMenuButton<QaReplyAction>(
            tooltip: 'Reply options',
            icon: Icon(Icons.more_vert_rounded, size: 18, color: p.textHint),
            padding: EdgeInsets.zero,
            onSelected: onAction,
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: QaReplyAction.delete,
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppColors.error,
                    ),
                    AppSpacing.h12,
                    Text('Delete reply'),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
    return Container(
      decoration: BoxDecoration(
        color: staff ? p.primarySoft.withValues(alpha: 0.6) : p.surfaceVariant,
        borderRadius: AppRadius.brMd,
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.10)),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3, color: staff ? AppColors.primary : p.border),
            Expanded(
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
                    head,
                    Padding(
                      padding: EdgeInsets.only(
                        left: compact ? 0 : avatar + AppSpacing.md,
                        right: AppSpacing.sm,
                      ),
                      child: Text(
                        r.text,
                        style: AppTextStyles.body.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Collapsed = the newest answer + "View all N replies"; expanded =
/// every reply (paged) + "Hide replies".
class QaModReplies extends StatelessWidget {
  const QaModReplies({
    super.key,
    required this.question,
    required this.expanded,
    required this.replies,
    required this.loading,
    required this.hasMore,
    required this.onToggle,
    required this.onMore,
    required this.tile,
  });

  final QuestionModel question;
  final bool expanded;
  final List<ReplyModel> replies;
  final bool loading;
  final bool hasMore;
  final VoidCallback onToggle;
  final VoidCallback onMore;
  final Widget Function(ReplyModel) tile;

  Widget _link(String label, IconData icon, VoidCallback onTap) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final q = question;
    final last = q.lastReply;
    final children = <Widget>[];
    if (expanded) {
      for (final (i, r) in replies.indexed) {
        children
          ..add(AppSpacing.v8)
          ..add(KeyedSubtree(key: ValueKey(r.id), child: tile(r).staggered(i)));
      }
      if (loading) {
        children
          ..add(AppSpacing.v8)
          ..add(
            const Center(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
      } else if (hasMore) {
        children.add(
          _link('Load more replies', Icons.expand_more_rounded, onMore),
        );
      }
      if (!loading) {
        children.add(
          _link('Hide replies', Icons.expand_less_rounded, onToggle),
        );
      }
    } else if (last != null) {
      children
        ..add(AppSpacing.v8)
        ..add(tile(last));
      if (q.replyCount > 1) {
        children.add(
          _link(
            'View all ${q.replyCount} replies',
            Icons.forum_outlined,
            onToggle,
          ),
        );
      }
    }
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

// ───────────────────────── Question card ─────────────────────────

enum QaModMenu { copy, reports, clear }

/// Moderator card: PINNED badge, Hidden (greyed), "Needs reply",
/// Pin · Reply · Hide · Report(n) and read-only likes.
class QaModQuestionCard extends StatelessWidget {
  const QaModQuestionCard({
    super.key,
    required this.question,
    required this.busy,
    required this.selected,
    required this.replies,
    required this.onPin,
    required this.onReply,
    required this.onHide,
    required this.onReports,
    required this.onMenu,
  });

  final QuestionModel question;
  final bool busy;

  /// Being answered in the composer.
  final bool selected;
  final Widget replies;
  final VoidCallback onPin;
  final VoidCallback onReply;
  final VoidCallback onHide;
  final VoidCallback onReports;
  final ValueChanged<QaModMenu> onMenu;

  Widget _menu(BuildContext context) {
    final p = context.palette;
    final q = question;
    PopupMenuItem<QaModMenu> item(QaModMenu v, IconData icon, String label) =>
        PopupMenuItem(
          value: v,
          child: Row(
            children: [
              Icon(icon, size: 18, color: p.textSecondary),
              AppSpacing.h12,
              Text(label),
            ],
          ),
        );
    return PopupMenuButton<QaModMenu>(
      tooltip: 'More',
      icon: Icon(Icons.more_horiz_rounded, color: p.textHint),
      padding: EdgeInsets.zero,
      onSelected: onMenu,
      itemBuilder: (_) => [
        item(QaModMenu.copy, Icons.copy_rounded, 'Copy question'),
        item(QaModMenu.reports, Icons.flag_outlined, 'View reports'),
        if (q.reportCount > 0)
          item(QaModMenu.clear, Icons.done_all_rounded, 'Clear reports'),
      ],
    );
  }

  Widget _head(BuildContext context, bool narrow) {
    final p = context.palette;
    final q = question;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppAvatar(imageUrl: q.photoUrl, name: q.name, size: narrow ? 36 : 44),
        AppSpacing.h12,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xxs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    q.name,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (q.isHidden)
                    SoftPill(
                      label: 'Hidden',
                      color: p.textSecondary,
                      icon: Icons.visibility_off_outlined,
                    )
                  else if (QaModerationLogic.needsReply(q))
                    const SoftPill(
                      label: 'Needs reply',
                      color: AppColors.warning,
                      icon: Icons.schedule_rounded,
                    ),
                  if (q.reportCount > 0)
                    SoftPill(
                      label:
                          '${q.reportCount} report${q.reportCount == 1 ? '' : 's'}',
                      color: AppColors.error,
                      icon: Icons.flag_rounded,
                    ),
                ],
              ),
              AppSpacing.v4,
              Text(
                Formatters.friendlyDateTime(q.createdAt),
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
        if (busy)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else
          _menu(context),
      ],
    );
  }

  Widget _actions(BuildContext context, bool iconsOnly) {
    final p = context.palette;
    final q = question;
    Widget action({
      required IconData icon,
      required String label,
      required Color color,
      required VoidCallback onTap,
      required String tooltip,
    }) => Tooltip(
      message: tooltip,
      child: AppPressable(
        onTap: busy ? null : onTap,
        enabled: !busy,
        scale: 0.92,
        borderRadius: AppRadius.brSm,
        semanticLabel: tooltip,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs + 2,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19, color: color),
              if (!iconsOnly) ...[
                AppSpacing.h4,
                Text(label, style: AppTextStyles.label.copyWith(color: color)),
              ],
            ],
          ),
        ),
      ),
    );
    final buttons = [
      action(
        icon: q.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
        label: q.isPinned ? 'Unpin' : 'Pin',
        color: q.isPinned
            ? AppColors.accent
            : (q.isHidden ? p.textHint : p.textSecondary),
        onTap: onPin,
        tooltip: q.isPinned ? 'Unpin question' : 'Pin to top',
      ),
      action(
        icon: Icons.chat_bubble_outline_rounded,
        label: 'Reply',
        color: AppColors.primary,
        onTap: onReply,
        tooltip: 'Reply',
      ),
      action(
        icon: q.isHidden
            ? Icons.visibility_outlined
            : Icons.do_not_disturb_alt_rounded,
        label: q.isHidden ? 'Unhide' : 'Hide',
        color: q.isHidden ? AppColors.success : AppColors.error,
        onTap: onHide,
        tooltip: q.isHidden ? 'Show to students again' : 'Hide from students',
      ),
      action(
        icon: Icons.warning_amber_rounded,
        label: q.reportCount > 0 ? 'Report (${q.reportCount})' : 'Report',
        color: AppColors.warning,
        onTap: onReports,
        tooltip: 'View reports',
      ),
    ];
    return Row(
      children: [
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: buttons,
          ),
        ),
        QaLikeButton(count: q.likes, liked: false, onTap: null),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = question;
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 360;
    final iconsOnly = width < 340;
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      decoration: _box(
        context,
        border: selected
            ? AppColors.primary
            : (q.isPinned ? AppColors.accent.withValues(alpha: 0.45) : null),
        width: selected ? 1.5 : 1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (q.isPinned) ...[
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: SoftPill(
                label: 'PINNED',
                color: AppColors.accent,
                icon: Icons.push_pin_rounded,
              ),
            ),
            AppSpacing.v8,
          ],
          _head(context, narrow),
          AppSpacing.v12,
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: Text(
              q.text,
              style: AppTextStyles.title.copyWith(color: p.textPrimary),
            ),
          ),
          AppSpacing.v8,
          _actions(context, iconsOnly),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: replies,
          ),
        ],
      ),
    );
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 260),
      opacity: q.isHidden ? 0.6 : 1,
      child: card,
    );
  }
}

// ───────────────────────── Composer ─────────────────────────

/// "Replying to: Sara" (or "Editing your reply") + text box + 0/2000 +
/// "Post Reply as Organizer". Ctrl / Cmd + Enter posts, Esc closes.
class QaReplyComposer extends StatelessWidget {
  const QaReplyComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.target,
    required this.editing,
    required this.role,
    required this.posting,
    required this.onSubmit,
    required this.onClose,
    this.expanded = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final QuestionModel target;
  final bool editing;
  final UserRole role;
  final bool posting;
  final VoidCallback onSubmit;
  final VoidCallback onClose;

  /// Web side panel: taller box.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, v, _) {
        final len = v.text.characters.length;
        final ok = QaModerationLogic.replyError(v.text) == null && !posting;
        void submit() {
          if (ok) onSubmit();
        }

        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter, control: true):
                submit,
            const SingleActivator(LogicalKeyboardKey.enter, meta: true): submit,
            const SingleActivator(LogicalKeyboardKey.escape): onClose,
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: editing ? 'Editing reply to: ' : 'Replying to: ',
                        children: [
                          TextSpan(
                            text: target.name,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close (Esc)',
                    visualDensity: VisualDensity.compact,
                    onPressed: posting ? null : onClose,
                    icon: Icon(Icons.close_rounded, color: p.textSecondary),
                  ),
                ],
              ),
              Text(
                target.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(color: p.textHint),
              ),
              AppSpacing.v8,
              TextField(
                controller: controller,
                focusNode: focusNode,
                enabled: !posting,
                minLines: expanded ? 6 : 2,
                maxLines: expanded ? 12 : 4,
                maxLength: QaModerationLogic.replyMax,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                style: AppTextStyles.body.copyWith(color: p.textPrimary),
                buildCounter:
                    (
                      _, {
                      required currentLength,
                      required isFocused,
                      maxLength,
                    }) => null,
                decoration: InputDecoration(
                  hintText: 'Type your reply...',
                  isDense: true,
                  filled: true,
                  fillColor: p.surface,
                  contentPadding: const EdgeInsets.all(AppSpacing.md),
                  border: OutlineInputBorder(
                    borderRadius: AppRadius.brMd,
                    borderSide: BorderSide(color: p.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: AppRadius.brMd,
                    borderSide: BorderSide(color: p.border),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: AppRadius.brMd,
                    borderSide: BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              AppSpacing.v4,
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  '$len/${QaModerationLogic.replyMax}',
                  style: AppTextStyles.micro.copyWith(
                    color: len > QaModerationLogic.replyMax
                        ? AppColors.error
                        : p.textHint,
                  ),
                ),
              ),
              AppSpacing.v8,
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.sm,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: p.textHint,
                      ),
                      AppSpacing.h4,
                      Flexible(
                        child: Text(
                          'Visible to all attendees',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  PillButton(
                    label: editing
                        ? 'Save Changes'
                        : QaModerationLogic.postLabel(role),
                    icon: editing ? Icons.check_rounded : Icons.send_rounded,
                    onPressed: ok ? onSubmit : null,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────── Sheets, entry card ─────────────────────────

/// Reasons + counts, auto-hide progress and "Clear reports".
/// True = clear.
Future<bool?> showReportDetailsSheet(BuildContext context, QuestionModel q) =>
    AppBottomSheet.show<bool>(
      context,
      title: 'Reports',
      child: Builder(
        builder: (c) {
          final p = c.palette;
          final reasons = QaModerationLogic.reasons(q);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '"${q.text}"',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ),
              AppSpacing.v16,
              if (q.reportCount == 0)
                const EmptyState(
                  compact: true,
                  icon: Icons.verified_outlined,
                  title: 'No reports',
                  message: 'Nobody has reported this question.',
                )
              else ...[
                for (final (i, (r, n)) in reasons.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.label,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  color: p.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              '$n',
                              style: AppTextStyles.label.copyWith(
                                color: AppColors.error,
                              ),
                            ),
                          ],
                        ),
                        AppSpacing.v4,
                        ClipRRect(
                          borderRadius: AppRadius.brPill,
                          child: LinearProgressIndicator(
                            value: n / q.reportCount,
                            minHeight: 6,
                            color: AppColors.error,
                            backgroundColor: p.errorSoft,
                          ),
                        ),
                      ],
                    ),
                  ).staggered(i),
                InfoBanner(
                  type: q.isHidden ? BannerType.warning : BannerType.info,
                  message: QaModerationLogic.reportNote(q),
                ),
                AppSpacing.v16,
                AppButton(
                  label: 'Clear reports',
                  icon: Icons.done_all_rounded,
                  onPressed: () => Navigator.of(c).pop(true),
                ),
              ],
            ],
          );
        },
      ),
    );

/// How moderation works.
Future<void> showQaModGuide(BuildContext context) => AppBottomSheet.show<void>(
  context,
  title: 'Moderation guide',
  child: Builder(
    builder: (c) {
      final p = c.palette;
      const rows = [
        (
          Icons.chat_bubble_outline_rounded,
          'Reply',
          'Students get a notification when you answer.',
        ),
        (
          Icons.push_pin_outlined,
          'Pin',
          'Up to ${QaLogic.maxPinned} useful questions stay on top for '
              'everyone.',
        ),
        (
          Icons.do_not_disturb_alt_rounded,
          'Hide',
          'Hidden questions disappear for students. Unhide any time.',
        ),
        (
          Icons.warning_amber_rounded,
          'Reports',
          '${QaLogic.hideAt} reports hide a question automatically. Clear '
              'reports after review.',
        ),
      ];
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, (icon, title, body)) in rows.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: p.primarySoft,
                child: Icon(icon, color: AppColors.primary, size: 20),
              ),
              title: Text(title),
              subtitle: Text(body),
            ).staggered(i),
        ],
      );
    },
  ),
);

/// "Q&A Moderation" entry on Event Status / Review Event.
class QaModerationEntryCard extends StatelessWidget {
  const QaModerationEntryCard({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CleanCard(
      onTap: onOpen,
      semanticLabel: 'Open Q&A moderation',
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: AppRadius.brMd,
            ),
            child: const Icon(
              Icons.question_answer_rounded,
              color: AppColors.primary,
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Q&A Moderation',
                  style: AppTextStyles.title.copyWith(color: p.textPrimary),
                ),
                Text(
                  'Reply, pin, hide and review reports',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.textHint),
        ],
      ),
    ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.08, end: 0);
  }
}

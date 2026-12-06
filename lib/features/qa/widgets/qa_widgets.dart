import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/event_sub_models.dart';
import '../logic/qa_logic.dart';

BoxDecoration _card(BuildContext context, {Color? color, Color? border}) {
  final p = context.palette;
  return BoxDecoration(
    color: color ?? p.surface,
    borderRadius: AppRadius.brLg,
    border: Border.all(color: border ?? p.border),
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

String _when(DateTime at) {
  final s = Formatters.relative(at);
  return s == 'just now' ? 'Just now' : s;
}

// ───────────────────────── Event card ─────────────────────────

/// Cover + title + date | time + venue + "View details".
class QaEventCard extends StatelessWidget {
  const QaEventCard({super.key, required this.event, required this.onOpen});

  final EventModel event;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final cover = narrow ? 64.0 : 80.0;
    final meta = AppTextStyles.caption.copyWith(color: p.textSecondary);
    Widget line(IconData icon, String text, {int lines = 1}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 15, color: p.textHint),
        ),
        AppSpacing.h4,
        Flexible(
          child: Text(
            text,
            maxLines: lines,
            overflow: TextOverflow.ellipsis,
            style: meta,
          ),
        ),
      ],
    );
    return AppPressable(
      onTap: onOpen,
      borderRadius: AppRadius.brLg,
      semanticLabel: 'View event details',
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: _card(context),
        child: Row(
          children: [
            SizedBox.square(
              dimension: cover,
              child: e.coverUrl.isEmpty
                  ? DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: AppRadius.brSm,
                      ),
                      child: Icon(
                        EventCategories.byId(e.category).icon,
                        color: Colors.white,
                        size: 28,
                      ),
                    )
                  : AppNetworkImage(
                      url: e.coverUrl,
                      borderRadius: AppRadius.brSm,
                      memCacheWidth: 240,
                    ),
            ),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.title.copyWith(color: p.textPrimary),
                  ),
                  AppSpacing.v4,
                  line(
                    Icons.calendar_today_outlined,
                    '${Formatters.date(e.startAt)}  |  '
                    '${Formatters.timeRange(e.startAt, e.endAt)}',
                    lines: 2,
                  ),
                  AppSpacing.v4,
                  line(Icons.place_outlined, e.venueName),
                  AppSpacing.v4,
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'View details',
                          style: AppTextStyles.label.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                      ],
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

// ───────────────────────── Tabs, labels ─────────────────────────

class QaTabs extends StatelessWidget {
  const QaTabs({
    super.key,
    required this.selected,
    required this.onSelected,
    this.pinned = 0,
  });

  final QaSort selected;
  final ValueChanged<QaSort> onSelected;
  final int pinned;

  @override
  Widget build(BuildContext context) {
    return PillChipBar<QaSort>(
      choices: [
        for (final s in QaSort.values)
          PillChoice(s, s.label, count: s == QaSort.pinned ? pinned : null),
      ],
      selected: selected,
      onSelected: onSelected,
    );
  }
}

/// "📌 PINNED".
class QaPinnedLabel extends StatelessWidget {
  const QaPinnedLabel({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        const Icon(Icons.push_pin_rounded, size: 16, color: AppColors.error),
        AppSpacing.h4,
        Text(
          'PINNED',
          style: AppTextStyles.micro.copyWith(
            color: p.textSecondary,
            letterSpacing: 1,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── Like ─────────────────────────

/// 👍 + count; pops when liked.
class QaLikeButton extends StatelessWidget {
  const QaLikeButton({
    super.key,
    required this.count,
    required this.liked,
    required this.onTap,
  });

  final int count;
  final bool liked;

  /// Null = read-only (e.g. signed out).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = liked ? AppColors.primary : p.textSecondary;
    return Tooltip(
      message: liked ? 'Remove like' : 'Like this question',
      child: AppPressable(
        onTap: onTap,
        enabled: onTap != null,
        scale: 0.9,
        borderRadius: AppRadius.brPill,
        semanticLabel: liked ? 'Unlike' : 'Like',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: liked ? p.primarySoft : Colors.transparent,
            borderRadius: AppRadius.brPill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                    liked
                        ? Icons.thumb_up_alt_rounded
                        : Icons.thumb_up_alt_outlined,
                    size: 19,
                    color: color,
                  )
                  .animate(key: ValueKey(liked), target: liked ? 1 : 0)
                  .scaleXY(
                    begin: 1,
                    end: 1.25,
                    duration: 140.ms,
                    curve: Curves.easeOut,
                  )
                  .then()
                  .scaleXY(begin: 1.25, end: 1, duration: 160.ms),
              AppSpacing.h4,
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, a) => SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.5),
                    end: Offset.zero,
                  ).animate(a),
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: Text(
                  '$count',
                  key: ValueKey(count),
                  style: AppTextStyles.label.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Replies ─────────────────────────

/// Organizer's answer: avatar, name, ⭐ Organizer, time, text.
class QaReplyBox extends StatelessWidget {
  const QaReplyBox({super.key, required this.reply, this.ribbon = false});

  final ReplyModel reply;

  /// Small ⭐ corner (pinned answer).
  final bool ribbon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = reply;
    final staff = QaLogic.isStaffReply(r);
    final box = Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: staff ? p.accentSoft : p.surfaceVariant,
        borderRadius: AppRadius.brMd,
        border: Border.all(
          color: (staff ? AppColors.accent : p.border).withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(name: r.name, size: 34),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      r.name,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                      ),
                    ),
                    if (staff)
                      SoftPill(
                        label: r.role == UserRole.organizer
                            ? 'Organizer'
                            : r.role.label,
                        color: AppColors.accent,
                        icon: Icons.star_rounded,
                      ),
                    Text(
                      '· ${_when(r.createdAt)}',
                      style: AppTextStyles.caption.copyWith(color: p.textHint),
                    ),
                  ],
                ),
                AppSpacing.v4,
                Text(
                  r.text,
                  style: AppTextStyles.body.copyWith(color: p.textPrimary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!ribbon) return box;
    return Stack(
      children: [
        box,
        Positioned(
          top: 0,
          right: 0,
          child: ClipRRect(
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(AppRadius.md),
            ),
            child: CustomPaint(
              painter: const _RibbonPainter(),
              child: const SizedBox.square(
                dimension: 30,
                child: Align(
                  alignment: Alignment(0.55, -0.55),
                  child: Icon(
                    Icons.star_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = AppColors.accent);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// "💬 3 replies | View replies" + the answer preview / the full list.
class QaRepliesSection extends StatelessWidget {
  const QaRepliesSection({
    super.key,
    required this.question,
    required this.expanded,
    required this.replies,
    required this.loading,
    required this.hasMore,
    required this.onToggle,
    required this.onMore,
    this.ribbon = false,
  });

  final QuestionModel question;
  final bool expanded;
  final List<ReplyModel> replies;
  final bool loading;
  final bool hasMore;
  final VoidCallback onToggle;
  final VoidCallback onMore;
  final bool ribbon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = question;
    final last = q.lastReply;
    final caption = AppTextStyles.caption.copyWith(color: p.textSecondary);
    final children = <Widget>[
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 15,
                color: p.textHint,
              ),
              AppSpacing.h4,
              Text(
                q.replyCount == 0
                    ? 'No replies yet'
                    : QaLogic.repliesLabel(q.replyCount),
                style: caption,
              ),
            ],
          ),
          if (q.replyCount > 0) ...[
            Container(width: 1, height: 14, color: p.border),
            InkWell(
              onTap: onToggle,
              borderRadius: AppRadius.brSm,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.xxs,
                ),
                child: Text(
                  expanded ? 'Hide replies' : 'View replies',
                  style: AppTextStyles.label.copyWith(color: AppColors.primary),
                ),
              ),
            ),
          ],
        ],
      ),
    ];
    if (expanded) {
      for (final (i, r) in replies.indexed) {
        children
          ..add(AppSpacing.v8)
          ..add(QaReplyBox(reply: r, ribbon: ribbon && i == 0).staggered(i));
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
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: onMore,
              icon: const Icon(Icons.expand_more_rounded, size: 18),
              label: const Text('Load more replies'),
            ),
          ),
        );
      }
    } else if (last != null) {
      children
        ..add(AppSpacing.v8)
        ..add(QaReplyBox(reply: last, ribbon: ribbon));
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

enum QaMenuAction { report, delete }

/// One question. Pinned = amber card with a left bar; mine (this visit)
/// = green card with a NEW chip.
class QuestionCard extends StatelessWidget {
  const QuestionCard({
    super.key,
    required this.question,
    required this.uid,
    required this.replies,
    required this.onLike,
    required this.onAction,
    this.mine = false,
  });

  final QuestionModel question;
  final String? uid;
  final bool mine;

  /// The replies area (built by the screen from the provider).
  final Widget replies;
  final VoidCallback? onLike;
  final ValueChanged<QaMenuAction> onAction;

  Widget? _menu(BuildContext context) {
    final q = question;
    final actions = [
      if (QaLogic.canReport(q, uid)) QaMenuAction.report,
      if (QaLogic.canDelete(q, uid)) QaMenuAction.delete,
    ];
    if (actions.isEmpty) return null;
    final p = context.palette;
    return PopupMenuButton<QaMenuAction>(
      tooltip: 'More',
      icon: Icon(Icons.more_vert_rounded, size: 20, color: p.textHint),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 160),
      onSelected: onAction,
      itemBuilder: (_) => [
        for (final a in actions)
          PopupMenuItem(
            value: a,
            child: Row(
              children: [
                Icon(
                  a == QaMenuAction.report
                      ? Icons.flag_outlined
                      : Icons.delete_outline_rounded,
                  size: 18,
                  color: a == QaMenuAction.delete
                      ? AppColors.error
                      : p.textSecondary,
                ),
                AppSpacing.h12,
                Text(a == QaMenuAction.report ? 'Report' : 'Delete'),
              ],
            ),
          ),
      ],
    );
  }

  Widget _trailing(BuildContext context) {
    final q = question;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        QaLikeButton(
          count: q.likes,
          liked: uid != null && q.isLikedBy(uid!),
          onTap: onLike,
        ),
        ?_menu(context),
      ],
    );
  }

  Widget _pinned(BuildContext context) {
    final p = context.palette;
    final q = question;
    return Container(
      decoration: _card(
        context,
        color: p.warningSoft,
        border: AppColors.warning.withValues(alpha: 0.45),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: AppColors.warning),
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
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.push_pin_rounded,
                            size: 18,
                            color: AppColors.error,
                          ),
                        ),
                        AppSpacing.h8,
                        Expanded(
                          child: Text(
                            q.text,
                            style: AppTextStyles.title.copyWith(
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        _trailing(context),
                      ],
                    ),
                    AppSpacing.v4,
                    Text(
                      'Asked by ${q.name} · ${_when(q.createdAt)}',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                    AppSpacing.v12,
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: replies,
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

  @override
  Widget build(BuildContext context) {
    if (question.isPinned) return _pinned(context);
    final p = context.palette;
    final q = question;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      decoration: _card(
        context,
        color: mine ? p.successSoft : null,
        border: mine ? AppColors.success.withValues(alpha: 0.35) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(imageUrl: q.photoUrl, name: q.name, size: narrow ? 36 : 44),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xxs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            q.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '· ${_when(q.createdAt)}',
                            style: AppTextStyles.caption.copyWith(
                              color: p.textHint,
                            ),
                          ),
                          if (mine)
                            const SoftPill(
                              label: 'NEW',
                              color: AppColors.success,
                            ),
                        ],
                      ),
                    ),
                    _trailing(context),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        q.text,
                        style: AppTextStyles.body.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                      AppSpacing.v8,
                      replies,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "✓ Just posted" under my new question.
class QaJustPosted extends StatelessWidget {
  const QaJustPosted({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.check_circle_rounded,
            size: 14,
            color: AppColors.success,
          ),
          AppSpacing.h4,
          Text(
            'Just posted',
            style: AppTextStyles.caption.copyWith(color: AppColors.success),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 300.ms).slideY(begin: -0.4, end: 0);
  }
}

// ───────────────────────── Composer ─────────────────────────

/// Avatar + "Ask a question..." + round Indigo send.
/// Ctrl / Cmd + Enter sends; the counter shows after 250 characters.
class QaComposer extends StatelessWidget {
  const QaComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.name,
    required this.photoUrl,
    required this.posting,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String name;
  final String? photoUrl;
  final bool posting;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, v, _) {
        final ok = QaLogic.textError(v.text) == null && !posting;
        final len = v.text.characters.length;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: AppAvatar(imageUrl: photoUrl, name: name, size: 40),
            ),
            AppSpacing.h8,
            Expanded(
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(
                    LogicalKeyboardKey.enter,
                    control: true,
                  ): () {
                    if (ok) onSend();
                  },
                  const SingleActivator(
                    LogicalKeyboardKey.enter,
                    meta: true,
                  ): () {
                    if (ok) onSend();
                  },
                },
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: !posting,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: QaLogic.textMax,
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
                    hintText: 'Ask a question...',
                    isDense: true,
                    filled: true,
                    fillColor: p.surface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.md,
                    ),
                    suffixIcon: len > 250
                        ? Padding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.md,
                            ),
                            child: Align(
                              widthFactor: 1,
                              heightFactor: 1,
                              alignment: Alignment.bottomRight,
                              child: Text(
                                '$len/${QaLogic.textMax}',
                                style: AppTextStyles.micro.copyWith(
                                  color: len >= QaLogic.textMax
                                      ? AppColors.error
                                      : p.textHint,
                                ),
                              ),
                            ),
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.brXl,
                      borderSide: BorderSide(color: p.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AppRadius.brXl,
                      borderSide: BorderSide(color: p.border),
                    ),
                    focusedBorder: const OutlineInputBorder(
                      borderRadius: AppRadius.brXl,
                      borderSide: BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AppSpacing.h8,
            Tooltip(
              message: 'Send (Ctrl + Enter)',
              child: AppPressable(
                onTap: ok ? onSend : null,
                enabled: ok,
                scale: 0.88,
                semanticLabel: 'Send question',
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: ok ? AppColors.primaryGradient : null,
                    color: ok ? null : p.surfaceVariant,
                    boxShadow: ok
                        ? [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.35),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: posting
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            Icons.send_rounded,
                            size: 20,
                            color: ok ? Colors.white : p.textHint,
                          ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ───────────────────────── Side cards, sheet ─────────────────────────

/// Web side panel: the house rules.
class QaGuidelinesCard extends StatelessWidget {
  const QaGuidelinesCard({super.key});

  static const _rules = [
    (Icons.favorite_border_rounded, 'Be respectful and stay on topic.'),
    (
      Icons.timer_outlined,
      'Up to ${QaLogic.askPerHour} questions per hour for each event.',
    ),
    (
      Icons.thumb_up_alt_outlined,
      'Like the questions you also want answered — they rise in Top.',
    ),
    (
      Icons.flag_outlined,
      'A question reported ${QaLogic.hideAt} times is hidden automatically.',
    ),
    (
      Icons.delete_outline_rounded,
      'You can delete your question until it gets a reply.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: _card(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.rule_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
              AppSpacing.h12,
              Text(
                'Q&A guidelines',
                style: AppTextStyles.title.copyWith(color: p.textPrimary),
              ),
            ],
          ),
          AppSpacing.v12,
          for (final (icon, text) in _rules)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 16, color: p.textHint),
                  AppSpacing.h8,
                  Expanded(
                    child: Text(
                      text,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Spam / Offensive / Off-topic → the chosen reason (null = closed).
Future<ReportReason?> showReportSheet(BuildContext context) =>
    AppBottomSheet.show<ReportReason>(
      context,
      title: 'Report question',
      child: Builder(
        builder: (c) {
          final p = c.palette;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Reports are anonymous. A question reported '
                '${QaLogic.hideAt} times is hidden for review.',
                style: AppTextStyles.caption.copyWith(color: p.textSecondary),
              ),
              AppSpacing.v12,
              for (final (i, r) in ReportReason.values.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.brMd,
                      side: BorderSide(color: p.border),
                    ),
                    leading: Icon(switch (r) {
                      ReportReason.spam => Icons.campaign_outlined,
                      ReportReason.offensive => Icons.report_gmailerrorred,
                      ReportReason.offTopic => Icons.not_interested_rounded,
                    }, color: AppColors.error),
                    title: Text(r.label),
                    subtitle: Text(r.hint),
                    onTap: () => Navigator.of(c).pop(r),
                  ).staggered(i),
                ),
            ],
          );
        },
      ),
    );

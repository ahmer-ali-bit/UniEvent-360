import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/enums.dart';
import '../../../core/constants/event_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../logic/approval_tracking_logic.dart';
import '../logic/event_form_logic.dart';

/// Colour + icon of each status card.
(Color, IconData) trackVisual(TrackKind k) => switch (k) {
  TrackKind.draft => (AppColors.primary, Icons.edit_note_rounded),
  TrackKind.pending => (AppColors.warning, Icons.hourglass_top_rounded),
  TrackKind.live => (AppColors.success, Icons.rocket_launch_rounded),
  TrackKind.rejected => (AppColors.error, Icons.close_rounded),
  TrackKind.changePending => (AppColors.accent, Icons.schedule_send_rounded),
  TrackKind.postponed => (AppColors.info, Icons.update_rounded),
  TrackKind.cancelled => (AppColors.error, Icons.event_busy_rounded),
  TrackKind.completed => (AppColors.roleSuperAdmin, Icons.task_alt_rounded),
};

Color _strong(BuildContext context, Color c) => context.isDark
    ? Color.lerp(c, Colors.white, 0.25)!
    : Color.lerp(c, Colors.black, 0.3)!;

/// Cover | title, date, time, venue, category (tap → student preview).
class StatusSummaryCard extends StatelessWidget {
  const StatusSummaryCard({
    super.key,
    required this.event,
    required this.onTap,
    this.coverSize = 84,
  });

  final EventModel event;
  final VoidCallback onTap;
  final double coverSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final cat = EventCategories.byId(e.category);
    final large = coverSize > 100;
    Widget meta(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        children: [
          Icon(icon, size: 15, color: p.textSecondary),
          AppSpacing.h4,
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ),
        ],
      ),
    );
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Hero(
            tag: 'cover-${e.id}',
            child: SizedBox.square(
              dimension: coverSize,
              child: e.coverUrl.isEmpty
                  ? DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        borderRadius: AppRadius.brMd,
                      ),
                      child: Icon(cat.icon, color: Colors.white, size: 32),
                    )
                  : AppNetworkImage(
                      url: e.coverUrl,
                      borderRadius: AppRadius.brMd,
                      memCacheWidth: (coverSize * 3).round(),
                    ),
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
                  style: (large ? AppTextStyles.h2 : AppTextStyles.title)
                      .copyWith(color: p.textPrimary),
                ),
                meta(
                  Icons.calendar_today_outlined,
                  large
                      ? Formatters.dateWithDay(e.startAt)
                      : Formatters.date(e.startAt),
                ),
                meta(
                  Icons.schedule_rounded,
                  Formatters.timeRange(e.startAt, e.endAt),
                ),
                meta(Icons.location_on_outlined, e.venueName),
                AppSpacing.v8,
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    AppChip(label: cat.label, color: cat.color, dense: true),
                    if (large)
                      AppChip(
                        label: EventFormLogic.levelLabel(e),
                        icon: Icons.account_balance_outlined,
                        dense: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.textHint),
        ],
      ),
    );
  }
}

/// Small breathing green dot + "Live" — the screen updates by itself.
class LiveIndicator extends StatelessWidget {
  const LiveIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    Widget dot = Container(
      width: 8,
      height: 8,
      decoration: const BoxDecoration(
        color: AppColors.success,
        shape: BoxShape.circle,
      ),
    );
    if (!AppMotion.reduced(context)) {
      dot = dot
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .fade(begin: 1, end: 0.3, duration: 900.ms);
    }
    return Tooltip(
      message: 'Updates automatically',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: context.palette.successSoft,
          borderRadius: AppRadius.brPill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            dot,
            const SizedBox(width: 5),
            Text(
              'Live',
              style: AppTextStyles.micro.copyWith(
                color: AppColors.success,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Card with an optional header row.
class StatusSection extends StatelessWidget {
  const StatusSection({
    super.key,
    required this.child,
    this.title,
    this.trailing,
  });

  final Widget child;
  final String? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = title;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (t != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    t,
                    style: AppTextStyles.title.copyWith(
                      color: context.palette.textPrimary,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            AppSpacing.v16,
          ],
          child,
        ],
      ),
    );
  }
}

/// Coloured status card: avatar, title, message, admin's reason, button.
class TrackStatusCard extends StatelessWidget {
  const TrackStatusCard({
    super.key,
    required this.kind,
    required this.event,
    required this.now,
    this.onAction,
  });

  final TrackKind kind;
  final EventModel event;
  final DateTime now;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (color, icon) = trackVisual(kind);
    final strong = _strong(context, color);
    final reason = kind == TrackKind.rejected
        ? ApprovalTracking.reason(event)
        : null;
    final label = ApprovalTracking.actionLabel(kind);
    final avatar = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: 24),
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: color.withValues(alpha: context.isDark ? 0.12 : 0.07),
        borderRadius: AppRadius.brLg,
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppMotion.reduced(context)
                  ? avatar
                  : avatar
                        .animate()
                        .scaleXY(
                          begin: 0.4,
                          end: 1,
                          duration: AppMotion.slow,
                          curve: AppMotion.bounce,
                        )
                        .fadeIn(duration: AppMotion.fast),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ApprovalTracking.title(kind, event),
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: strong,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ApprovalTracking.message(kind, event, now),
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (reason != null) ...[
            AppSpacing.v16,
            Text(
              'Reason from Admin:',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.error,
                fontWeight: FontWeight.w700,
              ),
            ),
            AppSpacing.v4,
            Text(
              '"$reason"',
              style: AppTextStyles.body.copyWith(
                color: p.textPrimary,
                fontStyle: FontStyle.italic,
                height: 1.45,
              ),
            ),
          ],
          if (label != null && onAction != null) ...[
            AppSpacing.v16,
            AppButton(
              label: label,
              icon: switch (kind) {
                TrackKind.rejected || TrackKind.draft => Icons.edit_rounded,
                TrackKind.completed => Icons.bar_chart_rounded,
                _ => Icons.visibility_outlined,
              },
              size: AppButtonSize.md,
              variant: kind == TrackKind.rejected
                  ? AppButtonVariant.danger
                  : AppButtonVariant.primary,
              color: kind == TrackKind.rejected ? null : color,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

/// "Admin Feedback" note left with a decision.
class AdminFeedbackCard extends StatelessWidget {
  const AdminFeedbackCard({super.key, required this.text, this.at});

  final String text;
  final DateTime? at;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final time = at;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: p.primarySoft,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: AppRadius.brSm,
            ),
            child: const Icon(
              Icons.chat_bubble_outline_rounded,
              color: AppColors.primary,
              size: 19,
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Admin Feedback',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                AppSpacing.v4,
                Text(
                  text,
                  style: AppTextStyles.body.copyWith(
                    color: p.textSecondary,
                    height: 1.45,
                  ),
                ),
                if (time != null) ...[
                  AppSpacing.v8,
                  Text(
                    Formatters.dateTime(time),
                    style: AppTextStyles.caption.copyWith(color: p.textHint),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Every status change, newest first. [limit] = rows shown when
/// collapsed (null = all).
class ActivityLog extends StatelessWidget {
  const ActivityLog({super.key, required this.entries, this.limit});

  final List<StatusHistoryEntry> entries;
  final int? limit;

  static Color _color(EventStatus s) => switch (s) {
    EventStatus.approved || EventStatus.completed => AppColors.success,
    EventStatus.rejected || EventStatus.cancelled => AppColors.error,
    EventStatus.postponed => AppColors.info,
    EventStatus.pending => AppColors.warning,
    EventStatus.draft => AppColors.primary,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final list = entries.reversed.toList();
    final shown = limit == null ? list : list.take(limit!).toList();
    return AnimatedSize(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.enter,
      alignment: Alignment.topCenter,
      child: Column(
        children: [
          for (var i = 0; i < shown.length; i++)
            Padding(
              padding: EdgeInsets.only(
                bottom: i < shown.length - 1 ? AppSpacing.md : 0,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 5),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: _color(shown[i].status),
                      shape: BoxShape.circle,
                    ),
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ApprovalTracking.entryTitle(shown[i]),
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          [
                            Formatters.dateTime(shown[i].at),
                            if (shown[i].byName.isNotEmpty) shown[i].byName,
                          ].join(' · '),
                          style: AppTextStyles.caption.copyWith(
                            color: p.textHint,
                          ),
                        ),
                        if (ApprovalTracking.entryNote(shown[i])
                            case final note?)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              note,
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ).staggered(i),
        ],
      ),
    );
  }
}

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
import '../logic/event_form_logic.dart';

/// "LIVE" / "PENDING" / "COMPLETED"… for an organizer's event.
class EventStatusChip extends StatelessWidget {
  const EventStatusChip({super.key, required this.event, required this.now});

  final EventModel event;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    if (event.isLiveAt(now)) {
      return const StatusBadge.custom(
        label: 'LIVE',
        color: AppColors.success,
        dense: true,
        showDot: true,
      );
    }
    final s = event.effectiveStatusAt(now);
    if (s == EventStatus.approved) {
      return const StatusBadge.custom(
        label: 'UPCOMING',
        color: AppColors.primary,
        dense: true,
      );
    }
    return StatusBadge(status: s.value, dense: true);
  }
}

/// Overview tile (design): icon square, label, animated number.
class OverviewTile extends StatelessWidget {
  const OverviewTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
  });

  final String label;
  final int? value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = value;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: AppRadius.brMd,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          AppSpacing.v8,
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.micro.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v4,
          SizedBox(
            height: 30,
            child: v == null
                ? const Center(child: SkeletonBox(width: 28, height: 20))
                : FittedBox(
                    child: AnimatedCount(
                      value: v,
                      style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Quick action card (Create / Walk-in / Volunteers).
class QuickActionCard extends StatelessWidget {
  const QuickActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
    this.filledIcon = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;

  /// Solid circle (the primary "Create Event" action).
  final bool filledIcon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: filledIcon ? color : color.withValues(alpha: 0.12),
              shape: filledIcon ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: filledIcon ? null : AppRadius.brMd,
              boxShadow: filledIcon
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Icon(icon, color: filledIcon ? Colors.white : color),
          ),
          AppSpacing.v12,
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyMedium.copyWith(
              color: p.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          AppSpacing.v4,
          Text(
            subtitle,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.micro.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// "142 booked · ⭐ 4.8 · From Rs. 500"
class EventStatLine extends StatelessWidget {
  const EventStatLine({super.key, required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    final style = AppTextStyles.caption.copyWith(color: p.textSecondary);
    Widget item(IconData icon, String text, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(text, style: style),
      ],
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          item(
            Icons.bar_chart_rounded,
            '${Formatters.number(e.counters.bookings)} booked',
            p.textSecondary,
          ),
          AppSpacing.h12,
          item(
            Icons.star_rounded,
            e.counters.ratingCount == 0
                ? 'New'
                : e.averageRating.toStringAsFixed(1),
            AppColors.gold,
          ),
          AppSpacing.h12,
          item(Icons.sell_outlined, e.priceLabel, p.textSecondary),
        ],
      ),
    );
  }
}

/// Note under rejected / pending events.
class _EventNote extends StatelessWidget {
  const _EventNote({required this.event});
  final EventModel event;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final reason = e.rejectionReason ?? e.adminFeedback;
    final (String? text, Color color) = switch (e.status) {
      EventStatus.rejected => (
        reason == null || reason.isEmpty
            ? 'Rejected — edit and resubmit'
            : 'Reason: $reason',
        AppColors.error,
      ),
      EventStatus.pending => ('Awaiting admin review', AppColors.warning),
      _ => (null, AppColors.primary),
    };
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.caption.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

Widget _thumb(EventModel e, double size) {
  final cat = EventCategories.all.where((c) => c.id == e.category).firstOrNull;
  return SizedBox.square(
    dimension: size,
    child: e.coverUrl.isEmpty
        ? Container(
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: AppRadius.brMd,
            ),
            child: Icon(cat?.icon ?? Icons.event_rounded, color: Colors.white),
          )
        : AppNetworkImage(
            url: e.coverUrl,
            borderRadius: AppRadius.brMd,
            memCacheWidth: (size * 3).round(),
          ),
  );
}

/// Phone event card: cover, info, stats, Edit | View | Reports.
class OrganizerEventCard extends StatelessWidget {
  const OrganizerEventCard({
    super.key,
    required this.event,
    required this.now,
    required this.onView,
    required this.onReports,
    this.onEdit,
  });

  final EventModel event;
  final DateTime now;
  final VoidCallback? onEdit;
  final VoidCallback onView;
  final VoidCallback onReports;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    Widget action(String label, VoidCallback? onTap) => Expanded(
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          side: BorderSide(color: p.border),
          foregroundColor: AppColors.primary,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.brSm),
        ),
        child: Text(label, maxLines: 1),
      ),
    );
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: onView,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Hero(tag: 'cover-${e.id}', child: _thumb(e, 92)),
              AppSpacing.h12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            e.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        AppSpacing.h8,
                        EventStatusChip(event: e, now: now),
                      ],
                    ),
                    AppSpacing.v4,
                    Text(
                      '${Formatters.date(e.startAt)} • '
                      '${Formatters.time(e.startAt)}',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                    Text(
                      e.venueName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                    _EventNote(event: e),
                    AppSpacing.v8,
                    EventStatLine(event: e),
                  ],
                ),
              ),
            ],
          ),
          AppSpacing.v12,
          Row(
            children: [
              if (onEdit != null) ...[action('Edit', onEdit), AppSpacing.h8],
              action('View', onView),
              AppSpacing.h8,
              action('Reports', onReports),
            ],
          ),
        ],
      ),
    );
  }
}

/// Web: events as a table with hover rows and icon actions.
class OrganizerEventsTable extends StatelessWidget {
  const OrganizerEventsTable({
    super.key,
    required this.events,
    required this.now,
    required this.onView,
    required this.onReports,
    required this.onEdit,
  });

  final List<EventModel> events;
  final DateTime now;
  final ValueChanged<EventModel> onView;
  final ValueChanged<EventModel> onReports;

  /// Null result = not editable.
  final VoidCallback? Function(EventModel e) onEdit;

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
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          decoration: BoxDecoration(
            color: p.surfaceVariant.withValues(alpha: 0.6),
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: Row(
            children: [
              Expanded(flex: 6, child: Text('Event', style: head)),
              Expanded(flex: 3, child: Text('Date', style: head)),
              Expanded(flex: 2, child: Text('Status', style: head)),
              Expanded(flex: 2, child: Text('Booked', style: head)),
              Expanded(flex: 2, child: Text('Rating', style: head)),
              Expanded(flex: 2, child: Text('Price', style: head)),
              SizedBox(width: 132, child: Text('Actions', style: head)),
            ],
          ),
        ),
        for (var i = 0; i < events.length; i++)
          _Row(
            key: ValueKey(events[i].id),
            event: events[i],
            now: now,
            onView: () => onView(events[i]),
            onReports: () => onReports(events[i]),
            onEdit: onEdit(events[i]),
          ).staggered(i),
      ],
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({
    super.key,
    required this.event,
    required this.now,
    required this.onView,
    required this.onReports,
    required this.onEdit,
  });

  final EventModel event;
  final DateTime now;
  final VoidCallback onView;
  final VoidCallback onReports;
  final VoidCallback? onEdit;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = widget.event;
    final body = AppTextStyles.body.copyWith(color: p.textPrimary);
    final edit = widget.onEdit;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onView,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: _hover ? p.surfaceVariant.withValues(alpha: 0.6) : p.surface,
            border: Border(
              bottom: BorderSide(color: p.border.withValues(alpha: 0.6)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 6,
                child: Row(
                  children: [
                    _thumb(e, 48),
                    AppSpacing.h12,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            e.venueName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              color: p.textSecondary,
                            ),
                          ),
                          _EventNote(event: e),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(Formatters.date(e.startAt), style: body),
                    Text(
                      Formatters.time(e.startAt),
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: EventStatusChip(event: e, now: widget.now),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  Formatters.number(e.counters.bookings),
                  style: body,
                ),
              ),
              Expanded(
                flex: 2,
                child: Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: AppColors.gold,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      e.counters.ratingCount == 0
                          ? '—'
                          : e.averageRating.toStringAsFixed(1),
                      style: body,
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  e.priceLabel,
                  style: body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(
                width: 132,
                child: Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: edit == null ? 'Can not edit' : 'Edit',
                      onPressed: edit,
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'View',
                      onPressed: widget.onView,
                      icon: const Icon(Icons.visibility_outlined, size: 20),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Reports',
                      onPressed: widget.onReports,
                      icon: const Icon(Icons.bar_chart_rounded, size: 20),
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

/// Draft card: cover, title, level · category, last edited, progress,
/// Resume Editing | Delete Draft.
class DraftCard extends StatelessWidget {
  const DraftCard({
    super.key,
    required this.draft,
    required this.onResume,
    required this.onDelete,
    this.deleting = false,
  });

  final EventModel draft;
  final VoidCallback onResume;
  final VoidCallback onDelete;
  final bool deleting;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = draft;
    final cat = EventCategories.all
        .where((c) => c.id == d.category)
        .firstOrNull;
    final progress = EventFormLogic.progress(d.draftStep);
    final edited = d.updatedAt ?? d.createdAt;
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: deleting ? null : onResume,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _thumb(d, 88),
                AppSpacing.h12,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.title.trim().isEmpty ? 'Untitled event' : d.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.title.copyWith(
                          color: p.textPrimary,
                        ),
                      ),
                      AppSpacing.v4,
                      Text(
                        [EventFormLogic.levelLabel(d), ?cat?.label].join(' • '),
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                      AppSpacing.v8,
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 15,
                            color: p.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              edited == null
                                  ? 'Not saved yet'
                                  : 'Last edited: '
                                        '${Formatters.relative(edited)}',
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  EventFormLogic.progressLabel(d.draftStep),
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
                AppSpacing.v8,
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: AppRadius.brPill,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: progress),
                          duration: AppMotion.of(context, AppMotion.slow),
                          curve: AppMotion.emphasized,
                          builder: (context, v, _) => LinearProgressIndicator(
                            value: v,
                            minHeight: 6,
                            color: AppColors.primary,
                            backgroundColor: p.primarySoft,
                          ),
                        ),
                      ),
                    ),
                    AppSpacing.h12,
                    Text(
                      '${(progress * 100).round()}%',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          AppSpacing.v8,
          Divider(height: 1, color: p.border),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: deleting ? null : onResume,
                    child: const Text('Resume Editing'),
                  ),
                ),
                VerticalDivider(width: 1, color: p.border),
                Expanded(
                  child: TextButton.icon(
                    onPressed: deleting ? null : onDelete,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.error,
                    ),
                    icon: deleting
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Delete Draft'),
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

/// Pick one of the organizer's active events (Walk-in / Volunteers).
Future<EventModel?> showEventPicker(
  BuildContext context, {
  required String title,
  required List<EventModel> events,
  required bool wide,
}) {
  final now = DateTime.now();
  Widget list(BuildContext ctx) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < events.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: AppCard(
            padding: const EdgeInsets.all(AppSpacing.sm),
            onTap: () => Navigator.of(ctx).pop(events[i]),
            child: Row(
              children: [
                _thumb(events[i], 52),
                AppSpacing.h12,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        events[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: ctx.palette.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        Formatters.dateTime(events[i].startAt),
                        style: AppTextStyles.caption.copyWith(
                          color: ctx.palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                EventStatusChip(event: events[i], now: now),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ).animate().fadeIn(delay: AppMotion.stagger * i).slideX(begin: 0.05),
        ),
    ],
  );
  if (!wide) {
    return AppBottomSheet.show<EventModel>(
      context,
      title: title,
      child: Builder(builder: list),
    );
  }
  return showDialog<EventModel>(
    context: context,
    builder: (ctx) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: AppTextStyles.h3.copyWith(
                  color: ctx.palette.textPrimary,
                ),
              ),
              AppSpacing.v16,
              Flexible(child: SingleChildScrollView(child: list(ctx))),
            ],
          ),
        ),
      ),
    ),
  );
}

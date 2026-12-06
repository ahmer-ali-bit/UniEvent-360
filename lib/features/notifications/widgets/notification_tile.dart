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
import '../../../core/widgets/widgets.dart';
import '../../../data/models/notification_model.dart';
import '../logic/notification_logic.dart';

/// Icon of each notification type.
abstract final class NotificationStyle {
  static IconData of(NotificationModel n) => switch (n.type) {
    NotificationTypes.bookingConfirmed => Icons.confirmation_number_rounded,
    NotificationTypes.eventReminder => Icons.notifications_active_rounded,
    NotificationTypes.leaveNow => Icons.directions_car_rounded,
    NotificationTypes.eventApproved => Icons.check_circle_outline_rounded,
    NotificationTypes.eventRejected => Icons.highlight_off_rounded,
    NotificationTypes.waitlistSlot => Icons.event_seat_rounded,
    NotificationTypes.eventPostponed => Icons.update_rounded,
    NotificationTypes.eventCancelled => Icons.event_busy_rounded,
    NotificationTypes.refundProcessed => Icons.payments_rounded,
    NotificationTypes.bookingCancelled => Icons.cancel_outlined,
    NotificationTypes.certificateReady => Icons.workspace_premium_rounded,
    NotificationTypes.roleChanged => Icons.admin_panel_settings_rounded,
    NotificationTypes.volunteerAssigned => Icons.badge_rounded,
    NotificationTypes.volunteerRemoved => Icons.person_remove_rounded,
    NotificationTypes.organizerMessage => Icons.campaign_rounded,
    NotificationTypes.newQuestion => Icons.forum_rounded,
    NotificationTypes.supportReply ||
    NotificationTypes.supportResolved => Icons.support_agent_rounded,
    _ => switch (n.category) {
      NotificationCategory.bookings => Icons.confirmation_number_rounded,
      NotificationCategory.events => Icons.event_rounded,
      NotificationCategory.reminders => Icons.alarm_rounded,
      NotificationCategory.system => Icons.notifications_rounded,
    },
  };

  /// "Leave Now" is time-critical → orange instead of Indigo.
  static bool isUrgent(NotificationModel n) =>
      n.type == NotificationTypes.leaveNow;

  static Color colorOf(NotificationModel n) =>
      isUrgent(n) ? AppColors.accent : AppColors.primary;
}

/// Rounded square icon. Unread = filled (white icon), read = soft tint.
/// ✨ Fills / empties smoothly when the item is marked read.
class NotificationIcon extends StatelessWidget {
  const NotificationIcon({super.key, required this.item, this.size = 48});

  final NotificationModel item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = NotificationStyle.colorOf(item);
    final unread = !item.isRead;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.enter,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: unread
            ? color
            : color.withValues(alpha: context.isDark ? 0.18 : 0.08),
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Icon(
        NotificationStyle.of(item),
        color: unread ? Colors.white : color,
        size: size * 0.46,
      ),
    );
  }
}

/// Phone card: white soft card, square icon, title + time, body, unread dot.
/// Unread = filled icon + bolder title; "Leave Now" = orange.
/// ✨ Swipe left → red delete background slides in; press = soft scale.
class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.item,
    required this.onTap,
    required this.onDismissed,
    this.now,
  });

  final NotificationModel item;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  /// Tests only (relative time).
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final urgent = NotificationStyle.isUrgent(item);
    final radius = CleanCard.radius;

    final card = Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: radius,
        border: context.isDark ? Border.all(color: p.border) : null,
        boxShadow: cleanShadow(context),
      ),
      child: Row(
        children: [
          NotificationIcon(item: item),
          AppSpacing.h12,
          Expanded(child: _texts(context, urgent: urgent)),
          Icon(Icons.chevron_right_rounded, color: p.textHint),
        ],
      ),
    );

    return Dismissible(
      key: ValueKey('notif-${item.id}'),
      direction: DismissDirection.endToStart,
      onUpdate: (d) {
        if (d.reached && !d.previousReached) HapticFeedback.lightImpact();
      },
      onDismissed: (_) => onDismissed(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpacing.xxl),
        decoration: BoxDecoration(color: AppColors.error, borderRadius: radius),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.white),
            SizedBox(width: AppSpacing.sm),
            Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      child: AppPressable(
        scale: 0.98,
        onTap: onTap,
        semanticLabel: '${item.title}. ${item.body}',
        child: card,
      ),
    );
  }

  Widget _texts(BuildContext context, {required bool urgent}) {
    final p = context.palette;
    final time = Formatters.relative(item.createdAt, now: now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: p.textPrimary,
                  fontWeight: item.isRead ? FontWeight.w600 : FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
            AppSpacing.h8,
            Text(
              time,
              style: AppTextStyles.caption.copyWith(
                color: urgent ? AppColors.accent : p.textSecondary,
                fontWeight: urgent ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            if (!item.isRead) ...[AppSpacing.h8, const _UnreadDot()],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          item.body,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.caption.copyWith(
            color: p.textSecondary,
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

/// Web row: hover highlight + quick actions (mark read / delete).
class NotificationWebRow extends StatefulWidget {
  const NotificationWebRow({
    super.key,
    required this.item,
    required this.onOpen,
    required this.onMarkRead,
    required this.onDelete,
  });

  final NotificationModel item;
  final VoidCallback onOpen;
  final VoidCallback onMarkRead;
  final VoidCallback onDelete;

  @override
  State<NotificationWebRow> createState() => _NotificationWebRowState();
}

class _NotificationWebRowState extends State<NotificationWebRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = widget.item;
    final urgent = NotificationStyle.isUrgent(n);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          margin: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 2,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: _hover ? p.surfaceVariant : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Row(
            children: [
              NotificationIcon(item: n, size: 44),
              AppSpacing.h16,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: p.textPrimary,
                        fontWeight: n.isRead
                            ? FontWeight.w600
                            : FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      n.body,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              AppSpacing.h16,
              SizedBox(
                width: 112,
                child: AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.fast),
                  child: _hover
                      ? Row(
                          key: const ValueKey('actions'),
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (!n.isRead)
                              IconButton(
                                tooltip: 'Mark as read',
                                onPressed: widget.onMarkRead,
                                icon: const Icon(Icons.done_all_rounded),
                                color: AppColors.primary,
                                iconSize: 20,
                              ),
                            IconButton(
                              tooltip: 'Delete',
                              onPressed: widget.onDelete,
                              icon: const Icon(Icons.delete_outline_rounded),
                              color: AppColors.error,
                              iconSize: 20,
                            ),
                          ],
                        )
                      : Row(
                          key: const ValueKey('time'),
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Flexible(
                              child: Text(
                                Formatters.relative(n.createdAt),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.caption.copyWith(
                                  color: urgent
                                      ? AppColors.accent
                                      : p.textSecondary,
                                ),
                              ),
                            ),
                            if (!n.isRead) ...[
                              AppSpacing.h8,
                              const _UnreadDot(),
                            ],
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnreadDot extends StatelessWidget {
  const _UnreadDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
    );
  }
}

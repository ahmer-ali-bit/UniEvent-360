import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/bookmark_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../discovery/logic/discovery_logic.dart';
import '../../notifications/logic/notification_logic.dart';
import '../logic/saved_logic.dart';

/// Saves / un-saves [e] from any heart or bookmark icon, with a toast
/// (and "Undo" after removing).
Future<void> toggleSaved(
  BuildContext context,
  EventModel e, {
  DateTime? now,
}) async {
  final bookmarks = context.read<BookmarkProvider?>();
  if (bookmarks == null) return;
  final remind = context.read<NotificationProvider?>()?.canRemind ?? false;
  final wasSaved = bookmarks.isSaved(e.id);
  try {
    final saved = await bookmarks.toggle(e);
    if (!context.mounted || saved == wasSaved) return;
    if (saved) {
      final soon =
          NotificationLogic.savedReminderAt(e.startAt, now ?? DateTime.now()) ==
          null;
      AppToast.show(
        context,
        remind && !soon
            ? "Saved. We'll remind you a day before."
            : 'Saved to your list',
        type: ToastType.success,
      );
    } else {
      AppToast.show(
        context,
        'Removed from saved',
        actionLabel: 'Undo',
        onAction: () => bookmarks.toggle(e).ignore(),
      );
    }
  } on AppException catch (err) {
    if (context.mounted) context.showToast(err.message, type: ToastType.error);
  }
}

// ───────────────────────── Shared pieces ─────────────────────────

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ),
      ],
    );
  }
}

/// Title, date · time, venue and price of a saved event.
class _Meta extends StatelessWidget {
  const _Meta({required this.event, required this.user});
  final EventModel event;
  final UserModel? user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = event;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          e.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.title.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w700,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 6),
        _Line(
          Icons.calendar_today_outlined,
          '${Formatters.shortDate(e.startAt)} • ${Formatters.time(e.startAt)}',
        ),
        const SizedBox(height: 4),
        _Line(Icons.location_on_outlined, e.venueName),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SoftPill(
              label: DiscoveryLogic.priceLabel(user, e),
              color: AppColors.primary,
            ),
            if (SavedLogic.manyPrices(user, e))
              Text(
                'onwards',
                style: AppTextStyles.caption.copyWith(color: p.textHint),
              ),
            if (e.status == EventStatus.postponed)
              const SoftPill(
                label: 'Postponed',
                icon: Icons.update_rounded,
                color: AppColors.warning,
              ),
          ],
        ),
      ],
    );
  }
}

/// Reminder / live / countdown pill.
class ReminderPill extends StatelessWidget {
  const ReminderPill({
    super.key,
    required this.event,
    required this.now,
    required this.canRemind,
  });

  final EventModel event;
  final DateTime now;
  final bool canRemind;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = SavedLogic.pill(event, now, canRemind: canRemind);
    final (IconData icon, Color color) = switch (tone) {
      PillTone.reminder => (
        Icons.notifications_active_rounded,
        const Color(0xFFB45309),
      ),
      PillTone.live => (Icons.sensors_rounded, AppColors.success),
      PillTone.soon => (Icons.schedule_rounded, AppColors.accent),
      PillTone.neutral => (Icons.event_rounded, AppColors.primary),
    };
    return SoftPill(
      label: label,
      icon: icon,
      color: color,
      background: tone == PillTone.reminder ? AppColors.warningLight : null,
    );
  }
}

/// Book Now / Booked / Sold Out … button of a card.
class SavedActionButton extends StatelessWidget {
  const SavedActionButton({
    super.key,
    required this.action,
    required this.onPressed,
  });

  final SavedAction action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final (IconData? icon, Color color, bool soft) = switch (action) {
      SavedAction.book => (null, AppColors.primary, false),
      SavedAction.booked => (Icons.check_rounded, AppColors.success, true),
      SavedAction.pay => (null, AppColors.accent, false),
      SavedAction.soldOut => (null, AppColors.error, true),
      SavedAction.restricted => (
        Icons.lock_outline_rounded,
        AppColors.warning,
        true,
      ),
      SavedAction.unavailable => (
        Icons.delete_outline_rounded,
        AppColors.error,
        true,
      ),
      _ => (null, AppColors.primary, true),
    };
    return PillButton(
      label: action.label,
      icon: icon,
      color: color,
      style: soft ? PillButtonStyle.soft : PillButtonStyle.filled,
      height: 38,
      onPressed: action.disabled ? null : onPressed,
    );
  }
}

/// Plays a shrink + fade before the card is removed.
class _Leaving extends StatefulWidget {
  const _Leaving({required this.leaving, required this.child});
  final bool leaving;
  final Widget child;

  @override
  State<_Leaving> createState() => _LeavingState();
}

class _LeavingState extends State<_Leaving>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.normal,
    value: 1,
  );
  late final Animation<double> _a = CurvedAnimation(
    parent: _c,
    curve: AppMotion.exit,
  );

  @override
  void didUpdateWidget(_Leaving old) {
    super.didUpdateWidget(old);
    if (widget.leaving != old.leaving) {
      widget.leaving ? _c.reverse() : _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: _a,
    alignment: Alignment.topCenter,
    child: FadeTransition(
      opacity: _a,
      child: ScaleTransition(
        scale: Tween(begin: 0.92, end: 1.0).animate(_a),
        child: widget.child,
      ),
    ),
  );
}

/// Shared state of both saved cards: the heart plays the leave animation,
/// then removes (it comes back if removing fails).
mixin _RemovableCard<T extends StatefulWidget> on State<T> {
  bool leaving = false;

  Future<void> removeWith(Future<void> Function() onRemove) async {
    setState(() => leaving = true);
    await Future<void>.delayed(AppMotion.of(context, AppMotion.normal));
    await onRemove();
    if (mounted) setState(() => leaving = false);
  }
}

// ───────────────────────── Phone card ─────────────────────────

/// Phone: image left, details right, reminder + heart + button below.
class SavedEventCard extends StatefulWidget {
  const SavedEventCard({
    super.key,
    required this.item,
    required this.user,
    required this.now,
    required this.canRemind,
    required this.onOpen,
    required this.onAction,
    required this.onRemove,
  });

  final SavedItem item;
  final UserModel? user;
  final DateTime now;
  final bool canRemind;
  final VoidCallback onOpen;
  final VoidCallback onAction;
  final Future<void> Function() onRemove;

  @override
  State<SavedEventCard> createState() => _SavedEventCardState();
}

class _SavedEventCardState extends State<SavedEventCard>
    with _RemovableCard<SavedEventCard> {
  @override
  Widget build(BuildContext context) {
    final e = widget.item.event!;
    final action = SavedLogic.action(widget.item, widget.user, widget.now);
    return _Leaving(
      leaving: leaving,
      child: CleanCard(
        onTap: widget.onOpen,
        semanticLabel: e.title,
        child: LayoutBuilder(
          builder: (context, c) {
            final img = (c.maxWidth * 0.34).clamp(92.0, 150.0);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppNetworkImage(
                      url: e.coverUrl,
                      width: img,
                      height: 116,
                      borderRadius: BorderRadius.circular(18),
                      memCacheWidth: 400,
                    ),
                    AppSpacing.h12,
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: _Meta(event: e, user: widget.user),
                      ),
                    ),
                  ],
                ),
                AppSpacing.v12,
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ReminderPill(
                          event: e,
                          now: widget.now,
                          canRemind: widget.canRemind,
                        ),
                      ),
                    ),
                    AnimatedBookmarkButton(
                      isActive: !leaving,
                      style: BookmarkStyle.heart,
                      size: 24,
                      onChanged: leaving
                          ? null
                          : (_) => removeWith(widget.onRemove),
                    ),
                    AppSpacing.h4,
                    SavedActionButton(
                      action: action,
                      onPressed: widget.onAction,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ───────────────────────── Web card ─────────────────────────

/// Web / tablet grid card: image on top with a floating heart.
class SavedGridCard extends StatefulWidget {
  const SavedGridCard({
    super.key,
    required this.item,
    required this.user,
    required this.now,
    required this.canRemind,
    required this.onOpen,
    required this.onAction,
    required this.onRemove,
  });

  final SavedItem item;
  final UserModel? user;
  final DateTime now;
  final bool canRemind;
  final VoidCallback onOpen;
  final VoidCallback onAction;
  final Future<void> Function() onRemove;

  @override
  State<SavedGridCard> createState() => _SavedGridCardState();
}

class _SavedGridCardState extends State<SavedGridCard>
    with _RemovableCard<SavedGridCard> {
  @override
  Widget build(BuildContext context) {
    final e = widget.item.event!;
    final action = SavedLogic.action(widget.item, widget.user, widget.now);
    return _Leaving(
      leaving: leaving,
      child: CleanCard(
        onTap: widget.onOpen,
        semanticLabel: e.title,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppNetworkImage(
                    url: e.coverUrl,
                    borderRadius: BorderRadius.circular(18),
                    memCacheWidth: 700,
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: AnimatedBookmarkButton(
                      isActive: !leaving,
                      style: BookmarkStyle.heart,
                      size: 20,
                      backgroundColor: Colors.white,
                      onChanged: leaving
                          ? null
                          : (_) => removeWith(widget.onRemove),
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.v12,
            _Meta(event: e, user: widget.user),
            AppSpacing.v16,
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ReminderPill(
                      event: e,
                      now: widget.now,
                      canRemind: widget.canRemind,
                    ),
                  ),
                ),
                AppSpacing.h8,
                SavedActionButton(action: action, onPressed: widget.onAction),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Past ─────────────────────────

/// "Past & unavailable" header that opens / closes the section.
class PastHeader extends StatelessWidget {
  const PastHeader({
    super.key,
    required this.count,
    required this.open,
    required this.onTap,
  });

  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            children: [
              Text(
                'Past & unavailable',
                style: AppTextStyles.title.copyWith(color: p.textPrimary),
              ),
              AppSpacing.h8,
              SoftPill(label: '$count', color: p.textSecondary),
              const Spacer(),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: AppMotion.of(context, AppMotion.normal),
                curve: AppMotion.enter,
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact grey row of an ended / cancelled / gone saved event.
class PastSavedTile extends StatelessWidget {
  const PastSavedTile({
    super.key,
    required this.item,
    required this.onOpen,
    required this.onRemove,
  });

  final SavedItem item;
  final VoidCallback? onOpen;
  final VoidCallback onRemove;

  static const List<double> _grey = [
    0.33, 0.33, 0.33, 0, 0, //
    0.33, 0.33, 0.33, 0, 0, //
    0.33, 0.33, 0.33, 0, 0, //
    0, 0, 0, 1, 0, //
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final b = item.bookmark;
    return CleanCard(
      onTap: onOpen,
      semanticLabel: b.title,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          ColorFiltered(
            colorFilter: const ColorFilter.matrix(_grey),
            child: AppNetworkImage(
              url: item.event?.coverUrl ?? b.coverUrl,
              width: 52,
              height: 52,
              borderRadius: BorderRadius.circular(14),
              memCacheWidth: 160,
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.event?.title ?? b.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  SavedLogic.pastLabel(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: p.textHint),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: onRemove,
            icon: Icon(Icons.close_rounded, color: p.textHint, size: 20),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Empty ─────────────────────────

/// Dashed empty state: nothing saved, or nothing for this chip.
class SavedEmpty extends StatelessWidget {
  const SavedEmpty({super.key, required this.filter, required this.onAction});

  final SavedFilter filter;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final all = filter == SavedFilter.all;
    final (String title, String message) = all
        ? ('No bookmarks yet.', 'Save events to see them here')
        : (
            'Nothing for ${filter.label.toLowerCase()}.',
            'None of your saved events fall in this range.',
          );
    return DashedBox(
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: p.primarySoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bookmark_border_rounded,
              size: 34,
              color: AppColors.primary,
            ),
          ),
          AppSpacing.v16,
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v4,
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
          AppSpacing.v20,
          PillButton(
            label: all ? 'Explore events' : 'Show all',
            icon: all ? Icons.explore_outlined : null,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}

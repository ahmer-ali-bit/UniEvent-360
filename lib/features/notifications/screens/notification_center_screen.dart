import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/router/route_open.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/notification_model.dart';
import '../../../providers/notification_provider.dart';
import '../../auth/logic/auth_error_text.dart';
import '../logic/notification_logic.dart';
import '../widgets/notification_tile.dart';

/// Screen #12 — Notification Center (M03).
///
/// Phone: "Mark all read", pill filters with unread counts, soft cards
/// grouped by day (Today / Yesterday / …), swipe left to delete (with
/// Undo), pull to refresh, load more, empty state "No notifications yet".
/// Web: "Inbox." headline + filters + actions on the left, a grouped hover
/// list on the right (quick "mark read" / "delete", Shift+R = mark all).
class NotificationCenterScreen extends StatefulWidget {
  const NotificationCenterScreen({super.key});

  @override
  State<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  late final NotificationProvider _n = context.read<NotificationProvider>();

  /// Null = All.
  NotificationCategory? _filter;

  void _open(NotificationModel item) {
    HapticFeedback.selectionClick();
    unawaited(_n.markRead(item).catchError((Object _) {}));
    final route = NotificationLogic.safeRoute(item.route);
    if (route != null) context.openRoute(route);
  }

  void _remove(NotificationModel item) {
    _n.remove(item);
    AppToast.show(
      context,
      'Notification deleted',
      actionLabel: 'Undo',
      onAction: () => _n.undoRemove(item.id),
      duration: NotificationProvider.undoWindow,
    );
  }

  Future<void> _markAll() async {
    HapticFeedback.lightImpact();
    try {
      await _n.markAllRead();
      if (mounted) context.showToast("You're all caught up!");
    } catch (e, st) {
      if (mounted) {
        context.showToast(authErrorText(e, st), type: ToastType.error);
      }
    }
  }

  Future<void> _clearAll() async {
    final ok = await AppDialog.destructive(
      context,
      title: 'Clear all notifications?',
      message: 'This removes every notification from this list.',
      confirmLabel: 'Clear all',
    );
    if (!ok || !mounted) return;
    try {
      await _n.clearAll();
    } catch (e, st) {
      if (mounted) {
        context.showToast(authErrorText(e, st), type: ToastType.error);
      }
    }
  }

  Future<void> _debug(String action) async {
    if (action == 'reminder') {
      await _n.debugScheduleTestReminder();
      if (mounted) context.showToast('Reminder in 1 minute — close the app');
    } else {
      await _n.debugSendTestNotification();
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = context.watch<NotificationProvider>();
    // Web: "Mark all read" + "Clear all" live in the sidebar.
    final wide =
        MediaQuery.sizeOf(context).width >= 900 ||
        WebFrameScope.active(context);
    final list = NotificationLogic.filter(n.items, _filter);
    return Scaffold(
      appBar: AppAppBar(
        title: 'Notifications',
        actions: [
          if (!wide)
            TextButton(
              onPressed: n.unreadCount > 0 ? _markAll : null,
              child: const Text('Mark all read'),
            ),
          if (!wide || kDebugMode)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (v) => v == 'clear' ? _clearAll() : _debug(v),
              itemBuilder: (_) => [
                if (!wide)
                  const PopupMenuItem(value: 'clear', child: Text('Clear all')),
                if (kDebugMode) ...const [
                  PopupMenuItem(
                    value: 'test',
                    child: Text('Debug: send test notification'),
                  ),
                  PopupMenuItem(
                    value: 'reminder',
                    child: Text('Debug: test reminder (1 min)'),
                  ),
                ],
              ],
            ),
        ],
      ),
      body: SafeArea(top: false, child: wide ? _web(n, list) : _phone(n, list)),
    );
  }

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(NotificationProvider n, List<NotificationModel> list) {
    return Column(
      children: [
        PillChipBar<NotificationCategory?>(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          selected: _filter,
          onSelected: (c) => setState(() => _filter = c),
          choices: [
            for (final c in <NotificationCategory?>[
              null,
              ...NotificationCategory.values,
            ])
              PillChoice(
                c,
                c?.label ?? 'All',
                count: NotificationLogic.unread(
                  NotificationLogic.filter(n.items, c),
                ),
              ),
          ],
        ),
        if (n.permissionGranted == false)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: InfoBanner(
              type: BannerType.warning,
              title: 'Notifications are off',
              message:
                  'Turn them on to get reminders even when the app is '
                  'closed.',
              actionLabel: 'Turn on',
              onAction: n.openSystemSettings,
            ),
          ),
        Expanded(child: _phoneBody(n, list)),
      ],
    );
  }

  Widget _phoneBody(NotificationProvider n, List<NotificationModel> list) {
    if (n.loading && n.items.isEmpty) return const ShimmerList(itemCount: 6);
    if (n.error != null && n.items.isEmpty) {
      return Center(
        child: ErrorState(
          message: authErrorText(n.error!),
          onRetry: () => n.refresh().catchError((Object _) {}),
        ),
      );
    }
    final rows = NotificationLogic.withDayHeaders(list, DateTime.now());
    return RefreshIndicator(
      onRefresh: () => n.refresh().catchError((Object _) {}),
      child: list.isEmpty
          ? LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight),
                  child: Center(child: _EmptyBell(filter: _filter)),
                ),
              ),
            )
          : NotificationListener<ScrollNotification>(
              onNotification: (s) {
                if (s.metrics.extentAfter < 300) {
                  unawaited(n.loadMore().catchError((Object _) {}));
                }
                return false;
              },
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                itemCount: rows.length + 1,
                itemBuilder: (context, i) {
                  if (i == rows.length) {
                    return n.loadingMore
                        ? const Padding(
                            padding: EdgeInsets.all(AppSpacing.lg),
                            child: Center(child: AppLoader(size: 24)),
                          )
                        : const _SwipeHint();
                  }
                  final row = rows[i];
                  final Widget child = row is NotificationModel
                      ? Padding(
                          key: ValueKey(row.id),
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: NotificationTile(
                            item: row,
                            onTap: () => _open(row),
                            onDismissed: () => _remove(row),
                          ),
                        )
                      : _DayHeader(row as String);
                  return i < 12 ? child.staggered(i) : child;
                },
              ),
            ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(NotificationProvider n, List<NotificationModel> list) {
    final all = n.items;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyR, shift: true): () {
          if (n.unreadCount > 0) _markAll();
        },
      },
      child: Focus(
        autofocus: true,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 260,
                    child: SingleChildScrollView(
                      child: _WebSidebar(
                        all: all,
                        filter: _filter,
                        onFilter: (c) => setState(() => _filter = c),
                        onMarkAll: n.unreadCount > 0 ? _markAll : null,
                        onClearAll: all.isEmpty ? null : _clearAll,
                        permissionOff: n.permissionGranted == false,
                        onTurnOn: n.openSystemSettings,
                      ),
                    ),
                  ),
                  AppSpacing.h24,
                  Expanded(child: _webList(n, list)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _webList(NotificationProvider n, List<NotificationModel> list) {
    final p = context.palette;
    final unread = NotificationLogic.unread(list);
    Widget body;
    if (n.loading && n.items.isEmpty) {
      body = const ShimmerList(itemCount: 6);
    } else if (n.error != null && n.items.isEmpty) {
      body = Center(
        child: ErrorState(
          message: authErrorText(n.error!),
          onRetry: () => n.refresh().catchError((Object _) {}),
        ),
      );
    } else if (list.isEmpty) {
      body = Center(
        child: SingleChildScrollView(child: _EmptyBell(filter: _filter)),
      );
    } else {
      final rows = NotificationLogic.withDayHeaders(list, DateTime.now());
      body = ListView.builder(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        itemCount: rows.length + (n.hasMore ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == rows.length) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Center(
                child: n.loadingMore
                    ? const AppLoader(size: 24)
                    : AppButton(
                        label: 'Load older',
                        variant: AppButtonVariant.text,
                        size: AppButtonSize.sm,
                        fullWidth: false,
                        onPressed: () => n.loadMore().catchError((Object _) {}),
                      ),
              ),
            );
          }
          final row = rows[i];
          final Widget child = row is NotificationModel
              ? NotificationWebRow(
                  key: ValueKey(row.id),
                  item: row,
                  onOpen: () => _open(row),
                  onMarkRead: () =>
                      unawaited(n.markRead(row).catchError((Object _) {})),
                  onDelete: () => _remove(row),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  child: _DayHeader(row as String),
                );
          return i < 14 ? child.staggered(i) : child;
        },
      );
    }

    return Container(
      decoration: _cardDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _filter == null
                        ? 'All notifications'
                        : '${_filter!.label} notifications',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.title.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (unread > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(40),
                    ),
                    child: Text(
                      '$unread unread',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: p.border.withValues(alpha: 0.4)),
          Expanded(child: body),
        ],
      ),
    );
  }
}

// ───────────────────────── Web sidebar ─────────────────────────

class _WebSidebar extends StatelessWidget {
  const _WebSidebar({
    required this.all,
    required this.filter,
    required this.onFilter,
    required this.onMarkAll,
    required this.onClearAll,
    required this.permissionOff,
    required this.onTurnOn,
  });

  final List<NotificationModel> all;
  final NotificationCategory? filter;
  final ValueChanged<NotificationCategory?> onFilter;
  final VoidCallback? onMarkAll;
  final VoidCallback? onClearAll;
  final bool permissionOff;
  final VoidCallback onTurnOn;

  static IconData _icon(NotificationCategory? c) => switch (c) {
    null => Icons.all_inbox_rounded,
    NotificationCategory.bookings => Icons.confirmation_number_outlined,
    NotificationCategory.events => Icons.event_outlined,
    NotificationCategory.reminders => Icons.alarm_rounded,
    NotificationCategory.system => Icons.settings_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final unread = NotificationLogic.unread(all);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            0,
            AppSpacing.xs,
            AppSpacing.lg,
          ),
          child: TwoToneTitle(
            main: 'Inbox',
            soft: unread == 0 ? 'all read.' : '$unread new.',
            size: 26,
          ),
        ),
        Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: _cardDecoration(context),
          child: Column(
            children: [
              for (final c in <NotificationCategory?>[
                null,
                ...NotificationCategory.values,
              ])
                _FilterRow(
                  icon: _icon(c),
                  label: c?.label ?? 'All',
                  unread: NotificationLogic.unread(
                    NotificationLogic.filter(all, c),
                  ),
                  selected: filter == c,
                  onTap: () => onFilter(c),
                ),
            ],
          ),
        ),
        AppSpacing.v16,
        Tooltip(
          message: 'Shift + R',
          child: PillButton(
            label: 'Mark all read',
            icon: Icons.done_all_rounded,
            height: 44,
            expand: true,
            onPressed: onMarkAll,
          ),
        ),
        AppSpacing.v8,
        AppButton(
          label: 'Clear all',
          icon: Icons.delete_sweep_outlined,
          variant: AppButtonVariant.text,
          size: AppButtonSize.md,
          color: AppColors.error,
          onPressed: onClearAll,
        ),
        if (permissionOff) ...[
          AppSpacing.v16,
          InfoBanner(
            type: BannerType.warning,
            title: 'Notifications are off',
            message: 'Turn them on to get reminders.',
            actionLabel: 'Turn on',
            onAction: onTurnOn,
          ),
        ],
      ],
    );
  }
}

class _FilterRow extends StatefulWidget {
  const _FilterRow({
    required this.icon,
    required this.label,
    required this.unread,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int unread;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_FilterRow> createState() => _FilterRowState();
}

class _FilterRowState extends State<_FilterRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sel = widget.selected;
    final fg = sel ? AppColors.primary : p.textPrimary;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: sel
                ? p.primarySoft
                : _hover
                ? p.surfaceVariant
                : Colors.transparent,
            borderRadius: BorderRadius.circular(40),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 20, color: fg),
              AppSpacing.h12,
              Expanded(
                child: Text(
                  widget.label,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: fg,
                    fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (widget.unread > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: sel ? AppColors.primary : p.surfaceVariant,
                    borderRadius: BorderRadius.circular(40),
                  ),
                  child: Text(
                    widget.unread > 99 ? '99+' : '${widget.unread}',
                    style: AppTextStyles.caption.copyWith(
                      color: sel ? Colors.white : p.textSecondary,
                      fontWeight: FontWeight.w700,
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

// ───────────────────────── Pieces ─────────────────────────

/// Soft white card (radius 24, soft shadow; thin border in dark mode).
BoxDecoration _cardDecoration(BuildContext context) {
  final p = context.palette;
  return BoxDecoration(
    color: p.surface,
    borderRadius: CleanCard.radius,
    border: context.isDark ? Border.all(color: p.border) : null,
    boxShadow: cleanShadow(context),
  );
}

/// "TODAY" / "YESTERDAY" / … above a group of notifications.
class _DayHeader extends StatelessWidget {
  const _DayHeader(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Text(
        label.toUpperCase(),
        style: AppTextStyles.micro.copyWith(
          color: p.textHint,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

/// Design: "← Swipe left on a notification to delete" under the list.
/// ✨ The hand nudges left in a loop.
class _SwipeHint extends StatelessWidget {
  const _SwipeHint();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget hand = Icon(Icons.swipe_left_rounded, color: p.textHint, size: 22);
    if (!AppMotion.reduced(context)) {
      hand = hand
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .moveX(begin: 4, end: -6, duration: 900.ms, curve: Curves.easeInOut);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          hand,
          AppSpacing.h12,
          Flexible(
            child: Text(
              'Swipe left on a notification to delete',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Design empty state: soft circle with a bell and two sparkles.
/// ✨ The bell gently swings, the sparkles twinkle.
class _EmptyBell extends StatelessWidget {
  const _EmptyBell({required this.filter});

  final NotificationCategory? filter;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = AppMotion.reduced(context);
    Widget bell = Icon(
      Icons.notifications_none_rounded,
      size: 72,
      color: AppColors.primary.withValues(alpha: 0.55),
    );
    Widget sparkle(double size) => Icon(
      Icons.auto_awesome_rounded,
      size: size,
      color: AppColors.primary.withValues(alpha: 0.35),
    );
    Widget s1 = sparkle(18), s2 = sparkle(14);
    if (!reduced) {
      bell = bell
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .rotate(
            begin: -0.03,
            end: 0.03,
            duration: 1400.ms,
            curve: Curves.easeInOut,
          );
      s1 = s1
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .fadeOut(duration: 1100.ms, curve: Curves.easeInOut);
      s2 = s2
          .animate(onPlay: (c) => c.repeat(reverse: true), delay: 500.ms)
          .fadeOut(duration: 900.ms, curve: Curves.easeInOut);
    }
    final title = filter == null
        ? 'No notifications yet'
        : 'No ${filter!.label.toLowerCase()} notifications';
    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 190,
            height: 150,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.primarySoft,
                  ),
                ),
                bell,
                Positioned(left: 4, top: 14, child: s1),
                Positioned(right: 6, top: 64, child: s2),
              ],
            ),
          ),
          AppSpacing.v20,
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.title.copyWith(color: p.textPrimary),
          ),
          AppSpacing.v8,
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Text(
              "You're all caught up! Check back later for updates.",
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(color: p.textSecondary),
            ),
          ),
        ],
      ),
    );
    return reduced ? content : content.fadeInUp();
  }
}

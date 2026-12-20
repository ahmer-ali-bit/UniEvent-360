import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/inventory_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/inventory_provider.dart';
import '../../events/widgets/dashboard_widgets.dart';
import '../widgets/inventory_widgets.dart';

/// M20 — Inventory Dashboard: the Bookings tab (pick a live event) or one
/// event (`/o/event/:id/inventory`).
class InventoryScreen extends StatelessWidget {
  const InventoryScreen({super.key, this.eventId});

  final String? eventId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => InventoryProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<InventoryRepository?>(),
        events: c.read<EventRepository>(),
        eventId: eventId,
      )..start(),
      child: const _InventoryView(),
    );
  }
}

class _InventoryView extends StatefulWidget {
  const _InventoryView();

  @override
  State<_InventoryView> createState() => _InventoryViewState();
}

class _InventoryViewState extends State<_InventoryView> {
  InventoryProvider get _inv => context.read<InventoryProvider>();

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _pick(bool wide) async {
    final inv = _inv;
    if (!inv.isTab || inv.events.length < 2) return;
    final picked = await showEventPicker(
      context,
      title: 'Show inventory for…',
      events: inv.events,
      wide: wide,
    );
    if (picked != null && mounted) await inv.select(picked.id);
  }

  Future<void> _open(String Function(String id) path) async {
    final e = _inv.event;
    if (e == null) return;
    await context.push(path(e.id), extra: e);
    if (mounted) await _inv.refreshCounts();
  }

  void _walkIn() {
    final (ok, why) = _inv.walkIn;
    if (!ok) {
      if (why != null) context.showToast(why, type: ToastType.info);
      return;
    }
    _open(RouteNames.organizerWalkIn);
  }

  void _bookings() => _open(RouteNames.organizerEventBookings);

  Future<void> _payments() async {
    await context.push(RouteNames.organizerPayments);
    if (mounted) await _inv.refreshCounts();
  }

  Future<void> _toggleOnline(bool on) async {
    final ok = await AppDialog.confirm(
      context,
      title: on ? 'Resume online booking?' : 'Pause online booking?',
      message: on
          ? 'Students can book this event in the app again.'
          : 'Students can no longer book in the app. Walk-in sales at the '
                'venue continue and existing tickets stay valid.',
      confirmLabel: on ? 'Resume' : 'Pause',
      icon: on ? Icons.wifi_rounded : Icons.wifi_off_rounded,
      color: on ? AppColors.success : AppColors.warning,
    );
    if (!ok || !mounted) return;
    try {
      await _inv.setOnline(on);
      if (mounted) {
        context.showToast(
          on ? 'Online booking resumed' : 'Online booking paused',
          type: ToastType.success,
        );
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      text,
      style: AppTextStyles.title.copyWith(color: context.palette.textPrimary),
    ),
  );

  Widget _eventTile(InventoryProvider inv, EventModel e, bool wide) {
    final tile = InventoryEventTile(
      event: e,
      now: inv.now,
      onTap: inv.isTab && inv.events.length > 1 ? () => _pick(wide) : null,
    );
    if (!inv.isTab || inv.events.length < 2) return tile;
    return Tooltip(message: 'Switch event', child: tile);
  }

  Widget _overview(InventoryProvider inv) => _ringCard(inv, [
    InventoryFigure(
      icon: Icons.event_seat_outlined,
      label: 'Total Capacity',
      value: inv.capacity,
      color: AppColors.primary,
    ),
    InventoryFigure(
      icon: Icons.person_outline_rounded,
      label: 'Sold',
      value: inv.sold,
      color: AppColors.success,
    ),
    InventoryFigure(
      icon: Icons.timelapse_rounded,
      label: inv.held > 0 ? 'Available (${inv.held} held)' : 'Available',
      value: inv.available,
      color: AppColors.info,
    ),
  ]);

  /// Web: the KPI row already shows the totals, so the ring card splits
  /// sales by channel instead.
  Widget _channels(InventoryProvider inv) => _ringCard(inv, [
    InventoryFigure(
      icon: Icons.language_rounded,
      label: 'Sold Online',
      value: inv.onlineSold,
      color: AppColors.primary,
    ),
    InventoryFigure(
      icon: Icons.storefront_outlined,
      label: 'Sold at Counter',
      value: inv.walkInSold,
      color: AppColors.success,
    ),
    InventoryFigure(
      icon: Icons.hourglass_top_rounded,
      label: 'Held for Waitlist',
      value: inv.held,
      color: AppColors.accent,
    ),
  ]);

  Widget _ringCard(InventoryProvider inv, List<Widget> items) {
    final figures = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, f) in items.indexed) ...[if (i > 0) AppSpacing.v12, f],
      ],
    );
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth < 300
            ? Column(
                children: [
                  SoldRing(ratio: inv.ratio, size: 112),
                  AppSpacing.v16,
                  figures,
                ],
              )
            : Row(
                children: [
                  SoldRing(ratio: inv.ratio),
                  AppSpacing.h24,
                  Expanded(child: figures),
                ],
              ),
      ),
    );
  }

  List<Widget> _tiers(InventoryProvider inv) => [
    for (final (i, t) in inv.tiers.indexed) ...[
      if (i > 0) AppSpacing.v12,
      TierInventoryCard(
        key: ValueKey(t.tierId),
        inventory: t,
        index: i,
      ).staggered(i),
    ],
  ];

  Widget? _online(InventoryProvider inv, EventModel e) {
    if (e.bookingMode != BookingMode.both) return null;
    final p = context.palette;
    final on = e.onlineBookingEnabled;
    return CleanCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(Icons.language_rounded, color: p.textSecondary),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Online Booking',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  on
                      ? 'Students can book in the app'
                      : 'Paused — walk-in sales only',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
          if (inv.switching)
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Switch.adaptive(
              value: on,
              activeTrackColor: AppColors.success,
              onChanged: _toggleOnline,
            ),
        ],
      ),
    );
  }

  Widget _waitlist(InventoryProvider inv) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.people_outline_rounded,
                size: 20,
                color: AppColors.primary,
              ),
              AppSpacing.h8,
              Flexible(
                child: Text(
                  'Waitlist',
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          AppSpacing.v8,
          switch (inv.waitlist) {
            final n? => AnimatedCount(
              value: n,
              style: AppTextStyles.h2.copyWith(color: p.textPrimary),
            ),
            null => const SkeletonBox(width: 40, height: 28),
          },
          Text(
            'in the queue',
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _walkInButton(InventoryProvider inv) {
    final (ok, why) = inv.walkIn;
    return Tooltip(
      message: ok ? 'Sell a ticket at the counter' : why ?? '',
      child: PillButton(
        label: 'Issue Walk-in Ticket',
        icon: Icons.add_rounded,
        expand: true,
        height: 48,
        onPressed: ok ? _walkIn : null,
      ),
    );
  }

  Widget _quickActions(InventoryProvider inv) {
    final why = inv.walkIn.$2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Quick Actions'),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _walkInButton(inv),
                    AppSpacing.v12,
                    PillButton(
                      label: 'View All Bookings',
                      icon: Icons.list_alt_rounded,
                      style: PillButtonStyle.soft,
                      expand: true,
                      height: 48,
                      onPressed: _bookings,
                    ),
                  ],
                ),
              ),
              AppSpacing.h12,
              Expanded(flex: 2, child: _waitlist(inv)),
            ],
          ),
        ),
        if (why != null) ...[
          AppSpacing.v8,
          Text(
            why,
            style: AppTextStyles.caption.copyWith(
              color: context.palette.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  Widget? _verify(InventoryProvider inv) {
    final n = inv.toVerify;
    if (!inv.isTab || n == null) return null;
    final p = context.palette;
    return CleanCard(
      onTap: _payments,
      semanticLabel: 'Verify payments',
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: (n > 0 ? AppColors.accent : AppColors.success).withValues(
                alpha: 0.12,
              ),
              borderRadius: AppRadius.brMd,
            ),
            child: Icon(
              n > 0 ? Icons.receipt_long_rounded : Icons.verified_outlined,
              color: n > 0 ? AppColors.accent : AppColors.success,
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Verify payments ($n)',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  n > 0
                      ? 'Live-mode proofs waiting for you'
                      : 'All caught up · payout accounts',
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.textHint),
        ],
      ),
    );
  }

  /// Error / loading / empty, or null when the event is ready.
  Widget? _state(InventoryProvider inv) {
    if (!inv.isAvailable) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'Inventory unavailable',
        message: 'Sign in with a real organizer account to manage tickets.',
      );
    }
    if (inv.error case final err?) {
      return ErrorState(message: err.message, onRetry: inv.refresh);
    }
    if (inv.isEmpty) {
      return EmptyState(
        icon: Icons.event_available_outlined,
        title: 'No live events',
        message: 'Approved and postponed events show their tickets here.',
        actionLabel: 'Create Event',
        onAction: () => context.go(RouteNames.organizerCreate),
      );
    }
    if (inv.loading || inv.event == null) {
      return const ShimmerList(
        itemCount: 4,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    return null;
  }

  Widget _switcher(Widget child, Object key) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 300),
    switchInCurve: Curves.easeOutCubic,
    child: KeyedSubtree(key: ValueKey(key), child: child),
  );

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(InventoryProvider inv) {
    final state = _state(inv);
    final e = inv.event;
    final List<Widget> body;
    if (state != null || e == null) {
      body = [state ?? const SizedBox.shrink()];
    } else {
      final online = _online(inv, e);
      final verify = _verify(inv);
      body = [
        _eventTile(inv, e, false).staggered(0),
        AppSpacing.v12,
        _overview(inv).staggered(1),
        AppSpacing.v20,
        _title('Tier Breakdown'),
        ..._tiers(inv),
        if (online != null) ...[AppSpacing.v16, online],
        AppSpacing.v20,
        _quickActions(inv),
        if (verify != null) ...[AppSpacing.v16, verify.fadeInUp()],
      ];
    }
    return RefreshIndicator(
      onRefresh: inv.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.huge,
        ),
        children: [
          CleanHeader(
            main: 'Ticket',
            soft: 'Inventory',
            actions: [
              if (inv.isTab && inv.events.length > 1)
                CleanIconButton(
                  icon: Icons.swap_horiz_rounded,
                  tooltip: 'Switch event',
                  onPressed: () => _pick(false),
                ),
            ],
          ),
          AppSpacing.v16,
          _switcher(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: body,
            ),
            '${inv.selectedId}-${state == null}',
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(InventoryProvider inv) {
    final p = context.palette;
    final state = _state(inv);
    final e = inv.event;
    Widget content;
    if (state != null || e == null) {
      content = state ?? const SizedBox.shrink();
    } else {
      final online = _online(inv, e);
      final verify = _verify(inv);
      final tiers = inv.tiers;
      Widget kpi(int i, String label, int? v, IconData icon, Color color) =>
          Expanded(
            child: v == null
                ? const SkeletonBox(height: 112, radius: AppRadius.lg)
                : StatCard(
                    label: label,
                    value: v,
                    icon: icon,
                    color: color,
                  ).staggered(i),
          );
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              kpi(
                0,
                'Total Capacity',
                inv.capacity,
                Icons.event_seat_outlined,
                AppColors.primary,
              ),
              AppSpacing.h16,
              kpi(
                1,
                'Sold',
                inv.sold,
                Icons.person_outline_rounded,
                AppColors.success,
              ),
              AppSpacing.h16,
              kpi(
                2,
                'Available',
                inv.available,
                Icons.timelapse_rounded,
                AppColors.info,
              ),
              AppSpacing.h16,
              kpi(
                3,
                'Waitlist',
                inv.waitlist,
                Icons.people_outline_rounded,
                AppColors.accent,
              ),
            ],
          ),
          AppSpacing.v24,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _eventTile(inv, e, true).staggered(0),
                    AppSpacing.v16,
                    _title('Tier Breakdown'),
                    LayoutBuilder(
                      builder: (context, c) {
                        final cols = c.maxWidth >= 640 ? 2 : 1;
                        final w =
                            (c.maxWidth - AppSpacing.lg * (cols - 1)) / cols;
                        return Wrap(
                          spacing: AppSpacing.lg,
                          runSpacing: AppSpacing.lg,
                          children: [
                            for (final (i, t) in tiers.indexed)
                              SizedBox(
                                width: w,
                                child: TierInventoryCard(
                                  key: ValueKey(t.tierId),
                                  inventory: t,
                                  index: i,
                                ).staggered(i),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              AppSpacing.h24,
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _channels(inv).staggered(1),
                    if (online != null) ...[AppSpacing.v16, online],
                    if (verify != null) ...[AppSpacing.v16, verify],
                    if (inv.walkIn.$2 case final why?) ...[
                      AppSpacing.v16,
                      InfoBanner(message: why),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    }
    final ready = state == null && e != null;
    return CallbackShortcuts(
      bindings: {
        if (ready) ...{
          const SingleActivator(LogicalKeyboardKey.keyW): _walkIn,
          const SingleActivator(LogicalKeyboardKey.keyB): _bookings,
        },
      },
      child: Focus(
        autofocus: true,
        child: RefreshIndicator(
          onRefresh: inv.refresh,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ticket inventory',
                          style: AppTextStyles.h2.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                        AppSpacing.v4,
                        Text(
                          'Live seats per tier, online vs walk-in sales and '
                          'the waitlist.',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (inv.isTab && inv.events.length > 1) ...[
                    PillButton(
                      label: 'Switch event',
                      icon: Icons.swap_horiz_rounded,
                      style: PillButtonStyle.soft,
                      onPressed: () => _pick(true),
                    ),
                    AppSpacing.h12,
                  ],
                  if (ready) ...[
                    Tooltip(
                      message: 'All bookings (B)',
                      child: PillButton(
                        label: 'All Bookings',
                        icon: Icons.list_alt_rounded,
                        style: PillButtonStyle.soft,
                        onPressed: _bookings,
                      ),
                    ),
                    AppSpacing.h12,
                    Tooltip(
                      message: 'Issue walk-in ticket (W)',
                      child: PillButton(
                        label: 'Issue Walk-in',
                        icon: Icons.add_rounded,
                        onPressed: inv.walkIn.$1 ? _walkIn : null,
                      ),
                    ),
                  ],
                ],
              ),
              AppSpacing.v24,
              _switcher(content, '${inv.selectedId}-${state == null}'),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inv = context.watch<InventoryProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        // Web: the top bar has the title and bell.
        return Scaffold(
          body: SafeArea(top: !wide, child: wide ? _web(inv) : _phone(inv)),
        );
      },
    );
  }
}

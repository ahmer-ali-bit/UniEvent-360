import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/lifecycle_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/organizer_dashboard_provider.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../logic/event_form_logic.dart';
import '../widgets/dashboard_widgets.dart';

/// M18 — Organizer Dashboard (`/o/dashboard`): overview counters, quick
/// actions and the organizer's events by status.
class OrganizerDashboardScreen extends StatelessWidget {
  const OrganizerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => OrganizerDashboardProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<EventRepository>(),
        lifecycle: c.read<LifecycleRepository?>(),
      )..load(),
      child: const _DashboardView(),
    );
  }
}

class _DashboardView extends StatefulWidget {
  const _DashboardView();

  @override
  State<_DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<_DashboardView> {
  bool _picking = false;

  OrganizerDashboardProvider get _d =>
      context.read<OrganizerDashboardProvider>();

  // ───────────────────────── Actions ─────────────────────────

  void _create() => context.go(RouteNames.organizerCreate);

  void _drafts() => context.push(RouteNames.organizerDrafts);

  /// M19 — the event's approval status / lifecycle.
  void _view(EventModel e) =>
      context.push(RouteNames.organizerStatus(e.id), extra: e);

  void _reports(EventModel e) => context.push(RouteNames.organizerReport(e.id));

  VoidCallback? _editFor(EventModel e, DateTime now) =>
      EventFormLogic.editMode(e, now) == EventEditMode.locked
      ? null
      : () => context.push(RouteNames.organizerEditEvent(e.id), extra: e);

  /// Walk-in / Volunteers: choose one of the active events first.
  Future<void> _pickEvent({required bool walkIn, required bool wide}) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final all = await _d.activeEvents();
      if (!mounted) return;
      final events = walkIn
          ? [
              for (final e in all)
                if (e.bookingMode.allowsWalkIn) e,
            ]
          : all;
      if (events.isEmpty) {
        context.showToast(
          walkIn
              ? 'No active event sells tickets at the venue.'
              : 'No active events yet — create one first.',
          type: ToastType.info,
        );
        return;
      }
      final picked = await showEventPicker(
        context,
        title: walkIn ? 'Issue walk-in ticket for…' : 'Manage volunteers for…',
        events: events,
        wide: wide,
      );
      if (picked == null || !mounted) return;
      context.push(
        walkIn
            ? RouteNames.organizerWalkIn(picked.id)
            : RouteNames.organizerVolunteers(picked.id),
      );
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _sectionTitle(String text, {Widget? trailing}) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.title.copyWith(color: p.textPrimary),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _overview(OrganizerDashboardProvider d) {
    final c = d.counts;
    Widget tile(int i, String label, int? v, IconData icon, Color color) =>
        Expanded(
          child: OverviewTile(
            label: label,
            value: v,
            icon: icon,
            color: color,
            onTap: switch (i) {
              1 => () => d.setTab(OrganizerTab.active),
              2 => () => d.setTab(OrganizerTab.pending),
              3 => () => d.setTab(OrganizerTab.completed),
              _ => null,
            },
          ).staggered(i),
        );
    return Row(
      children: [
        tile(
          0,
          'Total Events',
          c?.total,
          Icons.event_note_rounded,
          AppColors.primary,
        ),
        AppSpacing.h8,
        tile(1, 'Live', c?.live, Icons.sensors_rounded, AppColors.success),
        AppSpacing.h8,
        tile(
          2,
          'Pending',
          c?.pending,
          Icons.hourglass_top_rounded,
          AppColors.accent,
        ),
        AppSpacing.h8,
        tile(
          3,
          'Completed',
          c?.completed,
          Icons.task_alt_rounded,
          AppColors.roleSuperAdmin,
        ),
      ],
    );
  }

  List<(IconData, String, String, Color, VoidCallback?, bool)> _actions(
    bool wide,
  ) => [
    (
      Icons.add_rounded,
      'Create Event',
      'Start a new event',
      AppColors.primary,
      _create,
      true,
    ),
    (
      Icons.qr_code_2_rounded,
      'Issue Walk-in Ticket',
      'Sell tickets on-spot',
      AppColors.success,
      _picking ? null : () => _pickEvent(walkIn: true, wide: wide),
      false,
    ),
    (
      Icons.groups_rounded,
      'Manage Volunteers',
      'Assign & manage',
      AppColors.roleSuperAdmin,
      _picking ? null : () => _pickEvent(walkIn: false, wide: wide),
      false,
    ),
  ];

  Widget _quickActions({required bool wide}) {
    final items = _actions(wide);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: QuickActionCard(
                icon: items[i].$1,
                title: items[i].$2,
                subtitle: items[i].$3,
                color: items[i].$4,
                onTap: items[i].$5,
                filledIcon: items[i].$6,
              ).staggered(i + 4),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tabChips(OrganizerDashboardProvider d) => SizedBox(
    height: 40,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: OrganizerTab.values.length,
      separatorBuilder: (_, _) => AppSpacing.h8,
      itemBuilder: (context, i) {
        final t = OrganizerTab.values[i];
        final n = d.countFor(t) ?? 0;
        return Center(
          child: SelectableChip(
            label: n == 0 ? t.label : '${t.label} ($n)',
            selected: d.tab == t,
            onSelected: (_) {
              HapticFeedback.selectionClick();
              d.setTab(t);
            },
          ),
        );
      },
    ),
  );

  (String, String, IconData) _empty(OrganizerTab t) => switch (t) {
    OrganizerTab.active => (
      'No active events',
      'Create an event — once an admin approves it, it shows here.',
      Icons.event_available_outlined,
    ),
    OrganizerTab.pending => (
      'Nothing waiting for approval',
      'Submitted events wait here until an admin reviews them.',
      Icons.hourglass_empty_rounded,
    ),
    OrganizerTab.rejected => (
      'No rejected events',
      'Great! None of your events were rejected.',
      Icons.thumb_up_alt_outlined,
    ),
    OrganizerTab.postponed => (
      'No postponed events',
      'Events you postpone show here until they happen.',
      Icons.update_rounded,
    ),
    OrganizerTab.completed => (
      'No completed events yet',
      'Finished events and their reports show here.',
      Icons.task_alt_rounded,
    ),
  };

  /// Loading / error / empty, or null when there are items.
  Widget? _state(OrganizerDashboardProvider d) {
    if (!d.isAvailable) {
      return const EmptyState(
        compact: true,
        icon: Icons.cloud_off_outlined,
        title: 'Not available in demo mode',
        message: 'Sign in with a real organizer account to manage events.',
      );
    }
    if (!d.loaded) {
      return const ShimmerList(
        itemCount: 3,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
      );
    }
    final err = d.error;
    if (err != null && d.items.isEmpty) {
      return ErrorState(compact: true, message: err.message, onRetry: d.load);
    }
    if (d.items.isEmpty) {
      final (title, msg, icon) = _empty(d.tab);
      return EmptyState(
        compact: true,
        icon: icon,
        title: title,
        message: msg,
        actionLabel: d.tab == OrganizerTab.active ? 'Create Event' : null,
        onAction: d.tab == OrganizerTab.active ? _create : null,
      );
    }
    return null;
  }

  Widget _loadMore(OrganizerDashboardProvider d) {
    if (!d.hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Center(
        child: d.loadingMore
            ? const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            : TextButton.icon(
                onPressed: d.loadMore,
                icon: const Icon(Icons.expand_more_rounded),
                label: const Text('Load more'),
              ),
      ),
    );
  }

  Widget _switch(Widget child, Object key) => AnimatedSwitcher(
    duration: AppMotion.of(context, AppMotion.normal),
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.topCenter,
      children: [...previous, ?current],
    ),
    child: KeyedSubtree(key: ValueKey(key), child: child),
  );

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(OrganizerDashboardProvider d, String name) {
    final drafts = d.counts?.drafts ?? 0;
    final state = _state(d);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 400) d.loadMore();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: d.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            AppSpacing.xxl,
          ),
          children: [
            CleanHeader(
              main: 'Hello,',
              soft: name,
              subtitle: 'Organizer dashboard',
              actions: const [NotificationBellButton()],
            ),
            AppSpacing.v20,
            _sectionTitle('Overview'),
            _overview(d),
            AppSpacing.v20,
            _sectionTitle('Quick Actions'),
            _quickActions(wide: false),
            AppSpacing.v20,
            _sectionTitle(
              'My Events',
              trailing: TextButton(
                onPressed: _drafts,
                child: Text('View Drafts ($drafts)'),
              ),
            ),
            _tabChips(d),
            AppSpacing.v12,
            _switch(
              state ??
                  Column(
                    children: [
                      for (var i = 0; i < d.items.length; i++)
                        OrganizerEventCard(
                          key: ValueKey(d.items[i].id),
                          event: d.items[i],
                          now: d.now,
                          onEdit: _editFor(d.items[i], d.now),
                          onView: () => _view(d.items[i]),
                          onReports: () => _reports(d.items[i]),
                        ).staggered(i),
                      _loadMore(d),
                    ],
                  ),
              '${d.tab}-${state == null}',
            ),
          ],
        ),
      ),
    );
  }

  Widget _web(OrganizerDashboardProvider d) {
    final p = context.palette;
    final c = d.counts;
    final name = context.read<AuthProvider>().user?.firstName ?? 'Organizer';
    final state = _state(d);
    Widget kpi(
      int i,
      String label,
      int? v,
      IconData icon,
      Color color, [
      VoidCallback? onTap,
    ]) => Expanded(
      child: v == null
          ? const SkeletonBox(height: 112, radius: AppRadius.lg)
          : StatCard(
              label: label,
              value: v,
              icon: icon,
              color: color,
              onTap: onTap,
            ).staggered(i),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _create,
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): _create,
      },
      child: Focus(
        autofocus: true,
        child: RefreshIndicator(
          onRefresh: d.load,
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
                          'Hello, $name 👋',
                          style: AppTextStyles.h2.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                        AppSpacing.v4,
                        Text(
                          'Plan events, track approvals and manage your '
                          'audience.',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IntrinsicWidth(
                    child: AppButton(
                      label: 'Drafts (${c?.drafts ?? 0})',
                      icon: Icons.drafts_outlined,
                      variant: AppButtonVariant.outline,
                      fullWidth: false,
                      onPressed: _drafts,
                    ),
                  ),
                  AppSpacing.h12,
                  Tooltip(
                    message: 'Create event (Ctrl + N)',
                    child: IntrinsicWidth(
                      child: AppButton(
                        label: 'Create Event',
                        icon: Icons.add_rounded,
                        fullWidth: false,
                        onPressed: _create,
                      ),
                    ),
                  ),
                ],
              ),
              AppSpacing.v24,
              Row(
                children: [
                  kpi(
                    0,
                    'Total Events',
                    c?.total,
                    Icons.event_note_rounded,
                    AppColors.primary,
                  ),
                  AppSpacing.h16,
                  kpi(
                    1,
                    'Live',
                    c?.live,
                    Icons.sensors_rounded,
                    AppColors.success,
                    () => d.setTab(OrganizerTab.active),
                  ),
                  AppSpacing.h16,
                  kpi(
                    2,
                    'Pending',
                    c?.pending,
                    Icons.hourglass_top_rounded,
                    AppColors.accent,
                    () => d.setTab(OrganizerTab.pending),
                  ),
                  AppSpacing.h16,
                  kpi(
                    3,
                    'Completed',
                    c?.completed,
                    Icons.task_alt_rounded,
                    AppColors.roleSuperAdmin,
                    () => d.setTab(OrganizerTab.completed),
                  ),
                  AppSpacing.h16,
                  kpi(
                    4,
                    'Drafts',
                    c?.drafts,
                    Icons.drafts_outlined,
                    AppColors.info,
                    _drafts,
                  ),
                ],
              ),
              AppSpacing.v24,
              SizedBox(height: 150, child: _quickActions(wide: true)),
              AppSpacing.v24,
              Container(
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: AppRadius.brLg,
                  border: Border.all(color: p.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Row(
                        children: [
                          Text(
                            'My Events',
                            style: AppTextStyles.h3.copyWith(
                              color: p.textPrimary,
                            ),
                          ),
                          AppSpacing.h24,
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 620,
                                ),
                                child: SegmentedTabs(
                                  tabs: [
                                    for (final t in OrganizerTab.values)
                                      t.label,
                                  ],
                                  counts: [
                                    for (final t in OrganizerTab.values)
                                      switch (d.countFor(t)) {
                                        0 => null,
                                        final n => n,
                                      },
                                  ],
                                  selectedIndex: d.tab.index,
                                  onChanged: (i) =>
                                      d.setTab(OrganizerTab.values[i]),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _switch(
                      state == null
                          ? Column(
                              children: [
                                OrganizerEventsTable(
                                  events: d.items,
                                  now: d.now,
                                  onView: _view,
                                  onReports: _reports,
                                  onEdit: (e) => _editFor(e, d.now),
                                ),
                                _loadMore(d),
                              ],
                            )
                          : Padding(
                              padding: const EdgeInsets.all(AppSpacing.xxl),
                              child: state,
                            ),
                      '${d.tab}-${state == null}',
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

  @override
  Widget build(BuildContext context) {
    final d = context.watch<OrganizerDashboardProvider>();
    final name = context.select<AuthProvider, String>(
      (a) => a.user?.firstName ?? 'Organizer',
    );
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        // Web: the top bar has the title and bell.
        return Scaffold(
          body: SafeArea(top: !wide, child: wide ? _web(d) : _phone(d, name)),
        );
      },
    );
  }
}

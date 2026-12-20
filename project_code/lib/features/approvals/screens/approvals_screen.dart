import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/audit_log_model.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/approval_repository.dart';
import '../../../providers/approval_queue_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../logic/approval_logic.dart';
import '../widgets/approval_widgets.dart';

/// M25 — "Approvals" tab (Admin + Super Admin): New Submissions ·
/// Re-approval · History. Admin sees its own organizers' events; Super
/// Admin switches "My approvals" ↔ "All university".
/// Phone → cards, web → hover tables.
class ApprovalsScreen extends StatelessWidget {
  const ApprovalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => ApprovalQueueProvider(
        repository: c.read<ApprovalRepository>(),
        auth: c.read<AuthProvider>(),
      )..load(),
      child: const _ApprovalsView(),
    );
  }
}

class _ApprovalsView extends StatelessWidget {
  const _ApprovalsView();

  void _openEvent(BuildContext context, EventModel e) =>
      context.push(RouteNames.adminReview(e.id), extra: e);

  void _openLog(BuildContext context, AuditLogModel l) =>
      context.push(RouteNames.adminReview(l.targetId));

  bool _onScroll(ApprovalQueueProvider q, ScrollNotification n) {
    if (n.metrics.extentAfter < 400) q.loadMore();
    return false;
  }

  Widget _tabs(ApprovalQueueProvider q) => SegmentedTabs(
    tabs: [for (final t in ApprovalTab.values) t.short],
    counts: [q.pending, q.changes, null],
    selectedIndex: q.tab.index,
    onChanged: (i) => q.setTab(ApprovalTab.values[i]),
  );

  /// Super Admin only: own organizers' events ↔ the whole university.
  Widget? _view(ApprovalQueueProvider q) => !q.isSuper
      ? null
      : ChipGroup<bool>(
          options: const [false, true],
          selected: {q.showAll},
          allowEmpty: false,
          labelOf: (all) => all ? 'All university' : 'My approvals',
          onChanged: (s) => q.setShowAll(s.first),
        );

  Widget? _scopeNote(ApprovalQueueProvider q) => !q.needsScope
      ? null
      : const InfoBanner(
          type: BannerType.warning,
          title: 'Your admin scope is not set',
          message:
              'Ask a Super Admin to choose your department or faculty. '
              'Events of your organizers will show here.',
        );

  /// Shimmer / error / empty, or null when there are rows.
  Widget? _state(ApprovalQueueProvider q) {
    final err = q.error;
    if (!q.isAvailable) {
      return const EmptyState(
        icon: Icons.lock_person_outlined,
        title: 'Not available in preview',
        message: 'Sign in with a real Admin account to review events.',
      );
    }
    if (!q.loaded) return const ShimmerList(itemCount: 4, shrinkWrap: true);
    if (err != null && q.isEmpty) {
      return ErrorState(message: err.message, onRetry: q.load);
    }
    if (!q.isEmpty) return null;
    return switch (q.tab) {
      ApprovalTab.submissions => const EmptyState(
        icon: Icons.task_alt_rounded,
        color: AppColors.success,
        title: 'All caught up!',
        message: 'No events are waiting for approval.',
      ),
      ApprovalTab.reapproval => const EmptyState(
        icon: Icons.update_disabled_rounded,
        title: 'No change requests',
        message: 'Postpone and cancel requests from organizers show here.',
      ),
      ApprovalTab.history => const EmptyState(
        icon: Icons.history_rounded,
        title: 'No decisions yet',
        message: 'Approved and rejected events show here.',
      ),
    };
  }

  Widget _more(ApprovalQueueProvider q) => !q.hasMore
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Center(
            child: q.loadingMore
                ? const SizedBox.square(
                    dimension: 28,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : TextButton(
                    onPressed: q.loadMore,
                    child: const Text('Load more'),
                  ),
          ),
        );

  /// Re-runs the entrance animation when the tab changes.
  Widget _switch(BuildContext context, ApprovalQueueProvider q, Widget child) =>
      AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.normal),
        switchInCurve: AppMotion.enter,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        child: KeyedSubtree(key: ValueKey(q.tab), child: child),
      );

  Widget _phone(BuildContext context, ApprovalQueueProvider q) {
    final state = _state(q);
    final now = q.now;
    final list = Column(
      children: [
        if (q.tab == ApprovalTab.history)
          for (final (i, l) in q.history.indexed)
            HistoryTile(
              key: ValueKey(l.id),
              log: l,
              now: now,
              onTap: () => _openLog(context, l),
            ).staggered(i)
        else
          for (final (i, e) in q.events.indexed)
            ApprovalEventCard(
              key: ValueKey(e.id),
              event: e,
              now: now,
              onTap: () => _openEvent(context, e),
            ).staggered(i),
        _more(q),
      ],
    );
    return NotificationListener<ScrollNotification>(
      onNotification: (n) => _onScroll(q, n),
      child: RefreshIndicator(
        onRefresh: q.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            AppSpacing.huge,
          ),
          children: [
            const CleanHeader(
              main: 'Event',
              soft: 'Approvals',
              actions: [NotificationBellButton()],
            ),
            AppSpacing.v20,
            if (_scopeNote(q) case final note?) ...[note, AppSpacing.v16],
            if (_view(q) case final view?) ...[view, AppSpacing.v12],
            if (q.isAvailable) ...[_tabs(q), AppSpacing.v16],
            state ?? _switch(context, q, list),
          ],
        ),
      ),
    );
  }

  Widget _table(BuildContext context, ApprovalQueueProvider q) {
    final now = q.now;
    final rows = switch (q.tab) {
      ApprovalTab.submissions => ApprovalTable(
        columns: const [
          ('Event', 5),
          ('Organizer', 3),
          ('Date & time', 3),
          ('Venue', 3),
          ('Submitted', 2),
          ('', 0),
        ],
        rows: [
          for (final e in q.events)
            (
              key: ValueKey(e.id),
              onTap: () => _openEvent(context, e),
              cells: [
                ApprovalTable.event(context, e, now),
                ApprovalTable.text(context, e.organizerName),
                ApprovalTable.text(
                  context,
                  Formatters.date(e.startAt),
                  Formatters.timeRange(e.startAt, e.endAt),
                ),
                ApprovalTable.text(
                  context,
                  e.venueName,
                  e.venueId.isEmpty ? 'Other place' : null,
                ),
                ApprovalTable.text(
                  context,
                  Formatters.relative(ApprovalLogic.submittedAt(e), now: now),
                ),
                ApprovalTable.reviewButton(() => _openEvent(context, e)),
              ],
            ),
        ],
      ),
      ApprovalTab.reapproval => ApprovalTable(
        columns: const [
          ('Event', 4),
          ('Request', 2),
          ('Change', 4),
          ('Reason', 4),
          ('Requested', 2),
          ('', 0),
        ],
        rows: [
          for (final e in q.events)
            (
              key: ValueKey(e.id),
              onTap: () => _openEvent(context, e),
              cells: [
                ApprovalTable.event(context, e, now),
                ApprovalTable.text(context, e.pendingChange?.type.label ?? ''),
                ApprovalTable.text(
                  context,
                  ApprovalLogic.changeSummary(e) ?? '',
                ),
                ApprovalTable.text(context, e.pendingChange?.reason ?? ''),
                ApprovalTable.text(
                  context,
                  switch (e.pendingChange?.requestedAt) {
                    final at? => Formatters.relative(at, now: now),
                    null => '',
                  },
                ),
                ApprovalTable.reviewButton(() => _openEvent(context, e)),
              ],
            ),
        ],
      ),
      ApprovalTab.history => ApprovalTable(
        columns: const [
          ('Event', 4),
          ('Decision', 3),
          ('By', 3),
          ('Reason', 4),
          ('When', 2),
        ],
        rows: [
          for (final l in q.history)
            (
              key: ValueKey(l.id),
              onTap: () => _openLog(context, l),
              cells: [
                ApprovalTable.text(context, l.targetName),
                ApprovalTable.decision(l.action),
                ApprovalTable.text(context, l.actorName),
                ApprovalTable.text(context, l.reason ?? '—'),
                ApprovalTable.text(
                  context,
                  Formatters.relative(l.createdAt, now: now),
                ),
              ],
            ),
        ],
      ),
    };
    return AppCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(borderRadius: AppRadius.brLg, child: rows),
    );
  }

  Widget _web(BuildContext context, ApprovalQueueProvider q) {
    final p = context.palette;
    final state = _state(q);
    void tab(int i) => q.setTab(ApprovalTab.values[i]);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.digit1): () => tab(0),
        const SingleActivator(LogicalKeyboardKey.digit2): () => tab(1),
        const SingleActivator(LogicalKeyboardKey.digit3): () => tab(2),
      },
      child: Focus(
        autofocus: true,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) => _onScroll(q, n),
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
                          'Event approvals',
                          style: AppTextStyles.h2.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                        AppSpacing.v4,
                        Text(
                          [
                            ?q.scopeTitle,
                            'Oldest first. Approved events go live for '
                                'students instantly.',
                          ].join('  ·  '),
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ?_view(q),
                  AppSpacing.h12,
                  if (q.isAvailable)
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: q.load,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                ],
              ),
              AppSpacing.v20,
              if (_scopeNote(q) case final note?) ...[note, AppSpacing.v20],
              if (q.isAvailable) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Tooltip(
                    message: 'Keys 1 · 2 · 3',
                    child: SizedBox(width: 560, child: _tabs(q)),
                  ),
                ),
                AppSpacing.v20,
              ],
              state ??
                  _switch(
                    context,
                    q,
                    Column(children: [_table(context, q), _more(q)]),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = context.watch<ApprovalQueueProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        // Web: the top bar has the title and bell.
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide ? _web(context, q) : _phone(context, q),
          ),
        );
      },
    );
  }
}

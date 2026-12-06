import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/approval_repository.dart';
import '../../../data/repositories/lifecycle_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/event_lifecycle_provider.dart';
import '../../../providers/event_review_provider.dart';
import '../../events/widgets/event_details_view.dart';
import '../../lifecycle/widgets/lifecycle_widgets.dart';
import '../../qa/logic/qa_logic.dart';
import '../../qa/widgets/qa_moderation_widgets.dart';
import '../logic/approval_logic.dart';
import '../widgets/approval_widgets.dart';

/// M25 — Review Event (`/a/review/:eventId`, Admin + Super Admin): the
/// event as students will see it + Validation Checks + organizer, with
/// Approve / Reject (or the Postpone / Cancel decision). Moves to the
/// next pending event itself. M23: Q&A Moderation of published events.
class EventReviewScreen extends StatelessWidget {
  const EventReviewScreen({super.key, required this.eventId, this.initial});

  final String eventId;
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (c) => EventReviewProvider(
            repository: c.read<ApprovalRepository>(),
            auth: c.read<AuthProvider>(),
            eventId: eventId,
            initial: initial,
          )..load(),
        ),
        ChangeNotifierProvider(
          create: (c) => EventLifecycleProvider(
            auth: c.read<AuthProvider>(),
            repository: c.read<LifecycleRepository?>(),
          ),
        ),
      ],
      child: const _ReviewView(),
    );
  }
}

class _ReviewView extends StatelessWidget {
  const _ReviewView();

  Future<void> _guard(
    BuildContext context,
    Future<void> Function() action,
    String done,
  ) async {
    try {
      await action();
      HapticFeedback.mediumImpact();
      if (context.mounted) {
        context.showToast(done, type: ToastType.success);
      }
    } on AppException catch (e) {
      if (context.mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _approve(BuildContext context, EventReviewProvider r) async {
    final e = r.event;
    if (e == null || !r.canApprove) return;
    final ok = await AppDialog.confirm(
      context,
      title: 'Approve & publish?',
      message:
          '"${e.title}" goes live for students and bookings open right '
          'away. The organizer is notified.',
      confirmLabel: 'Approve & Publish',
    );
    if (!ok || !context.mounted) return;
    await _guard(context, r.approve, 'Event approved and published');
  }

  Future<void> _reject(
    BuildContext context,
    EventReviewProvider r,
    bool wide,
  ) async {
    if (r.busy) return;
    final input = await showRejectForm(context, wide: wide);
    if (input == null || !context.mounted) return;
    await _guard(
      context,
      () => r.reject(input.reason, input.feedback),
      'Event rejected. Organizer notified.',
    );
  }

  Future<void> _approveChange(
    BuildContext context,
    EventReviewProvider r,
  ) async {
    final e = r.event;
    final c = e?.pendingChange;
    if (e == null || c == null || r.busy) return;
    final cancel = c.type == PendingChangeType.cancel;
    final ok = cancel
        ? await AppDialog.destructive(
            context,
            title: 'Approve cancellation?',
            message:
                '"${e.title}" will be cancelled, its venue slot freed and '
                'every booking refunded in full. This cannot be undone.',
            confirmLabel: 'Approve Cancellation',
          )
        : await AppDialog.confirm(
            context,
            title: 'Approve postponement?',
            message: ApprovalLogic.changeSummary(e),
            confirmLabel: 'Approve Postpone',
          );
    if (!ok || !context.mounted) return;
    if (!cancel) {
      await _guard(context, r.approveChange, 'Event postponed');
      return;
    }
    final life = context.read<EventLifecycleProvider>();
    try {
      await r.approveChange();
      HapticFeedback.mediumImpact();
      final saved = r.event;
      if (saved == null || !context.mounted) return;
      context.showToast('Event cancelled. Refunding bookings…');
      final run = await life.refundAll(saved);
      if (run == null || !context.mounted) return;
      context.showToast(
        run.failed == 0
            ? 'Event cancelled · ${run.done} booking'
                  '${run.done == 1 ? '' : 's'} refunded'
            : '${run.failed} refund${run.failed == 1 ? '' : 's'} failed '
                  '— use Continue refunds',
        type: run.failed == 0 ? ToastType.success : ToastType.warning,
      );
    } on AppException catch (e) {
      if (context.mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _decline(
    BuildContext context,
    EventReviewProvider r,
    bool wide,
  ) async {
    if (r.busy) return;
    final input = await showRejectForm(
      context,
      wide: wide,
      title: 'Decline Request',
      confirmLabel: 'Decline Request',
      quickReasons: false,
      feedback: false,
    );
    if (input == null || !context.mounted) return;
    await _guard(
      context,
      () => r.declineChange(input.reason),
      'Request declined. Organizer notified.',
    );
  }

  Widget _aside(BuildContext context, EventReviewProvider r, EventModel e) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (r.mode == ReviewMode.submission) ...[
            ValidationChecksCard(checks: r.checks, loading: r.context == null),
            AppSpacing.v16,
          ],
          OrganizerInfoCard(
            organizer: r.context?.organizer,
            fallbackName: e.organizerName,
            loading: r.context == null,
          ),
          if (QaLogic.openStatuses.contains(e.status)) ...[
            AppSpacing.v16,
            QaModerationEntryCard(
              onOpen: () => context.push(RouteNames.adminQa(e.id), extra: e),
            ),
          ],
          if (r.mode == ReviewMode.submission) ...[
            AppSpacing.v16,
            const InfoBanner(
              message:
                  'After approval or rejection, the next pending event will '
                  'load automatically.',
            ),
          ],
        ],
      );

  Widget? _top(EventReviewProvider r, EventModel e) => switch (r.mode) {
    ReviewMode.change => ChangeRequestCard(event: e),
    ReviewMode.readOnly when e.status == EventStatus.cancelled => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecisionBanner(event: e),
        AppSpacing.v12,
        RefundStatusCard(event: e),
      ],
    ),
    ReviewMode.readOnly => DecisionBanner(event: e),
    ReviewMode.otherAdmin => InfoBanner(
      title: 'Assigned to another admin',
      message: switch (r.context?.organizer?.managerName) {
        final m? =>
          'Only $m (who manages ${e.organizerName}) or a Super Admin can '
              'decide on this event.',
        null => 'Only a Super Admin can decide on this event.',
      },
    ),
    ReviewMode.submission => switch (r.error) {
      final err? => InfoBanner(type: BannerType.error, message: err.message),
      null => null,
    },
  };

  Widget _bar(BuildContext context, EventReviewProvider r, bool wide) {
    final p = context.palette;
    final e = r.event;
    final blocked =
        r.mode == ReviewMode.submission && r.context != null && !r.canApprove;
    final List<Widget> buttons = switch (r.mode) {
      ReviewMode.submission => [
        AppButton.outline(
          label: 'Reject',
          icon: Icons.close_rounded,
          color: AppColors.error,
          size: AppButtonSize.md,
          onPressed: r.busy ? null : () => _reject(context, r, wide),
        ),
        Tooltip(
          message: blocked
              ? 'Resolve the blocking checks first'
              : 'Approve (Ctrl + Enter)',
          child: AppButton(
            label: 'Approve & Publish',
            icon: Icons.check_rounded,
            color: AppColors.success,
            size: AppButtonSize.md,
            isLoading: r.busy,
            onPressed: r.canApprove ? () => _approve(context, r) : null,
          ),
        ),
      ],
      ReviewMode.change => [
        AppButton.outline(
          label: 'Decline',
          icon: Icons.close_rounded,
          size: AppButtonSize.md,
          onPressed: r.busy ? null : () => _decline(context, r, wide),
        ),
        e?.pendingChange?.type == PendingChangeType.cancel
            ? AppButton.danger(
                label: 'Approve Cancellation',
                icon: Icons.event_busy_rounded,
                size: AppButtonSize.md,
                isLoading: r.busy,
                onPressed: () => _approveChange(context, r),
              )
            : AppButton(
                label: 'Approve Postpone',
                icon: Icons.update_rounded,
                size: AppButtonSize.md,
                isLoading: r.busy,
                onPressed: () => _approveChange(context, r),
              ),
      ],
      ReviewMode.readOnly || ReviewMode.otherAdmin =>
        r.total == 0
            ? const []
            : [
                AppButton(
                  label: 'Review pending (${r.total})',
                  icon: Icons.rate_review_rounded,
                  size: AppButtonSize.md,
                  onPressed: () => r.go(0),
                ),
              ],
    };
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.page,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          alignment: wide ? Alignment.centerRight : Alignment.center,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? 520 : 640),
            child: Row(
              children: [
                for (final (i, b) in buttons.indexed) ...[
                  if (i > 0) AppSpacing.h12,
                  Expanded(
                    flex: i == 0 && buttons.length > 1 ? 2 : 3,
                    child: b,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ).fadeInUp();
  }

  QueueNavigator? _nav(EventReviewProvider r) {
    final label = ApprovalLogic.position(r.index, r.total);
    if (label == null) return null;
    return QueueNavigator(
      label: label,
      onPrev: r.hasPrev && !r.busy ? r.prev : null,
      onNext: r.hasNext && !r.busy ? r.next : null,
    );
  }

  Widget _caughtUp(BuildContext context) {
    return Scaffold(
      appBar: const AppAppBar(title: 'Review Event'),
      body: Center(
        child: SingleChildScrollView(
          padding: AppSpacing.pageAll,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                const SuccessCelebration(
                  title: 'All caught up!',
                  message: 'No more events are waiting for review.',
                ),
                AppSpacing.v24,
                AppButton(
                  label: 'Back to Approvals',
                  icon: Icons.fact_check_outlined,
                  onPressed: () => context.go(RouteNames.adminApprovals),
                ),
                AppSpacing.v12,
                AppButton.outline(
                  label: 'Dashboard',
                  onPressed: () => context.go(RouteNames.adminDashboard),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.watch<EventReviewProvider>();
    final e = r.event;
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        if (r.done) return _caughtUp(context);
        if (e == null) {
          final err = r.error;
          return Scaffold(
            appBar: const AppAppBar(title: 'Review Event'),
            body: !r.loaded
                ? const Padding(
                    padding: AppSpacing.pageAll,
                    child: ShimmerList(itemCount: 4, shrinkWrap: true),
                  )
                : Center(
                    child: EmptyState(
                      icon: Icons.event_busy_outlined,
                      title: 'Event not found',
                      message:
                          err?.message ??
                          'It may have been deleted or the link is wrong.',
                      actionLabel: 'Back to Approvals',
                      onAction: () => context.go(RouteNames.adminApprovals),
                    ),
                  ),
          );
        }
        final nav = r.mode == ReviewMode.submission ? _nav(r) : null;
        final p = context.palette;
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowLeft): r.prev,
            const SingleActivator(LogicalKeyboardKey.arrowRight): r.next,
            const SingleActivator(
              LogicalKeyboardKey.enter,
              control: true,
            ): () =>
                _approve(context, r),
            const SingleActivator(LogicalKeyboardKey.enter, meta: true): () =>
                _approve(context, r),
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              appBar: AppAppBar(
                title: 'Review Event',
                subtitle: r.total == 0 ? null : '${r.total} pending',
                actions: [if (wide) ?nav],
              ),
              body: Column(
                children: [
                  if (!wide && nav != null)
                    Container(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.page,
                        AppSpacing.xs,
                        AppSpacing.sm,
                        AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface,
                        border: Border(bottom: BorderSide(color: p.border)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Pending queue',
                              style: AppTextStyles.caption.copyWith(
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                          nav,
                        ],
                      ),
                    ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: AppMotion.of(context, AppMotion.normal),
                      switchInCurve: AppMotion.enter,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0.04, 0),
                            end: Offset.zero,
                          ).animate(a),
                          child: child,
                        ),
                      ),
                      child: SafeArea(
                        key: ValueKey('${e.id}|${e.status.value}'),
                        top: false,
                        bottom: false,
                        child: EventDetailsView(
                          event: e,
                          top: _top(r, e),
                          aside: _aside(context, r, e),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: _bar(context, r, wide),
            ),
          ),
        );
      },
    );
  }
}

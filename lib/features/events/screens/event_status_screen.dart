import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/lifecycle_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/event_lifecycle_provider.dart';
import '../../../providers/event_status_provider.dart';
import '../../lifecycle/widgets/lifecycle_widgets.dart';
import '../../qa/logic/qa_logic.dart';
import '../../qa/widgets/qa_moderation_widgets.dart';
import '../logic/approval_tracking_logic.dart';
import '../logic/event_form_logic.dart';
import '../widgets/status_widgets.dart';
import 'event_preview_screen.dart';

/// M19 — Event Status (`/o/event/:id/status`): live approval timeline,
/// status card, the admin's reason / feedback and the next action.
/// M22 adds Manage event (Postpone / Cancel / Mark as completed) and the
/// refund progress of a cancelled event. M23 opens Q&A Moderation once
/// the event is published.
class EventStatusScreen extends StatelessWidget {
  const EventStatusScreen({super.key, required this.eventId, this.initial});

  final String eventId;

  /// The dashboard's copy → shows at once while the live doc connects.
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (c) => EventStatusProvider(
            repository: c.read<EventRepository>(),
            auth: c.read<AuthProvider>(),
            eventId: eventId,
            initial: initial,
          )..start(),
        ),
        ChangeNotifierProvider(
          create: (c) => EventLifecycleProvider(
            auth: c.read<AuthProvider>(),
            repository: c.read<LifecycleRepository?>(),
          ),
        ),
      ],
      child: const _StatusView(),
    );
  }
}

class _StatusView extends StatefulWidget {
  const _StatusView();

  @override
  State<_StatusView> createState() => _StatusViewState();
}

class _StatusViewState extends State<_StatusView> {
  late final EventStatusProvider _p;
  int _seen = 0;
  bool _allActivity = false;

  static const int _collapsed = 3;

  @override
  void initState() {
    super.initState();
    _p = context.read<EventStatusProvider>()..addListener(_onChange);
  }

  @override
  void dispose() {
    _p.removeListener(_onChange);
    super.dispose();
  }

  /// A decision arrived while the screen is open → haptic + toast.
  void _onChange() {
    if (!mounted || _p.changes == _seen) return;
    _seen = _p.changes;
    final change = _p.change;
    if (change == null) return;
    HapticFeedback.mediumImpact();
    context.showToast(change.$1, type: change.$2);
  }

  // ───────────────────────── Actions ─────────────────────────

  void _preview(EventModel e) => context.push(
    RouteNames.organizerPreview(e.id),
    extra: EventPreviewArgs(event: e),
  );

  void _edit(EventModel e) =>
      context.push(RouteNames.organizerEditEvent(e.id), extra: e);

  void _report(EventModel e) => context.push(RouteNames.organizerReport(e.id));

  void _postpone(EventModel e) =>
      context.push(RouteNames.organizerPostpone(e.id), extra: e);

  void _cancel(EventModel e) =>
      context.push(RouteNames.organizerCancel(e.id), extra: e);

  Future<void> _complete(EventModel e) async {
    final life = context.read<EventLifecycleProvider>();
    final ok = await AppDialog.confirm(
      context,
      title: 'Mark as completed?',
      message:
          'Ticket sales close for good and attendees are thanked. '
          'This cannot be undone.',
      confirmLabel: 'Mark Completed',
      icon: Icons.task_alt_rounded,
    );
    if (!ok || !mounted) return;
    try {
      await life.complete(e); // the live doc shows the toast
    } on AppException catch (err) {
      if (mounted) context.showToast(err.message, type: ToastType.error);
    }
  }

  VoidCallback? _action(TrackKind k, EventModel e) => switch (k) {
    TrackKind.draft || TrackKind.rejected => () => _edit(e),
    TrackKind.live ||
    TrackKind.postponed ||
    TrackKind.changePending => () => _preview(e),
    TrackKind.completed => () => _report(e),
    TrackKind.pending || TrackKind.cancelled => null,
  };

  /// Edit button outside the status card (pending / approved events).
  VoidCallback? _editFor(TrackKind k, EventModel e, DateTime now) {
    if (k == TrackKind.rejected || k == TrackKind.draft) return null;
    return EventFormLogic.editMode(e, now) == EventEditMode.locked
        ? null
        : () => _edit(e);
  }

  /// Published, not ended (a completed event has "View Report" already).
  bool _hasReports(TrackKind k) =>
      k == TrackKind.live ||
      k == TrackKind.postponed ||
      k == TrackKind.changePending;

  // ───────────────────────── Pieces ─────────────────────────

  Widget _switch(Widget child, Object key) => AnimatedSwitcher(
    duration: AppMotion.of(context, AppMotion.slow),
    switchInCurve: AppMotion.enter,
    switchOutCurve: AppMotion.exit,
    transitionBuilder: (child, a) => FadeTransition(
      opacity: a,
      child: SizeTransition(
        sizeFactor: a,
        alignment: Alignment.topCenter,
        child: ScaleTransition(
          scale: Tween(begin: 0.96, end: 1.0).animate(a),
          child: child,
        ),
      ),
    ),
    child: KeyedSubtree(key: ValueKey(key), child: child),
  );

  Widget _paused(EventStatusProvider s) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: InfoBanner(
      type: BannerType.warning,
      icon: Icons.sync_problem_rounded,
      message: 'Live updates paused. ${s.error?.message ?? ''}'.trim(),
      actionLabel: 'Retry',
      onAction: s.start,
    ),
  );

  Widget _timeline(EventModel e, DateTime now, {String? title}) =>
      StatusSection(
        title: title,
        trailing: const LiveIndicator(),
        child: _switch(
          TimelineStepper(steps: ApprovalTracking.steps(e, now)),
          '${e.status}-${e.statusHistory.length}-${e.pendingChange != null}',
        ),
      );

  /// Manage event (live / postponed) or refund progress (cancelled).
  Widget? _manage(EventModel e, DateTime now) {
    if (e.status == EventStatus.cancelled) {
      return RefundStatusCard(event: e).fadeInUp();
    }
    if (!ManageEventCard.visible(e, now)) return null;
    return ManageEventCard(
      event: e,
      now: now,
      onPostpone: () => _postpone(e),
      onCancel: () => _cancel(e),
      onComplete: () => _complete(e),
      completing: context.read<EventLifecycleProvider>().completing,
    ).fadeInUp();
  }

  Widget _status(TrackKind k, EventModel e, DateTime now) => _switch(
    TrackStatusCard(kind: k, event: e, now: now, onAction: _action(k, e)),
    '$k-${e.rejectionReason}',
  );

  Widget? _feedback(EventModel e) {
    final text = ApprovalTracking.feedback(e);
    if (text == null) return null;
    return AdminFeedbackCard(
      text: text,
      at: ApprovalTracking.feedbackAt(e),
    ).fadeInUp();
  }

  Widget _activity(EventModel e, {required bool collapsible}) {
    final n = e.statusHistory.length;
    final more = collapsible && n > _collapsed;
    return StatusSection(
      title: 'Activity',
      trailing: Text(
        '$n update${n == 1 ? '' : 's'}',
        style: AppTextStyles.caption.copyWith(color: context.palette.textHint),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ActivityLog(
            entries: e.statusHistory,
            limit: more && !_allActivity ? _collapsed : null,
          ),
          if (more)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _allActivity = !_allActivity),
                icon: AnimatedRotation(
                  turns: _allActivity ? 0.5 : 0,
                  duration: AppMotion.of(context, AppMotion.normal),
                  child: const Icon(Icons.expand_more_rounded),
                ),
                label: Text(_allActivity ? 'Show less' : 'Show all ($n)'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _details(EventModel e, TrackKind k, DateTime now) {
    final edit = _editFor(k, e, now);
    return StatusSection(
      title: 'Event details',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyValueRow(label: 'Level', value: EventFormLogic.levelLabel(e)),
          KeyValueRow(
            label: 'Capacity',
            value: '${Formatters.number(e.totalCapacity)} seats',
          ),
          KeyValueRow(label: 'Tickets', value: e.priceLabel),
          KeyValueRow(label: 'Booking', value: e.bookingMode.label),
          if (ApprovalTracking.submittedAt(e) case final at?
              when e.status != EventStatus.draft)
            KeyValueRow(label: 'Submitted', value: Formatters.dateTime(at)),
          AppSpacing.v16,
          AppButton.outline(
            label: 'Preview event page',
            icon: Icons.visibility_outlined,
            size: AppButtonSize.md,
            onPressed: () => _preview(e),
          ),
          if (edit != null) ...[
            AppSpacing.v8,
            Tooltip(
              message: 'Edit event (Ctrl + E)',
              child: AppButton.outline(
                label: 'Edit event',
                icon: Icons.edit_outlined,
                size: AppButtonSize.md,
                onPressed: edit,
              ),
            ),
          ],
          if (_hasReports(k)) ...[
            AppSpacing.v8,
            AppButton.text(
              label: 'Reports',
              icon: Icons.bar_chart_rounded,
              fullWidth: true,
              onPressed: () => _report(e),
            ),
          ],
        ],
      ),
    );
  }

  /// Published events → Q&A Moderation.
  Widget? _qa(EventModel e) => QaLogic.openStatuses.contains(e.status)
      ? QaModerationEntryCard(
          onOpen: () => context.push(RouteNames.organizerQa(e.id), extra: e),
        )
      : null;

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(EventStatusProvider s, EventModel e, TrackKind k) {
    final now = s.now;
    final feedback = _feedback(e);
    final manage = _manage(e, now);
    final qa = _qa(e);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.xxl,
      ),
      children: [
        if (s.error != null) _paused(s),
        StatusSummaryCard(event: e, onTap: () => _preview(e)).staggered(0),
        AppSpacing.v12,
        _timeline(e, now).staggered(1),
        AppSpacing.v12,
        _status(k, e, now).staggered(2),
        if (feedback != null) ...[AppSpacing.v12, feedback],
        if (manage != null) ...[AppSpacing.v12, manage],
        if (qa != null) ...[AppSpacing.v12, qa],
        if (e.statusHistory.length > 1) ...[
          AppSpacing.v12,
          _activity(e, collapsible: true).staggered(3),
        ],
      ],
    );
  }

  Widget _web(EventStatusProvider s, EventModel e, TrackKind k) {
    final now = s.now;
    final feedback = _feedback(e);
    final manage = _manage(e, now);
    final qa = _qa(e);
    final edit = _editFor(k, e, now);
    return CallbackShortcuts(
      bindings: {
        if (edit != null) ...{
          const SingleActivator(LogicalKeyboardKey.keyE, control: true): edit,
          const SingleActivator(LogicalKeyboardKey.keyE, meta: true): edit,
        },
      },
      child: Focus(
        autofocus: true,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (s.error != null) _paused(s),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            StatusSummaryCard(
                              event: e,
                              coverSize: 132,
                              onTap: () => _preview(e),
                            ).staggered(0),
                            AppSpacing.v20,
                            _timeline(
                              e,
                              now,
                              title: 'Approval progress',
                            ).staggered(1),
                            if (e.statusHistory.isNotEmpty) ...[
                              AppSpacing.v20,
                              _activity(e, collapsible: false).staggered(2),
                            ],
                          ],
                        ),
                      ),
                      AppSpacing.h24,
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _status(k, e, now).staggered(1),
                            if (feedback != null) ...[AppSpacing.v16, feedback],
                            if (manage != null) ...[AppSpacing.v16, manage],
                            if (qa != null) ...[AppSpacing.v16, qa],
                            AppSpacing.v16,
                            _details(e, k, now).staggered(2),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _message(Widget child) => Center(
    child: SingleChildScrollView(padding: AppSpacing.pageAll, child: child),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<EventStatusProvider>();
    context.watch<EventLifecycleProvider>();
    final e = s.event;
    final k = s.kind;
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final Widget body;
        if (!s.loaded) {
          body = const Padding(
            padding: AppSpacing.pageAll,
            child: ShimmerList(itemCount: 4, shrinkWrap: true),
          );
        } else if (e == null || k == null) {
          final err = s.error;
          body = _message(
            err != null
                ? ErrorState(message: err.message, onRetry: s.start)
                : EmptyState(
                    icon: Icons.event_busy_outlined,
                    title: 'Event not found',
                    message: 'It may have been deleted or the link is wrong.',
                    actionLabel: 'Back to dashboard',
                    onAction: () => context.go(RouteNames.organizerDashboard),
                  ),
          );
        } else {
          body = wide ? _web(s, e, k) : _phone(s, e, k);
        }
        // Web: the page bar has the title.
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide
                ? body
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          AppSpacing.md,
                          AppSpacing.page,
                          AppSpacing.sm,
                        ),
                        child: CleanHeader(
                          main: 'Event',
                          soft: 'Status',
                          actions: [
                            if (e != null)
                              CleanIconButton(
                                icon: Icons.visibility_outlined,
                                tooltip: 'Preview event page',
                                onPressed: () => _preview(e),
                              ),
                          ],
                        ),
                      ),
                      Expanded(child: body),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

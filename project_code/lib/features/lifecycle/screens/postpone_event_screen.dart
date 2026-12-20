import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/lifecycle_repository.dart';
import '../../../data/repositories/venue_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/postpone_provider.dart';
import '../../events/logic/event_form_logic.dart';
import '../logic/lifecycle_logic.dart';
import '../widgets/lifecycle_widgets.dart';

/// M22 — Postpone Event (`/o/event/:id/postpone`): new date, time slot
/// and venue (live anti-clash), reason → admin re-approval.
class PostponeEventScreen extends StatelessWidget {
  const PostponeEventScreen({super.key, required this.eventId, this.initial});

  final String eventId;
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => PostponeProvider(
        auth: c.read<AuthProvider>(),
        events: c.read<EventRepository>(),
        venues: c.read<VenueRepository>(),
        repository: c.read<LifecycleRepository?>(),
        eventId: eventId,
        initial: initial,
      )..load(),
      child: const _PostponeView(),
    );
  }
}

class _PostponeView extends StatefulWidget {
  const _PostponeView();

  @override
  State<_PostponeView> createState() => _PostponeViewState();
}

class _PostponeViewState extends State<_PostponeView> {
  final _reason = TextEditingController();
  bool _tried = false;

  PostponeProvider get _p => context.read<PostponeProvider>();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _pickDate() async {
    final today = DateUtilsX.toPkt(_p.now);
    final first = DateTime(today.year, today.month, today.day);
    final d = await showDatePicker(
      context: context,
      helpText: 'NEW EVENT DATE',
      initialDate: _p.day.isBefore(first) ? first : _p.day,
      firstDate: first,
      lastDate: first.add(const Duration(days: 730)),
    );
    if (d != null && mounted) _p.setDay(d);
  }

  Future<void> _pickSlot() async {
    final r = await pickTimeSlot(
      context,
      startMinutes: _p.startMinutes,
      endMinutes: _p.endMinutes,
    );
    if (r != null && mounted) _p.setTimes(r.$1, r.$2);
  }

  Future<void> _pickVenue(EventModel e, bool wide) async {
    final id = await showVenueChoice(
      context,
      wide: wide,
      venues: _p.venues,
      current: _p.venueId,
      seats: e.totalCapacity,
      customName: EventFormLogic.isCustomVenue(e) ? e.venueName : null,
    );
    if (id != null && mounted) _p.setVenue(id);
  }

  Future<void> _toCancel(EventModel e) async {
    final sent = await context.push<bool>(
      RouteNames.organizerCancel(e.id),
      extra: e,
    );
    if (sent == true && mounted) context.pop(true);
  }

  Future<void> _submit() async {
    final p = _p;
    if (!p.canSubmit) {
      setState(() => _tried = true);
      final why =
          p.block ??
          p.scheduleError ??
          p.capacityError ??
          p.reasonError ??
          (p.clashSlot == null ? null : 'This time clashes at the venue.');
      if (why != null) context.showToast(why, type: ToastType.error);
      return;
    }
    final ok = await AppDialog.confirm(
      context,
      title: 'Send for re-approval?',
      message:
          'New schedule: ${Formatters.dateWithDay(p.start)}, '
          '${LifecycleLogic.slotLabel(p.start, p.end)} at ${p.venueName}. '
          'The event stays as it is until the admin decides.',
      confirmLabel: 'Submit',
      icon: Icons.update_rounded,
    );
    if (!ok || !mounted) return;
    try {
      final sent = await p.submit();
      if (!sent || !mounted) return;
      HapticFeedback.mediumImpact();
      if (context.canPop()) {
        context.pop(true); // Event Status shows the live toast
      } else {
        context.showToast(
          'Postpone request sent for approval',
          type: ToastType.success,
        );
        context.go(RouteNames.organizerStatus(p.eventId));
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _notice() => const LifecycleNotice(
    icon: Icons.priority_high_rounded,
    color: AppColors.warning,
    title: 'Schedule Change Notice',
    message:
        'Updating the schedule will require event re-approval from the '
        'Admin team.',
  );

  List<Widget> _fields(PostponeProvider p, EventModel e, bool wide) {
    final open = p.block == null && !p.saving;
    final showSchedule = p.touched || _tried;
    return [
      LifecycleFieldTile(
        icon: Icons.event_outlined,
        label: 'New Event Date',
        value: Formatters.dateWithDay(p.start),
        trailing: Icons.calendar_month_outlined,
        onTap: open ? _pickDate : null,
      ),
      AppSpacing.v12,
      LifecycleFieldTile(
        icon: Icons.schedule_rounded,
        label: 'New Time Slot',
        value: LifecycleLogic.slotLabel(p.start, p.end),
        error: showSchedule ? p.scheduleError : null,
        onTap: open ? _pickSlot : null,
      ),
      AppSpacing.v12,
      LifecycleFieldTile(
        icon: Icons.location_on_outlined,
        label: 'Venue',
        value: p.venueName,
        error: p.capacityError,
        onTap: open ? () => _pickVenue(e, wide) : null,
      ),
      AppSpacing.v12,
      AntiClashRow(
        status: p.clash,
        slot: p.clashSlot,
        start: p.start,
        customPlace: p.venueId.isEmpty,
        changed: p.changed,
        valid: p.scheduleError == null,
      ),
      AppSpacing.v12,
      LifecycleTextCard(
        label: 'Reason for Postponement *',
        controller: _reason,
        maxLength: LifecycleLogic.reasonMax,
        hint: 'Why does the schedule need to change?',
        enabled: open,
        error: _tried ? p.reasonError : null,
        onChanged: p.setReason,
      ),
    ];
  }

  List<Widget> _actions(PostponeProvider p, EventModel e) => [
    DashedActionRow(
      icon: Icons.event_busy_outlined,
      label: 'Request Cancellation',
      onTap: p.block == null && !p.saving ? () => _toCancel(e) : null,
    ),
    AppSpacing.v16,
    Tooltip(
      message: 'Submit (Ctrl + Enter)',
      child: AppButton(
        label: 'Submit for Re-approval',
        icon: Icons.send_rounded,
        isLoading: p.saving,
        onPressed: p.block == null && !p.saving ? _submit : null,
      ),
    ),
  ];

  Widget? _blocked(PostponeProvider p) => switch (p.block) {
    final why? => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: InfoBanner(type: BannerType.error, message: why),
    ).fadeInUp(),
    null => null,
  };

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(PostponeProvider p, EventModel e) {
    final items = <Widget>[
      ?_blocked(p),
      _notice(),
      AppSpacing.v12,
      LifecycleEventCard(event: e),
      AppSpacing.v12,
      ..._fields(p, e, false),
      AppSpacing.v12,
      ..._actions(p, e),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.huge,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        for (final (i, w) in items.indexed)
          w is SizedBox ? w : w.staggered(i ~/ 2),
      ],
    );
  }

  Widget _web(PostponeProvider p, EventModel e) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ?_blocked(p),
                    _notice().staggered(0),
                    AppSpacing.v16,
                    LifecycleEventCard(event: e).staggered(1),
                    AppSpacing.v16,
                    CleanCard(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ..._fields(p, e, true),
                          AppSpacing.v16,
                          ..._actions(p, e),
                        ],
                      ),
                    ).staggered(2),
                  ],
                ),
              ),
              AppSpacing.h24,
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ScheduleCompareCard(
                      event: e,
                      start: p.start,
                      end: p.end,
                      venueName: p.venueName,
                    ).staggered(1),
                    AppSpacing.v16,
                    const LifecycleStepsCard(
                      title: 'What happens next',
                      steps: [
                        'The admin who approved your event reviews the new '
                            'schedule.',
                        'Until then the event, its tickets and its venue '
                            'slot stay as they are.',
                        'Once approved, the new slot is locked and every '
                            'ticket holder is notified.',
                        'Holders who can\'t make the new date may cancel '
                            'for a full refund for a limited time.',
                      ],
                    ).staggered(2),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _state(PostponeProvider p) {
    if (!p.loaded) {
      return const ShimmerList(
        itemCount: 4,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (p.error case final err?) {
      return ErrorState(message: err.message, onRetry: p.load);
    }
    if (p.event == null) {
      return EmptyState(
        icon: Icons.event_busy_outlined,
        title: 'Event not found',
        message: 'It may have been deleted or it is not yours.',
        actionLabel: 'Back to dashboard',
        onAction: () => context.go(RouteNames.organizerDashboard),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PostponeProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final state = _state(p);
        final e = p.event;
        final Widget body = state != null || e == null
            ? SingleChildScrollView(
                padding: AppSpacing.pageAll,
                child: state ?? const SizedBox.shrink(),
              )
            : (wide ? _web(p, e) : _phone(p, e));
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter, control: true):
                _submit,
            const SingleActivator(LogicalKeyboardKey.enter, meta: true):
                _submit,
          },
          child: Scaffold(
            body: SafeArea(
              top: !wide,
              child: wide
                  ? body
                  : Column(
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.page,
                            AppSpacing.md,
                            AppSpacing.page,
                            AppSpacing.sm,
                          ),
                          child: CleanHeader(main: 'Postpone', soft: 'Event'),
                        ),
                        Expanded(child: body),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/lifecycle_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/cancel_request_provider.dart';
import '../logic/lifecycle_logic.dart';
import '../widgets/lifecycle_widgets.dart';

/// M22 — Cancel Event (`/o/event/:id/cancel`): reason, notes and a typed
/// "CANCEL" confirmation → admin approval, then full refunds.
class CancelEventScreen extends StatelessWidget {
  const CancelEventScreen({super.key, required this.eventId, this.initial});

  final String eventId;
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => CancelRequestProvider(
        auth: c.read<AuthProvider>(),
        events: c.read<EventRepository>(),
        repository: c.read<LifecycleRepository?>(),
        eventId: eventId,
        initial: initial,
      )..load(),
      child: const _CancelView(),
    );
  }
}

class _CancelView extends StatefulWidget {
  const _CancelView();

  @override
  State<_CancelView> createState() => _CancelViewState();
}

class _CancelViewState extends State<_CancelView> {
  final _notes = TextEditingController();
  final _typed = TextEditingController();
  bool _tried = false;

  CancelRequestProvider get _p => context.read<CancelRequestProvider>();

  @override
  void dispose() {
    _notes.dispose();
    _typed.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final p = _p;
    if (!p.canSubmit) {
      setState(() => _tried = true);
      final why =
          p.block ??
          p.reasonError ??
          (p.confirmed
              ? null
              : 'Type ${LifecycleLogic.confirmWord} to confirm.');
      if (why != null) context.showToast(why, type: ToastType.error);
      return;
    }
    try {
      final sent = await p.submit();
      if (!sent || !mounted) return;
      HapticFeedback.heavyImpact();
      if (context.canPop()) {
        context.pop(true); // Event Status shows the live toast
      } else {
        context.showToast(
          'Cancel request sent for approval',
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
    icon: Icons.shield_outlined,
    color: AppColors.error,
    title: 'Event Refund Policy',
    message:
        'All ticket holders will receive full automatic refunds once the '
        'cancellation is approved.',
  );

  List<Widget> _form(CancelRequestProvider p) {
    final open = p.block == null && !p.saving;
    final err = _tried ? p.reasonError : null;
    final reasonErr = p.reason == null ? err : null;
    final notesErr = p.reason == null ? null : err;
    final other = p.reason == LifecycleLogic.otherReason;
    return [
      CancelReasonCard(
        value: p.reason,
        error: reasonErr,
        onChanged: open ? p.setReason : null,
      ),
      AppSpacing.v12,
      LifecycleTextCard(
        label: other ? 'Additional Notes *' : 'Additional Notes (Optional)',
        controller: _notes,
        maxLength: LifecycleLogic.notesMax,
        hint: 'Anything the admin should know?',
        enabled: open,
        error: notesErr,
        onChanged: p.setNotes,
      ),
      AppSpacing.v12,
      ConfirmWordCard(
        controller: _typed,
        matched: p.confirmed,
        enabled: open,
        onChanged: p.setTyped,
      ),
    ];
  }

  List<Widget> _actions(CancelRequestProvider p) => [
    Tooltip(
      message: 'Submit (Ctrl + Enter)',
      child: AppButton.danger(
        label: 'Confirm Cancellation Request',
        icon: Icons.delete_outline_rounded,
        isLoading: p.saving,
        onPressed: p.block == null && p.confirmed && !p.saving ? _submit : null,
      ),
    ),
    AppSpacing.v12,
    AppButton.outline(
      label: 'Keep Event Active',
      onPressed: p.saving
          ? null
          : () => context.canPop()
                ? context.pop()
                : context.go(RouteNames.organizerStatus(p.eventId)),
    ),
  ];

  Widget? _blocked(CancelRequestProvider p) => switch (p.block) {
    final why? => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: InfoBanner(type: BannerType.error, message: why),
    ).fadeInUp(),
    null => null,
  };

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(CancelRequestProvider p, EventModel e) {
    final items = <Widget>[
      ?_blocked(p),
      _notice(),
      AppSpacing.v12,
      LifecycleEventCard(event: e),
      AppSpacing.v12,
      ..._form(p),
      AppSpacing.v20,
      ..._actions(p),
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

  Widget _web(CancelRequestProvider p, EventModel e) {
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
                        children: [..._form(p), AppSpacing.v20, ..._actions(p)],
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
                    CancelImpactCard(impact: p.impact, event: e).staggered(1),
                    AppSpacing.v16,
                    const LifecycleStepsCard(
                      title: 'After you submit',
                      color: AppColors.error,
                      steps: [
                        'The admin who approved your event reviews the '
                            'request.',
                        'Ticket sales and the venue slot stay open until '
                            'the admin decides.',
                        'Once approved, every paid booking is refunded in '
                            'full and holders are notified.',
                        'The waitlist is closed and the event moves to '
                            'Cancelled.',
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

  Widget? _state(CancelRequestProvider p) {
    const shimmer = ShimmerList(
      itemCount: 4,
      layout: ShimmerLayout.card,
      padding: EdgeInsets.zero,
      shrinkWrap: true,
    );
    if (!p.loaded && p.event == null) return shimmer;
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
    final p = context.watch<CancelRequestProvider>();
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
                          child: CleanHeader(main: 'Cancel', soft: 'Event'),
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

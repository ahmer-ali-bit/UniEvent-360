import 'package:animations/animations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/constants/enums.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/venue_repository.dart';
import '../../../data/services/cloudinary_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/event_form_provider.dart';
import '../../../providers/settings_provider.dart';
import '../logic/event_form_logic.dart';
import '../widgets/ticket_widgets.dart';
import '../widgets/wizard_widgets.dart';
import 'event_form_steps.dart';
import 'event_preview_screen.dart';

/// Create tab (`/o/create`): a fresh wizard; after submit / discard it
/// starts again with an empty form.
class CreateEventTab extends StatefulWidget {
  const CreateEventTab({super.key});

  @override
  State<CreateEventTab> createState() => _CreateEventTabState();
}

class _CreateEventTabState extends State<CreateEventTab> {
  int _session = 0;

  @override
  Widget build(BuildContext context) => EventFormScreen(
    key: ValueKey(_session),
    onReset: () => setState(() => _session++),
  );
}

/// M18 — Create / Edit Event wizard. New: no [eventId]. Edit / resume a
/// draft: [eventId] (+ [initial] when opened from a list).
/// [onReset] = used as the Create tab (no back button).
class EventFormScreen extends StatefulWidget {
  const EventFormScreen({super.key, this.eventId, this.initial, this.onReset});

  final String? eventId;
  final EventModel? initial;
  final VoidCallback? onReset;

  @override
  State<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends State<EventFormScreen> {
  Future<EventModel?>? _load;

  @override
  void initState() {
    super.initState();
    final id = widget.eventId;
    if (widget.initial == null && id != null) {
      _load = context.read<EventRepository>().fetch(id);
    }
  }

  Widget _form(EventModel? event) => ChangeNotifierProvider(
    create: (c) => EventFormProvider(
      auth: c.read<AuthProvider>(),
      repository: c.read<EventRepository>(),
      venues: c.read<VenueRepository>(),
      cloudinary: c.read<CloudinaryService>(),
      initial: event,
      seatLimit: () =>
          c.read<SettingsProvider?>()?.settings.maxEventCapacityDefault ?? 0,
    )..loadVenues(),
    child: _EventFormView(onReset: widget.onReset),
  );

  Widget _message(String title, String message) => Scaffold(
    appBar: const AppAppBar(title: 'Edit Event'),
    body: Center(
      child: EmptyState(
        icon: Icons.event_busy_outlined,
        title: title,
        message: message,
        actionLabel: 'Back to dashboard',
        onAction: () => context.go(RouteNames.organizerDashboard),
      ),
    ),
  );

  Widget _checked(EventModel? e) {
    final uid = context.read<AuthProvider>().user?.uid;
    if (e == null || e.organizerId != uid) {
      return _message(
        'Event not found',
        'It may have been deleted or the link is wrong.',
      );
    }
    if (EventFormLogic.editMode(e, DateTime.now()) == EventEditMode.locked) {
      return _message(
        "This event can't be edited",
        'Completed and cancelled events are kept as they are.',
      );
    }
    return _form(e);
  }

  @override
  Widget build(BuildContext context) {
    final load = _load;
    final initial = widget.initial;
    if (load == null) return initial == null ? _form(null) : _checked(initial);
    return FutureBuilder<EventModel?>(
      future: load,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Scaffold(
            appBar: AppAppBar(title: 'Edit Event'),
            body: Padding(
              padding: AppSpacing.pageAll,
              child: ShimmerList(itemCount: 5, shrinkWrap: true),
            ),
          );
        }
        if (s.hasError) {
          final err = s.error;
          return _message(
            "Couldn't open the event",
            err is AppException ? err.message : 'Please try again.',
          );
        }
        return _checked(s.data);
      },
    );
  }
}

class _EventFormView extends StatefulWidget {
  const _EventFormView({this.onReset});
  final VoidCallback? onReset;

  @override
  State<_EventFormView> createState() => _EventFormViewState();
}

class _EventFormViewState extends State<_EventFormView> {
  final _scroll = ScrollController();
  int _shownStep = -1;
  bool _reverse = false;
  bool _leaving = false;
  bool _savingDraft = false;

  EventFormProvider get _p => context.read<EventFormProvider>();
  bool get _isTab => widget.onReset != null;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  void _toast(String msg, ToastType type) {
    if (!mounted) return;
    if (type == ToastType.error) HapticFeedback.mediumImpact();
    context.showToast(msg, type: type);
  }

  Future<void> _next() async {
    final p = _p;
    context.unfocus();
    final err = await p.next();
    if (err != null) _toast(err, ToastType.error);
  }

  Future<bool> _saveDraft({bool quiet = false}) async {
    final p = _p;
    if (_savingDraft || !p.canSaveDraft) return false;
    context.unfocus();
    setState(() => _savingDraft = true);
    try {
      await p.saveDraft();
      if (!quiet) _toast('Draft saved', ToastType.success);
      return true;
    } on AppException catch (e) {
      _toast(e.message, ToastType.error);
      return false;
    } finally {
      if (mounted) setState(() => _savingDraft = false);
    }
  }

  Future<void> _submit() async {
    final p = _p;
    if (p.busy) return;
    context.unfocus();
    if (p.minorOnly) return _saveMinor();
    try {
      final saved = await p.submit();
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      await _celebrate(saved, resubmit: p.isResubmit);
      _finish();
    } on AppException catch (e) {
      _toast(e.message, ToastType.error);
    }
  }

  Future<void> _saveMinor() async {
    try {
      await _p.saveMinor();
      _toast('Changes saved', ToastType.success);
      if (mounted) _leave();
    } on AppException catch (e) {
      _toast(e.message, ToastType.error);
    }
  }

  Future<void> _celebrate(EventModel e, {required bool resubmit}) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: SuccessCelebration(
              title: resubmit ? 'Resubmitted!' : 'Submitted for approval!',
              message:
                  '“${e.title}” is now with the admins. You will get a '
                  'notification when it is reviewed.',
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xl),
                child: AppButton(
                  label: 'Go to Dashboard',
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Done (submitted): back to the dashboard; the Create tab starts fresh.
  void _finish() {
    if (!mounted) return;
    setState(() => _leaving = true);
    final reset = widget.onReset;
    context.go(RouteNames.organizerDashboard);
    reset?.call();
  }

  /// Leave without submitting (pushed page pops, tab resets).
  void _leave() {
    if (!mounted) return;
    setState(() => _leaving = true);
    final reset = widget.onReset;
    if (reset != null) {
      reset();
    } else {
      context.pop();
    }
  }

  Future<void> _confirmLeave() async {
    final p = _p;
    if (p.busy) return;
    if (p.canSaveDraft && p.title.trim().isNotEmpty) {
      final choice = await showLeaveWizardDialog(context);
      if (choice == null || !mounted) return;
      if (choice == LeaveChoice.save && !await _saveDraft(quiet: true)) return;
      if (choice == LeaveChoice.save) _toast('Draft saved', ToastType.success);
      _leave();
      return;
    }
    final ok = await AppDialog.destructive(
      context,
      title: 'Discard changes?',
      message: 'Your changes to this event have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (ok) _leave();
  }

  void _onPop(bool didPop) {
    if (didPop) return;
    final p = _p;
    if (p.busy) return;
    if (p.step > 0) {
      context.unfocus();
      p.back();
      return;
    }
    _confirmLeave();
  }

  Future<void> _preview() async {
    final p = _p;
    context.unfocus();
    final r = await context.push<String>(
      RouteNames.organizerPreview(p.eventId),
      extra: EventPreviewArgs(
        event: p.compose(),
        canSubmit: !p.minorOnly,
        fromEditor: true,
        submitLabel: _submitLabel(p, short: false),
      ),
    );
    if (r == EventPreviewArgs.submit && mounted) await _submit();
  }

  // ───────────────────────── Pieces ─────────────────────────

  String _title(EventFormProvider p) {
    if (!p.isEdit) return 'Create Event';
    if (p.initial?.status == EventStatus.draft) return 'Edit Draft';
    return 'Edit Event';
  }

  String _submitLabel(EventFormProvider p, {required bool short}) {
    if (p.minorOnly) return 'Save Changes';
    if (p.isResubmit) return short ? 'Resubmit' : 'Resubmit for Approval';
    return short ? 'Submit' : 'Submit for Approval';
  }

  Widget _banners(EventFormProvider p) {
    final i = p.initial;
    final reason = i?.rejectionReason ?? i?.adminFeedback;
    final items = <Widget>[
      if (!p.isAvailable)
        const InfoBanner(
          type: BannerType.warning,
          message: 'Demo account — events can not be saved.',
        ),
      if (p.minorOnly)
        const InfoBanner(
          message:
              'This event is approved. You can change the description, '
              'tags, images and speakers. Use Postpone for a new date or '
              'venue.',
        ),
      if (i?.status == EventStatus.rejected)
        InfoBanner(
          type: BannerType.error,
          title: 'Rejected by admin',
          message: reason == null || reason.isEmpty
              ? 'Fix the event and resubmit it for approval.'
              : reason,
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final w in items)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: w,
            ),
        ],
      ),
    );
  }

  Widget _stepBody(EventFormProvider p, {required bool wide}) {
    final Widget child = switch (p.step) {
      0 => BasicInfoStep(wide: wide),
      1 => MediaStep(wide: wide),
      2 => const TicketsStep(),
      _ => SettingsStep(onPreview: wide ? null : _preview),
    };
    return PageTransitionSwitcher(
      duration: AppMotion.of(context, AppMotion.slow),
      reverse: _reverse,
      layoutBuilder: (entries) =>
          Stack(alignment: Alignment.topCenter, children: entries),
      transitionBuilder: (child, a, b) => SharedAxisTransition(
        animation: a,
        secondaryAnimation: b,
        transitionType: SharedAxisTransitionType.horizontal,
        fillColor: Colors.transparent,
        child: child,
      ),
      child: KeyedSubtree(key: ValueKey(p.step), child: child),
    );
  }

  Widget _bottomBar(EventFormProvider p, {required bool wide}) {
    final pal = context.palette;
    final last = p.step == EventFormLogic.stepCount - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.md,
        AppSpacing.page,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: pal.surface,
        border: Border(top: BorderSide(color: pal.border)),
      ),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, c) {
            final narrow = c.maxWidth < 400;
            final tiny = c.maxWidth < 340;
            return Row(
              children: [
                if (p.canSaveDraft && tiny)
                  IconButton(
                    tooltip: 'Save draft',
                    onPressed: _savingDraft || p.busy ? null : _saveDraft,
                    icon: _savingDraft
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                  )
                else if (p.canSaveDraft)
                  Tooltip(
                    message: wide ? 'Save draft (Ctrl + S)' : 'Save draft',
                    child: TextButton(
                      onPressed: _savingDraft || p.busy ? null : _saveDraft,
                      child: _savingDraft
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save Draft'),
                    ),
                  ),
                if (!narrow) const Spacer(),
                AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.fast),
                  transitionBuilder: (child, a) =>
                      ScaleTransition(scale: a, child: child),
                  child: p.step == 0
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: IconButton.outlined(
                            tooltip: 'Back',
                            onPressed: p.busy ? null : () => _onPop(false),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                        ),
                ),
                if (last && wide)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: IntrinsicWidth(
                      child: AppButton(
                        label: 'Preview',
                        icon: Icons.visibility_outlined,
                        variant: AppButtonVariant.outline,
                        size: AppButtonSize.md,
                        fullWidth: false,
                        onPressed: p.busy ? null : _preview,
                      ),
                    ),
                  ),
                Flexible(
                  flex: 3,
                  fit: narrow ? FlexFit.tight : FlexFit.loose,
                  child: Tooltip(
                    message: wide
                        ? (last ? 'Ctrl + Enter' : 'Next (Ctrl + Enter)')
                        : '',
                    child: AppButton(
                      label: last
                          ? _submitLabel(p, short: narrow)
                          : tiny
                          ? 'Next'
                          : 'Next: ${EventFormLogic.stepShort[p.step + 1]}',
                      trailingIcon: last ? null : Icons.arrow_forward_rounded,
                      icon: last ? Icons.send_rounded : null,
                      size: AppButtonSize.md,
                      isLoading: p.busy,
                      onPressed: p.busy ? null : (last ? _submit : _next),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(EventFormProvider p) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.xxl,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    WizardHeader(
                      step: p.step,
                      draftState: p.draftState,
                      onRetrySave: _saveDraft,
                    ),
                    _banners(p),
                    AppSpacing.v20,
                    _stepBody(p, wide: false),
                  ],
                ),
              ),
            ),
          ),
        ),
        _bottomBar(p, wide: false),
      ],
    );
  }

  Widget _web(EventFormProvider p) {
    final pal = context.palette;
    final form = Container(
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: pal.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WizardHeader(
                    step: p.step,
                    draftState: p.draftState,
                    onRetrySave: _saveDraft,
                    showBar: false,
                  ),
                  _banners(p),
                  AppSpacing.v24,
                  _stepBody(p, wide: true),
                ],
              ),
            ),
          ),
          _bottomBar(p, wide: true),
        ],
      ),
    );
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'LIVE PREVIEW',
          style: AppTextStyles.label.copyWith(
            color: pal.textSecondary,
            letterSpacing: 0.8,
          ),
        ),
        AppSpacing.v8,
        EventSummaryCard(event: p.compose(), compact: true),
        AppSpacing.v12,
        Text(
          'Ctrl + S saves the draft · Ctrl + Enter goes next · Esc goes back',
          style: AppTextStyles.caption.copyWith(color: pal.textHint),
        ),
      ],
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _saveDraft,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _saveDraft,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () =>
            p.step == EventFormLogic.stepCount - 1 ? _submit() : _next(),
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): () =>
            p.step == EventFormLogic.stepCount - 1 ? _submit() : _next(),
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: LayoutBuilder(
            builder: (context, c) {
              final showSide = c.maxWidth >= 1180;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 260,
                    child: SingleChildScrollView(
                      child: WizardStepRail(
                        step: p.step,
                        stepsDone: p.stepsDone,
                        canOpen: p.canOpen,
                        onOpen: (s) {
                          context.unfocus();
                          p.openStep(s);
                        },
                      ),
                    ),
                  ).fadeInUp(),
                  AppSpacing.h24,
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: form,
                      ),
                    ),
                  ).fadeInUp(),
                  if (showSide) ...[
                    AppSpacing.h24,
                    SizedBox(
                      width: 320,
                      child: SingleChildScrollView(child: side),
                    ).staggered(2),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<EventFormProvider>();
    if (p.step != _shownStep) {
      _reverse = p.step < _shownStep;
      final first = _shownStep == -1;
      _shownStep = p.step;
      if (!first) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.animateTo(
              0,
              duration: AppMotion.of(context, AppMotion.normal),
              curve: AppMotion.emphasized,
            );
          }
        });
      }
    }
    final canPop = _leaving || (!p.busy && p.step == 0 && !p.dirty);
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) => _onPop(didPop),
      child: Scaffold(
        appBar: AppAppBar(
          title: _title(p),
          showBack: !_isTab,
          centerTitle: true,
          actions: [
            if (p.minorOnly)
              TextButton(
                onPressed: p.busy ? null : _saveMinor,
                child: const Text('Save'),
              ),
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: Center(child: StepCountChip(step: p.step)),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: LayoutBuilder(
            builder: (context, c) =>
                c.maxWidth >= 900 || WebFrameScope.active(context)
                ? _web(p)
                : _phone(p),
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/repositories/feedback_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/feedback_provider.dart';
import '../../../providers/settings_provider.dart';
import '../logic/feedback_logic.dart';
import '../widgets/feedback_widgets.dart';

/// M11 — Rate Event (`/feedback/:eventId`): stars + synced emoji row,
/// optional review and quick chips. Attendees only, inside the window.
class RateEventScreen extends StatelessWidget {
  const RateEventScreen({super.key, required this.eventId, this.initial});

  final String eventId;
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => FeedbackProvider(
        auth: c.read<AuthProvider>(),
        settings: c.read<SettingsProvider>(),
        repository: c.read<FeedbackRepository?>(),
        eventId: eventId,
        initial: initial,
      )..load(),
      child: const _RateView(),
    );
  }
}

class _RateView extends StatefulWidget {
  const _RateView();

  @override
  State<_RateView> createState() => _RateViewState();
}

class _RateViewState extends State<_RateView> {
  final _review = TextEditingController();
  late final FeedbackProvider _p = context.read<FeedbackProvider>();
  bool _filled = false;

  @override
  void initState() {
    super.initState();
    _p.addListener(_fill);
  }

  /// Edit mode: put my saved review in the box once.
  void _fill() {
    if (_filled || !_p.loaded) return;
    _filled = true;
    if (_p.review.isNotEmpty) _review.text = _p.review;
  }

  @override
  void dispose() {
    _p.removeListener(_fill);
    _review.dispose();
    super.dispose();
  }

  void _leave() {
    if (context.canPop()) {
      context.pop(true);
    } else {
      final role = context.read<AuthProvider>().user?.role;
      context.go(
        role == null || role == UserRole.student
            ? RouteNames.studentTickets
            : RouteNames.homeFor(role),
      );
    }
  }

  Future<void> _submit() async {
    final p = _p;
    if (!p.canSubmit) {
      final e = p.event;
      final b = p.block;
      final why = b != null && e != null
          ? FeedbackLogic.message(b, e, p.days)
          : FeedbackLogic.ratingError(p.rating) ??
                p.reviewError ??
                (p.changed ? null : 'Nothing changed yet');
      if (why != null) context.showToast(why, type: ToastType.error);
      return;
    }
    final edited = p.editing;
    try {
      final saved = await p.submit();
      if (!saved || !mounted) return;
      HapticFeedback.mediumImpact();
      await _thanks(edited, p.rating);
      if (mounted) _leave();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _thanks(bool edited, int rating) => showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      insetPadding: AppSpacing.pageAll,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: SuccessCelebration(
            title: edited ? 'Feedback updated!' : 'Thank you!',
            message:
                'Your ${FeedbackLogic.emojis[rating - 1]} $rating-star '
                'rating helps improve future events.',
            color: AppColors.accent,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xl),
              child: AppButton(
                label: 'Done',
                onPressed: () => Navigator.of(c).pop(),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  // ───────────────────────── Pieces ─────────────────────────

  String _subtitle(FeedbackProvider p, EventModel e) => switch (p.attendedOn) {
    final at? => 'Attended on ${Formatters.date(at)}',
    null => '${Formatters.date(e.startAt)} · ${e.venueName}',
  };

  Widget _question(BuildContext context) => Text(
    'How was your experience?',
    textAlign: TextAlign.center,
    style: AppTextStyles.h2.copyWith(color: context.palette.textPrimary),
  );

  Widget? _editNote(FeedbackProvider p) {
    final m = p.mine, end = p.windowEnd;
    if (m == null || end == null) return null;
    return InfoBanner(
      icon: Icons.edit_note_rounded,
      message:
          'You rated this event on ${Formatters.date(m.createdAt)}. '
          'You can update it until ${Formatters.date(end)}.',
    );
  }

  /// Stars → label → emojis → review → chips → button → footer.
  List<Widget> _form(FeedbackProvider p) {
    final open = !p.saving;
    final pc = context.palette;
    return [
      _question(context),
      AppSpacing.v16,
      StarRatingPicker(rating: p.rating, onChanged: open ? p.setRating : null),
      RatingLabel(rating: p.rating),
      AppSpacing.v16,
      EmojiRatingRow(rating: p.rating, onChanged: open ? p.setRating : null),
      AppSpacing.v24,
      AppTextField(
        controller: _review,
        hint: 'Share your thoughts... (optional)',
        maxLength: FeedbackLogic.reviewMax,
        maxLines: 6,
        minLines: 4,
        enabled: open,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        onChanged: p.setReview,
      ),
      AppSpacing.v16,
      Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'Quick feedback '),
            TextSpan(
              text: '(optional)',
              style: TextStyle(color: pc.textHint, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        style: AppTextStyles.title.copyWith(color: pc.textPrimary),
      ),
      AppSpacing.v12,
      QuickTagWrap(selected: p.tags, onToggle: open ? p.toggleTag : null),
      AppSpacing.v24,
      Tooltip(
        message: 'Submit (Ctrl + Enter)',
        child: AppButton(
          label: p.editing ? 'Update Feedback' : 'Submit Feedback',
          icon: p.editing ? Icons.edit_rounded : Icons.send_rounded,
          isLoading: p.saving,
          onPressed: p.canSubmit ? _submit : null,
        ),
      ),
      AppSpacing.v12,
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              'Your feedback helps improve future events',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(color: pc.textSecondary),
            ),
          ),
          AppSpacing.h4,
          const Icon(
            Icons.favorite_border_rounded,
            size: 16,
            color: AppColors.accent,
          ),
        ],
      ),
    ];
  }

  Widget _blocked(FeedbackProvider p, EventModel e, FeedbackBlock b) {
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: EmptyState(
        compact: true,
        icon: switch (b) {
          FeedbackBlock.cancelled => Icons.event_busy_rounded,
          FeedbackBlock.notEnded => Icons.schedule_rounded,
          FeedbackBlock.notAttended => Icons.qr_code_scanner_rounded,
          FeedbackBlock.closed => Icons.lock_clock_rounded,
        },
        color: switch (b) {
          FeedbackBlock.cancelled => AppColors.error,
          FeedbackBlock.closed => AppColors.warning,
          _ => AppColors.primary,
        },
        title: FeedbackLogic.title(b),
        message: FeedbackLogic.message(b, e, p.days),
        actionLabel: 'Back',
        onAction: _leave,
      ),
    );
  }

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(FeedbackProvider p, EventModel e) {
    final b = p.block;
    final mine = p.mine;
    final items = <Widget>[
      FeedbackEventCard(event: e, subtitle: _subtitle(p, e)),
      AppSpacing.v20,
      if (b != null) ...[
        _blocked(p, e, b),
        if (mine != null) ...[AppSpacing.v16, MyFeedbackCard(feedback: mine)],
      ] else ...[
        if (_editNote(p) case final note?) ...[note, AppSpacing.v16],
        ..._form(p),
      ],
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

  Widget _web(FeedbackProvider p, EventModel e) {
    final b = p.block;
    final mine = p.mine;
    final left = <Widget>[
      FeedbackEventCard(event: e, subtitle: _subtitle(p, e)),
      AppSpacing.v16,
      EventRatingCard(event: e),
      if (mine != null) ...[AppSpacing.v16, MyFeedbackCard(feedback: mine)],
    ];
    final Widget right = b != null
        ? _blocked(p, e, b)
        : CleanCard(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_editNote(p) case final note?) ...[note, AppSpacing.v20],
                ..._form(p),
              ],
            ),
          );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, w) in left.indexed)
                      w is SizedBox ? w : w.staggered(i ~/ 2),
                  ],
                ),
              ),
              AppSpacing.h24,
              Expanded(flex: 3, child: right.staggered(1)),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _state(FeedbackProvider p) {
    if (!p.loaded) {
      return const ShimmerList(
        itemCount: 4,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    final err = p.error;
    if (err != null && err.code == 'not-found') {
      return EmptyState(
        icon: Icons.event_busy_outlined,
        title: 'Event not found',
        message: 'It may have been removed.',
        actionLabel: 'Back',
        onAction: _leave,
      );
    }
    if (err != null) return ErrorState(message: err.message, onRetry: p.load);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<FeedbackProvider>();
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
                          child: CleanHeader(main: 'Rate', soft: 'Event'),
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

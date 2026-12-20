import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/event_sub_models.dart';
import '../../../data/repositories/qa_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/qa_moderation_provider.dart';
import '../logic/qa_moderation_logic.dart';
import '../widgets/qa_moderation_widgets.dart';

/// M23 — Q&A Moderation (`/o/event/:id/qa` for the event's organizer,
/// `/a/review/:eventId/qa` for admins): stats, filters, sort, reply /
/// edit / delete, pin, hide and reports. Phone = docked composer,
/// web = list + reply panel.
class QaModerationScreen extends StatelessWidget {
  const QaModerationScreen({super.key, required this.eventId, this.initial});

  final String eventId;
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => QaModerationProvider(
        auth: c.read<AuthProvider>(),
        connectivity: c.read<ConnectivityProvider>(),
        repository: c.read<QaRepository?>(),
        eventId: eventId,
        initial: initial,
      )..start(),
      child: const _ModView(),
    );
  }
}

class _ModView extends StatefulWidget {
  const _ModView();

  @override
  State<_ModView> createState() => _ModViewState();
}

class _ModViewState extends State<_ModView> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  late final QaModerationProvider _p = context.read<QaModerationProvider>();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toast(String msg, [ToastType type = ToastType.error]) {
    if (mounted) context.showToast(msg, type: type);
  }

  Future<void> _guard(Future<void> Function() run, [String? done]) async {
    try {
      await run();
      if (done != null) _toast(done, ToastType.success);
    } on AppException catch (e) {
      _toast(e.message);
    }
  }

  // ───────────────────────── Actions ─────────────────────────

  void _reply(QuestionModel q) {
    _text.clear();
    _p.startReply(q);
    _focusSoon();
  }

  void _edit(QuestionModel q, ReplyModel r) {
    _text.value = TextEditingValue(
      text: r.text,
      selection: TextSelection.collapsed(offset: r.text.length),
    );
    _p.startEdit(q, r);
    _focusSoon();
  }

  /// The composer is built on the next frame.
  void _focusSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _focus.requestFocus();
  });

  void _close() {
    _p.closeComposer();
    _focus.unfocus();
  }

  Future<void> _submit() async {
    final editing = _p.editing != null;
    await _guard(() async {
      if (!await _p.submit(_text.text)) return;
      HapticFeedback.mediumImpact();
      _text.clear();
      _focus.unfocus();
      _toast(editing ? 'Reply updated' : 'Reply posted', ToastType.success);
    });
  }

  Future<void> _pin(QuestionModel q) async {
    if (!q.isPinned) {
      final block = _p.pinBlock(q);
      if (block != null) return _toast(block, ToastType.warning);
    }
    await _guard(
      () => _p.togglePin(q),
      q.isPinned ? 'Question unpinned' : 'Pinned to the top',
    );
  }

  Future<void> _hide(QuestionModel q) => _guard(
    () => _p.toggleHidden(q),
    q.isHidden ? 'Question visible again' : 'Question hidden from students',
  );

  Future<void> _reports(QuestionModel q) async {
    final clear = await showReportDetailsSheet(context, q);
    if (clear != true) return;
    await _guard(() => _p.clearReports(q), 'Reports cleared');
  }

  Future<void> _menu(QuestionModel q, QaModMenu m) async {
    switch (m) {
      case QaModMenu.copy:
        await Clipboard.setData(ClipboardData(text: q.text));
        _toast('Question copied', ToastType.success);
      case QaModMenu.reports:
        await _reports(q);
      case QaModMenu.clear:
        await _guard(() => _p.clearReports(q), 'Reports cleared');
    }
  }

  Future<void> _replyAction(
    QuestionModel q,
    ReplyModel r,
    QaReplyAction a,
  ) async {
    switch (a) {
      case QaReplyAction.edit:
        _edit(q, r);
      case QaReplyAction.delete:
        final ok = await AppDialog.destructive(
          context,
          title: 'Delete reply?',
          message: 'Students will no longer see this answer.',
        );
        if (!ok) return;
        await _guard(() => _p.deleteReply(q, r), 'Reply deleted');
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _card(QaModerationProvider p, QuestionModel q) {
    return QaModQuestionCard(
      key: ValueKey(q.id),
      question: q,
      busy: p.isBusy(q.id),
      selected: p.target?.id == q.id,
      onPin: () => _pin(q),
      onReply: () => _reply(q),
      onHide: () => _hide(q),
      onReports: () => _reports(q),
      onMenu: (m) => _menu(q, m),
      replies: QaModReplies(
        question: q,
        expanded: p.isExpanded(q.id),
        replies: p.replies(q.id),
        loading: p.repliesLoading(q.id),
        hasMore: p.moreReplies(q),
        onToggle: () => _guard(() => _p.toggleReplies(q)),
        onMore: () => _guard(() => _p.loadMoreReplies(q)),
        tile: (r) => QaModReplyTile(
          reply: r,
          canEdit: p.canEdit(r),
          canDelete: p.canDelete(r),
          onAction: (a) => _replyAction(q, r, a),
        ),
      ),
    );
  }

  Widget _empty(QaFilter f) {
    final (icon, title, message) = switch (f) {
      QaFilter.all => (
        Icons.forum_outlined,
        'No questions yet',
        'Questions from attendees will appear here.',
      ),
      QaFilter.unanswered => (
        Icons.task_alt_rounded,
        'All caught up',
        'Every visible question has a reply.',
      ),
      QaFilter.pinned => (
        Icons.push_pin_outlined,
        'No pinned questions',
        'Pin up to 3 useful questions to keep them on top.',
      ),
      QaFilter.hidden => (
        Icons.visibility_outlined,
        'Nothing hidden',
        'Hidden questions show up here.',
      ),
      QaFilter.reported => (
        Icons.verified_outlined,
        'No reports',
        'Reported questions show up here, most reported first.',
      ),
    };
    return EmptyState(
      compact: true,
      icon: icon,
      title: title,
      message: message,
    );
  }

  /// Pinned (All tab) → list → Load more, or the empty / error states.
  List<Widget> _feed(QaModerationProvider p) {
    if (!p.ready) {
      return const [
        ShimmerList(
          itemCount: 3,
          layout: ShimmerLayout.card,
          padding: EdgeInsets.zero,
          shrinkWrap: true,
        ),
      ];
    }
    final err = p.listError;
    if (err != null) {
      return [
        ErrorState(compact: true, message: err.message, onRetry: p.retry),
      ];
    }
    if (p.isEmpty) return [_empty(p.filter)];
    final out = <Widget>[];
    var i = 0;
    for (final q in [...p.pinned, ...p.questions]) {
      out
        ..add(_card(p, q).staggered(i++))
        ..add(AppSpacing.v12);
    }
    if (p.hasMore) {
      out.add(
        Center(
          child: p.loadingMore
              ? const SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : PillButton(
                  label: 'Load more',
                  icon: Icons.expand_more_rounded,
                  style: PillButtonStyle.soft,
                  onPressed: p.loadMore,
                ),
        ),
      );
    }
    return out;
  }

  List<Widget> _top(QaModerationProvider p, {Widget? trailing}) => [
    QaStatsGrid(counts: p.counts, filter: p.filter, onFilter: p.setFilter),
    AppSpacing.v16,
    QaModToolbar(
      filter: p.filter,
      order: p.order,
      counts: p.counts,
      onFilter: p.setFilter,
      onOrder: p.setOrder,
      trailing: trailing,
    ).staggered(1),
    AppSpacing.v16,
  ];

  Widget? _composer(QaModerationProvider p, {bool expanded = false}) {
    final q = p.target;
    if (q == null) return null;
    return QaReplyComposer(
      key: ValueKey('${q.id}|${p.editing?.id}'),
      controller: _text,
      focusNode: _focus,
      target: p.find(q.id) ?? q,
      editing: p.editing != null,
      role: context.read<AuthProvider>().user?.role ?? UserRole.organizer,
      posting: p.posting,
      onSubmit: _submit,
      onClose: _close,
      expanded: expanded,
    );
  }

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(QaModerationProvider p) {
    final pc = context.palette;
    final composer = _composer(p);
    return LayoutBuilder(
      builder: (context, c) => Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.sm,
                AppSpacing.page,
                AppSpacing.xxl,
              ),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [..._top(p), ..._feed(p)],
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (child, a) => SizeTransition(
              sizeFactor: a,
              alignment: Alignment.topCenter,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.3),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: composer == null
                ? const SizedBox(width: double.infinity)
                : DecoratedBox(
                    key: const ValueKey('composer'),
                    decoration: BoxDecoration(
                      color: pc.surface,
                      border: Border(top: BorderSide(color: pc.border)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x141E1B4B),
                          blurRadius: 18,
                          offset: Offset(0, -6),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      top: false,
                      // Short screens + keyboard: the composer scrolls.
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: c.maxHeight * 0.7,
                        ),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.page,
                            AppSpacing.xs,
                            AppSpacing.sm,
                            AppSpacing.sm,
                          ),
                          child: composer,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _web(QaModerationProvider p) {
    final pc = context.palette;
    final composer = _composer(p, expanded: true);
    final list = SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ..._top(
                p,
                trailing: CleanIconButton(
                  icon: Icons.info_outline_rounded,
                  tooltip: 'Moderation guide',
                  onPressed: () => showQaModGuide(context),
                ),
              ),
              ..._feed(p),
            ],
          ),
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: list),
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.centerLeft,
          child: composer == null
              ? const SizedBox(height: double.infinity)
              : Container(
                  width: 400,
                  decoration: BoxDecoration(
                    color: pc.surface,
                    border: Border(left: BorderSide(color: pc.border)),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          p.editing != null ? 'Edit reply' : 'Reply',
                          style: AppTextStyles.h3.copyWith(
                            color: pc.textPrimary,
                          ),
                        ),
                        Text(
                          'Ctrl / Cmd + Enter to post · Esc to close',
                          style: AppTextStyles.caption.copyWith(
                            color: pc.textHint,
                          ),
                        ),
                        AppSpacing.v16,
                        composer,
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget? _state(QaModerationProvider p) {
    if (p.loading) {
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
        onAction: _back,
      );
    }
    if (err != null) return ErrorState(message: err.message, onRetry: p.retry);
    if (!p.allowed) {
      return EmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Not your event',
        message:
            'Only the organizer of this event or an admin can moderate '
            'its Q&A.',
        actionLabel: 'Back',
        onAction: _back,
      );
    }
    return null;
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        RouteNames.homeFor(
          context.read<AuthProvider>().user?.role ?? UserRole.organizer,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<QaModerationProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final state = _state(p);
        final Widget body = state != null
            ? SingleChildScrollView(padding: AppSpacing.pageAll, child: state)
            : (wide ? _web(p) : _phone(p));
        return Scaffold(
          body: SafeArea(
            top: !wide,
            bottom: false,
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
                          main: 'Q&A',
                          soft: 'Moderation',
                          subtitle: p.event?.title,
                          actions: [
                            CleanIconButton(
                              icon: Icons.info_outline_rounded,
                              tooltip: 'Moderation guide',
                              onPressed: () => showQaModGuide(context),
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

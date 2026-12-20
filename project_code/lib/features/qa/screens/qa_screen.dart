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
import '../../../providers/qa_provider.dart';
import '../logic/qa_logic.dart';
import '../widgets/qa_widgets.dart';

/// M12 — Event Q&A (`/event/:id/qa`): pinned answers, Latest / Top,
/// likes, replies, report, delete and the composer.
class QaScreen extends StatelessWidget {
  const QaScreen({super.key, required this.eventId, this.initial});

  final String eventId;
  final EventModel? initial;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => QaProvider(
        auth: c.read<AuthProvider>(),
        connectivity: c.read<ConnectivityProvider>(),
        repository: c.read<QaRepository?>(),
        eventId: eventId,
        initial: initial,
      )..start(),
      child: const _QaView(),
    );
  }
}

class _QaView extends StatefulWidget {
  const _QaView();

  @override
  State<_QaView> createState() => _QaViewState();
}

class _QaViewState extends State<_QaView> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late final QaProvider _p = context.read<QaProvider>();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toast(String msg, [ToastType type = ToastType.error]) {
    if (mounted) context.showToast(msg, type: type);
  }

  Future<void> _guard(Future<void> Function() run) async {
    try {
      await run();
    } on AppException catch (e) {
      _toast(e.message);
    }
  }

  void _openEvent(EventModel e) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.event(e.id));
    }
  }

  Future<void> _send() async {
    final err = QaLogic.textError(_text.text);
    if (err != null) return _toast(err);
    await _guard(() async {
      final q = await _p.ask(_text.text);
      if (q == null || !mounted) return;
      HapticFeedback.mediumImpact();
      _text.clear();
      _focus.unfocus();
      _toast('Question posted', ToastType.success);
      if (_scroll.hasClients) {
        await _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _onAction(QuestionModel q, QaMenuAction a) async {
    switch (a) {
      case QaMenuAction.report:
        final reason = await showReportSheet(context);
        if (reason == null) return;
        await _guard(() async {
          final hidden = await _p.report(q, reason);
          _toast(
            hidden
                ? 'Thanks — this question is now hidden for review.'
                : 'Thanks for reporting. The organizer will review it.',
            ToastType.success,
          );
        });
      case QaMenuAction.delete:
        final ok = await AppDialog.destructive(
          context,
          title: 'Delete question?',
          message: 'It will be removed for everyone.',
        );
        if (!ok) return;
        await _guard(() async {
          await _p.delete(q);
          _toast('Question deleted', ToastType.success);
        });
    }
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _card(QaProvider p, QuestionModel q) {
    final card = QuestionCard(
      question: q,
      uid: p.uid,
      mine: p.isMine(q),
      onLike: p.uid == null ? null : () => _guard(() => _p.toggleLike(q)),
      onAction: (a) => _onAction(q, a),
      replies: QaRepliesSection(
        question: q,
        expanded: p.isExpanded(q.id),
        replies: p.replies(q.id),
        loading: p.repliesLoading(q.id),
        hasMore: p.moreReplies(q),
        ribbon: q.isPinned,
        onToggle: () => _guard(() => _p.toggleReplies(q)),
        onMore: () => _guard(() => _p.loadMoreReplies(q)),
      ),
    );
    return Column(
      key: ValueKey(q.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [card, if (p.isMine(q)) const QaJustPosted()],
    );
  }

  /// Pinned → list → Load more (or the empty / error states).
  List<Widget> _feed(QaProvider p) {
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
    final out = <Widget>[];
    var i = 0;
    void add(Widget w) => out
      ..add(w.staggered(i++))
      ..add(AppSpacing.v12);
    final pinned = p.pinned;
    if (pinned.isNotEmpty) {
      add(const QaPinnedLabel());
      for (final q in pinned) {
        add(_card(p, q));
      }
    }
    if (p.sort == QaSort.pinned && pinned.isEmpty) {
      add(
        const EmptyState(
          compact: true,
          icon: Icons.push_pin_outlined,
          title: 'No pinned questions',
          message: 'The organizer pins the most useful answers here.',
        ),
      );
    }
    final err = p.listError;
    if (err != null) {
      add(ErrorState(compact: true, message: err.message, onRetry: p.retry));
      return out;
    }
    if (p.isEmpty && p.sort != QaSort.pinned) {
      add(
        EmptyState(
          compact: true,
          icon: Icons.forum_outlined,
          title: 'No questions yet',
          message: 'Be the first to ask the organizer.',
          actionLabel: p.block == null ? 'Ask a question' : null,
          onAction: p.block == null ? _focus.requestFocus : null,
        ),
      );
    }
    for (final q in p.questions) {
      add(_card(p, q));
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

  Widget _composer(QaProvider p) {
    final b = p.block;
    if (b != null) {
      return InfoBanner(
        icon: b == QaBlock.closed
            ? Icons.lock_outline_rounded
            : Icons.verified_user_outlined,
        message: QaLogic.blockMessage(b),
      );
    }
    final u = context.read<AuthProvider>().user;
    return QaComposer(
      controller: _text,
      focusNode: _focus,
      name: u?.name ?? '',
      photoUrl: u?.photoUrl,
      posting: p.posting,
      onSend: _send,
    );
  }

  QaTabs _tabs(QaProvider p) =>
      QaTabs(selected: p.sort, pinned: p.pinned.length, onSelected: p.setSort);

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(QaProvider p, EventModel e) {
    final pc = context.palette;
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.xxl,
            ),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              QaEventCard(event: e, onOpen: () => _openEvent(e)).staggered(0),
              AppSpacing.v16,
              _tabs(p).staggered(1),
              AppSpacing.v16,
              ..._feed(p),
            ],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: pc.surface,
            border: Border(top: BorderSide(color: pc.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.sm,
                AppSpacing.page,
                AppSpacing.sm,
              ),
              child: _composer(p),
            ),
          ),
        ),
      ],
    );
  }

  Widget _web(QaProvider p, EventModel e) {
    final pc = context.palette;
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CleanCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ask the organizer',
                style: AppTextStyles.h3.copyWith(color: pc.textPrimary),
              ),
              AppSpacing.v4,
              Text(
                'Ctrl / Cmd + Enter to send',
                style: AppTextStyles.caption.copyWith(color: pc.textHint),
              ),
              AppSpacing.v12,
              _composer(p),
            ],
          ),
        ).staggered(0),
        AppSpacing.v20,
        _tabs(p).staggered(1),
        AppSpacing.v16,
        ..._feed(p),
      ],
    );
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QaEventCard(event: e, onOpen: () => _openEvent(e)).staggered(1),
        AppSpacing.v16,
        const QaGuidelinesCard().staggered(2),
      ],
    );
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: main),
              AppSpacing.h24,
              SizedBox(width: 340, child: side),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _state(QaProvider p) {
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
        onAction: () => context.canPop()
            ? context.pop()
            : context.go(
                RouteNames.homeFor(
                  context.read<AuthProvider>().user?.role ?? UserRole.student,
                ),
              ),
      );
    }
    if (err != null) return ErrorState(message: err.message, onRetry: p.retry);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<QaProvider>();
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
                          main: 'Event',
                          soft: 'Q&A',
                          subtitle: e?.title,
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

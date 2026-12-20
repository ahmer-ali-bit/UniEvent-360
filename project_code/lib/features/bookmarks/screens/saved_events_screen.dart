import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/bookmark_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/bookmark_provider.dart';
import '../../../providers/discovery_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../providers/saved_events_provider.dart';
import '../../event_details/logic/event_details_logic.dart';
import '../../shell/web_page.dart';
import '../logic/saved_logic.dart';
import '../widgets/bookmark_widgets.dart';

/// M10 — Saved Events (`/s/bookmarks`, student "Saved" tab).
/// Phone: headline, chips, horizontal cards, swipe to remove.
/// Web / tablet: page header + card grid + footer, keys 1–4 switch chips.
class SavedEventsScreen extends StatelessWidget {
  const SavedEventsScreen({super.key, this.clock});

  /// Tests pin the clock so a run near midnight cannot change the day.
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => SavedEventsProvider(
        auth: c.read<AuthProvider>(),
        bookmarks: c.read<BookmarkProvider>(),
        discovery: c.read<DiscoveryProvider>(),
        repository: c.read<BookmarkRepository?>(),
        clock: clock,
      )..start(),
      child: const _SavedView(),
    );
  }
}

class _SavedView extends StatefulWidget {
  const _SavedView();

  @override
  State<_SavedView> createState() => _SavedViewState();
}

class _SavedViewState extends State<_SavedView> {
  static const _main = 'Saved Events.';
  static const _soft = 'Never miss one.';
  static const _digits = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
  ];

  // ───────────────────────── Actions ─────────────────────────

  void _open(SavedItem i) {
    final e = i.event;
    if (e == null) return;
    context.push(RouteNames.event(e.id), extra: EventDetailsArgs(event: e));
  }

  void _act(SavedItem i, SavedAction a) {
    final e = i.event;
    switch (a) {
      case SavedAction.book when e != null:
        context.push(RouteNames.eventBook(e.id), extra: e);
      case SavedAction.unavailable:
        _remove(i);
      default:
        _open(i);
    }
  }

  /// Ids already being removed — a fast double swipe must not send two
  /// deletes (the second would fail and show a scary error toast).
  final Set<String> _removing = {};

  Future<void> _remove(SavedItem i) async {
    final e = i.event;
    // Use the provider's clock (the one the whole screen renders with), so
    // "past" cannot be judged differently from what the card shows.
    final now = context.read<SavedEventsProvider>().now;
    if (e != null && !SavedLogic.isPast(i, now)) {
      return toggleSaved(context, e, now: now);
    }
    if (!_removing.add(i.id)) return;
    try {
      await context.read<BookmarkProvider>().remove(i.id);
      if (mounted) context.showToast('Removed', type: ToastType.success);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    } finally {
      _removing.remove(i.id);
    }
  }

  Future<void> _sortSheet(SavedEventsProvider p) async {
    final picked = await AppBottomSheet.show<SavedSort>(
      context,
      title: 'Sort by',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in SavedSort.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.label),
              trailing: s == p.sort
                  ? const Icon(Icons.check_rounded, color: AppColors.primary)
                  : null,
              onTap: () => Navigator.of(context, rootNavigator: true).pop(s),
            ),
        ],
      ),
    );
    if (picked != null) p.setSort(picked);
  }

  // ───────────────────────── Pieces ─────────────────────────

  List<PillChoice<SavedFilter>> _choices(SavedEventsProvider p) => [
    for (final f in SavedFilter.values)
      PillChoice(f, f.label, count: f == SavedFilter.all ? null : p.countOf(f)),
  ];

  Widget _countLine(SavedEventsProvider p, {bool sortLabel = true}) {
    final pal = context.palette;
    final count = AnimatedCount(
      value: p.total,
      suffix: p.total == 1 ? ' saved event' : ' saved events',
      style: AppTextStyles.bodyMedium.copyWith(color: pal.textSecondary),
    );
    const icon = Icon(
      Icons.bookmark_rounded,
      size: 18,
      color: AppColors.primary,
    );
    if (!sortLabel) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [icon, AppSpacing.h8, count],
      );
    }
    return Row(
      children: [
        icon,
        AppSpacing.h8,
        Expanded(flex: 3, child: count),
        Expanded(
          flex: 2,
          child: Text(
            p.sort.label,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: pal.textHint),
          ),
        ),
      ],
    );
  }

  /// Loading / error / empty, or null when there are cards.
  Widget? _state(SavedEventsProvider p) {
    if (p.loading) {
      return const ShimmerList(
        itemCount: 3,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    final hasAny = p.items.isNotEmpty || p.past.isNotEmpty;
    if (p.error case final e? when !hasAny) {
      return ErrorState(message: e.message, onRetry: p.refresh);
    }
    if (p.items.isEmpty) {
      final all = p.filter == SavedFilter.all;
      if (all && p.past.isNotEmpty) return null;
      return SavedEmpty(
        filter: p.filter,
        onAction: all
            ? () => context.go(RouteNames.studentExplore)
            : () => p.setFilter(SavedFilter.all),
      ).fadeInUp();
    }
    return null;
  }

  Widget _switcher(SavedEventsProvider p, Widget child) => AnimatedSwitcher(
    duration: AppMotion.of(context, AppMotion.normal),
    switchInCurve: AppMotion.enter,
    switchOutCurve: AppMotion.exit,
    transitionBuilder: (c, a) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.03),
          end: Offset.zero,
        ).animate(a),
        child: c,
      ),
    ),
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.topCenter,
      children: [...previous, ?current],
    ),
    child: KeyedSubtree(
      key: ValueKey('${p.filter}-${p.sort}-${p.loading}'),
      child: child,
    ),
  );

  Widget _past(SavedEventsProvider p, {int columns = 1}) {
    final past = p.past;
    if (past.isEmpty || p.loading) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSpacing.v24,
        PastHeader(count: past.length, open: p.pastOpen, onTap: p.togglePast),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.enter,
          alignment: Alignment.topCenter,
          child: !p.pastOpen
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: _grid(columns, [
                    for (final (n, i) in past.indexed)
                      PastSavedTile(
                        key: ValueKey('past-${i.id}'),
                        item: i,
                        onOpen: i.event == null ? null : () => _open(i),
                        onRemove: () => _remove(i),
                      ).staggered(n),
                  ]),
                ),
        ),
      ],
    );
  }

  Widget _grid(int columns, List<Widget> children) {
    const gap = AppSpacing.lg;
    if (columns == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (n, c) in children.indexed) ...[
            if (n > 0) AppSpacing.v12,
            c,
          ],
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - gap * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final c in children) SizedBox(width: w, child: c),
              ],
            ),
          ],
        );
      },
    );
  }

  // ───────────────────────── Phone ─────────────────────────

  Widget _phoneCard(SavedEventsProvider p, SavedItem i, bool remind, int n) {
    final user = context.read<AuthProvider>().user;
    return Dismissible(
      key: ValueKey('saved-${i.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpacing.xl),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.12),
          borderRadius: CleanCard.radius,
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.favorite_border_rounded, color: AppColors.error),
            SizedBox(width: 6),
            Text(
              'Remove',
              style: TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      onDismissed: (_) => _remove(i),
      child: SavedEventCard(
        item: i,
        user: user,
        now: p.now,
        canRemind: remind,
        onOpen: () => _open(i),
        onAction: () => _act(i, SavedLogic.action(i, user, p.now)),
        onRemove: () => _remove(i),
      ),
    ).staggered(n);
  }

  Widget _phone(SavedEventsProvider p, bool remind) {
    final state = _state(p);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: p.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.md,
              AppSpacing.page,
              AppSpacing.huge,
            ),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: TwoToneTitle(main: _main, soft: _soft),
                  ),
                  AppSpacing.h12,
                  CleanIconButton(
                    icon: Icons.tune_rounded,
                    tooltip: 'Sort',
                    onPressed: () => _sortSheet(p),
                  ),
                ],
              ).fadeInUp(),
              AppSpacing.v20,
              PillChipBar<SavedFilter>(
                choices: _choices(p),
                selected: p.filter,
                onSelected: p.setFilter,
              ).fadeInUp(delay: AppMotion.stagger),
              AppSpacing.v16,
              _countLine(p),
              AppSpacing.v12,
              _switcher(
                p,
                state ??
                    _grid(1, [
                      for (final (n, i) in p.items.indexed)
                        _phoneCard(p, i, remind, n),
                    ]),
              ),
              _past(p),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _sortMenu(SavedEventsProvider p) {
    final pal = context.palette;
    return PopupMenuButton<SavedSort>(
      tooltip: 'Sort',
      initialValue: p.sort,
      onSelected: p.setSort,
      position: PopupMenuPosition.under,
      itemBuilder: (_) => [
        for (final s in SavedSort.values)
          PopupMenuItem(value: s, child: Text(s.label)),
      ],
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        decoration: BoxDecoration(
          color: pal.surfaceVariant,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert_rounded, size: 18, color: pal.textSecondary),
            AppSpacing.h8,
            Text(
              p.sort.label,
              style: AppTextStyles.label.copyWith(color: pal.textPrimary),
            ),
            AppSpacing.h4,
            Icon(Icons.expand_more_rounded, size: 18, color: pal.textHint),
          ],
        ),
      ),
    );
  }

  Widget _web(SavedEventsProvider p, bool remind) {
    final state = _state(p);
    final user = context.read<AuthProvider>().user;
    return Scaffold(
      body: CallbackShortcuts(
        bindings: {
          for (final (n, f) in SavedFilter.values.indexed)
            SingleActivator(_digits[n]): () => p.setFilter(f),
          const SingleActivator(LogicalKeyboardKey.keyR): () => p.refresh(),
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth >= 1100
                  ? 3
                  : box.maxWidth >= 700
                  ? 2
                  : 1;
              return WebPage(
                children: [
                  WebPageHeader(
                    main: _main,
                    soft: _soft,
                    subtitle:
                        'Everything you saved, in one place. '
                        'Press 1–4 to switch filters.',
                    actions: [
                      _sortMenu(p),
                      CleanIconButton(
                        icon: Icons.refresh_rounded,
                        tooltip: 'Refresh (R)',
                        onPressed: p.refresh,
                      ),
                    ],
                  ),
                  AppSpacing.v24,
                  Row(
                    children: [
                      Expanded(
                        child: PillChipBar<SavedFilter>(
                          choices: _choices(p),
                          selected: p.filter,
                          onSelected: p.setFilter,
                        ),
                      ),
                      AppSpacing.h16,
                      _countLine(p, sortLabel: false),
                    ],
                  ).fadeInUp(delay: AppMotion.stagger),
                  AppSpacing.v24,
                  _switcher(
                    p,
                    state ??
                        _grid(cols, [
                          for (final (n, i) in p.items.indexed)
                            SavedGridCard(
                              key: ValueKey('saved-${i.id}'),
                              item: i,
                              user: user,
                              now: p.now,
                              canRemind: remind,
                              onOpen: () => _open(i),
                              onAction: () =>
                                  _act(i, SavedLogic.action(i, user, p.now)),
                              onRemove: () => _remove(i),
                            ).staggered(n),
                        ]),
                  ),
                  _past(p, columns: cols),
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
    final p = context.watch<SavedEventsProvider>();
    final remind = context.watch<NotificationProvider?>()?.canRemind ?? false;
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return wide ? _web(p, remind) : _phone(p, remind);
      },
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/event_categories.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../providers/discovery_provider.dart';
import '../../../providers/search_provider.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../logic/search_filter_state.dart';
import '../widgets/discovery_widgets.dart';
import '../widgets/events_map_view.dart';
import '../widgets/filter_panel.dart';

enum _ResultView { grid, list, map }

/// M05 — Search Results (`/search?q=&preset=&cat=`) and the Student
/// Explore tab ([explore] = true: category chips + map view, no back).
class SearchScreen extends StatelessWidget {
  const SearchScreen({
    super.key,
    this.query = '',
    this.preset,
    this.category,
    this.explore = false,
  });

  final String query;
  final DiscoveryPreset? preset;
  final String? category;
  final bool explore;

  @override
  Widget build(BuildContext context) {
    final base = SearchFilterState.forPreset(preset);
    final cat = category;
    return ChangeNotifierProvider(
      create: (c) => SearchProvider(
        discovery: c.read<DiscoveryProvider>(),
        query: query,
        filters: cat == null || EventCategories.byId(cat).id != cat
            ? base
            : base.copyWith(categories: {cat}),
      ),
      child: _SearchView(explore: explore, initialQuery: query),
    );
  }
}

class _SearchView extends StatefulWidget {
  const _SearchView({required this.explore, required this.initialQuery});

  final bool explore;
  final String initialQuery;

  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  late final _text = TextEditingController(text: widget.initialQuery);
  _ResultView? _view;

  SearchProvider get _s => context.read<SearchProvider>();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final s = _s;
    final picked = await showFilterSheet(
      context,
      initial: s.filters,
      venues: s.venues,
      countFor: s.countFor,
    );
    if (picked != null && mounted) s.setFilters(picked);
  }

  void _setView(_ResultView v) {
    HapticFeedback.selectionClick();
    setState(() => _view = v);
  }

  // ───────────────────────── Controls ─────────────────────────

  Widget _searchField({required bool autofocus}) => AppSearchBar(
    controller: _text,
    autofocus: autofocus,
    hint: 'Search events, speakers, venues...',
    onChanged: _s.setQuery,
  );

  /// [compact] (phone) shows only the option name.
  Widget _sortMenu(SearchProvider s, {bool compact = false}) {
    final p = context.palette;
    return PopupMenuButton<SortOption>(
      tooltip: 'Sort results',
      initialValue: s.sort,
      onSelected: s.setSort,
      position: PopupMenuPosition.under,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.brMd),
      itemBuilder: (_) => [
        for (final o in SortOption.values)
          CheckedPopupMenuItem(
            value: o,
            checked: o == s.sort,
            child: Text(o.label),
          ),
      ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        decoration: BoxDecoration(
          color: p.surfaceVariant,
          borderRadius: AppRadius.brPill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert_rounded, size: 18, color: AppColors.primary),
            AppSpacing.h8,
            Flexible(
              child: Text(
                compact ? s.sort.label : 'Sort by: ${s.sort.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.label.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            AppSpacing.h4,
            Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
          ],
        ),
      ),
    );
  }

  /// Phone Explore: one button switches list ↔ map.
  Widget _mapToggle(_ResultView current) {
    final map = current == _ResultView.map;
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      transitionBuilder: (c, a) => RotationTransition(
        turns: Tween(begin: 0.75, end: 1.0).animate(a),
        child: FadeTransition(opacity: a, child: c),
      ),
      child: CleanIconButton(
        key: ValueKey(map),
        icon: map ? Icons.view_agenda_outlined : Icons.map_outlined,
        tooltip: map ? 'List view' : 'Map view',
        onPressed: () => _setView(map ? _ResultView.list : _ResultView.map),
      ),
    );
  }

  /// Web: pill segmented control (grid / list / map).
  Widget _viewToggle(List<_ResultView> views, _ResultView current) {
    const icons = {
      _ResultView.grid: (Icons.grid_view_rounded, 'Grid view'),
      _ResultView.list: (Icons.view_agenda_outlined, 'List view'),
      _ResultView.map: (Icons.map_outlined, 'Map view'),
    };
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: AppRadius.brPill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final v in views)
            Tooltip(
              message: icons[v]!.$2,
              child: Semantics(
                button: true,
                selected: v == current,
                label: icons[v]!.$2,
                child: GestureDetector(
                  onTap: () => _setView(v),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: AnimatedContainer(
                      duration: d,
                      curve: AppMotion.enter,
                      width: 44,
                      decoration: BoxDecoration(
                        color: v == current ? p.surface : Colors.transparent,
                        borderRadius: AppRadius.brPill,
                        boxShadow: v == current
                            ? cleanShadow(context)
                            : const [],
                      ),
                      child: Icon(
                        icons[v]!.$1,
                        size: 19,
                        color: v == current
                            ? AppColors.primary
                            : p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Category pills with live counts ("All" = no category filter).
  Widget _categoryBar(
    SearchProvider s, {
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    final f = s.filters;
    final counts = <String, int>{};
    for (final e in s.discovery.events) {
      counts[e.category] = (counts[e.category] ?? 0) + 1;
    }
    final selected = switch (f.categories.length) {
      0 => '',
      1 => f.categories.first,
      _ => '*',
    };
    return PillChipBar<String>(
      padding: padding,
      selected: selected,
      choices: [
        PillChoice('', 'All', count: s.discovery.events.length),
        for (final c in EventCategories.all)
          PillChoice(c.id, c.label, count: counts[c.id]),
      ],
      onSelected: (id) => s.setFilters(
        f.copyWith(categories: id.isEmpty || id == selected ? const {} : {id}),
      ),
    );
  }

  Widget _countLine(SearchProvider s) {
    final p = context.palette;
    final n = s.results.length;
    return Row(
      children: [
        Flexible(
          child: AnimatedCount(
            value: n,
            suffix: n == 1 ? ' event found' : ' events found',
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
        ),
        if (s.searchingServer) ...[
          AppSpacing.h8,
          const SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ],
      ],
    );
  }

  /// Removable chips for every active filter.
  Widget _activeChips(
    SearchProvider s, {
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    final f = s.filters;
    final day = DateFormat('MMM d');
    final items = <(String, IconData?, SearchFilterState)>[
      if (f.preset case final p?)
        (p.label, p.icon, f.copyWith(clearPreset: true)),
      if (f.price != PriceFilter.all)
        (f.price.label, null, f.copyWith(price: PriceFilter.all)),
      if (f.date != DateFilter.any)
        (
          f.hasCustomRange
              ? '${day.format(f.from!)} – ${day.format(f.to!)}'
              : f.date.label,
          Icons.event_rounded,
          f.withoutDate(),
        ),
      for (final d in f.departments)
        (
          d,
          Icons.account_balance_outlined,
          f.copyWith(departments: SearchFilterState.toggle(f.departments, d)),
        ),
      for (final l in f.levels)
        (
          l.label,
          Icons.layers_outlined,
          f.copyWith(levels: SearchFilterState.toggle(f.levels, l)),
        ),
      if (f.venue case final v?)
        (v, Icons.location_on_outlined, f.copyWith(clearVenue: true)),
      for (final c in f.categories)
        (
          EventCategories.byId(c).label,
          EventCategories.byId(c).icon,
          f.copyWith(categories: SearchFilterState.toggle(f.categories, c)),
        ),
    ];
    return AnimatedSize(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.enter,
      alignment: Alignment.topCenter,
      child: items.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: padding,
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final (label, icon, next) in items)
                      InputChip(
                        label: Text(label),
                        avatar: icon == null ? null : Icon(icon, size: 16),
                        onDeleted: () => s.setFilters(next),
                        deleteButtonTooltipMessage: 'Remove',
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    TextButton(
                      onPressed: s.clearFilters,
                      child: const Text('Clear all'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  // ───────────────────────── Results ─────────────────────────

  /// Loading / error / empty, or null when there are results.
  Widget? _state(SearchProvider s, {required bool grid}) {
    if (!s.loaded) {
      return ShimmerList(
        itemCount: 5,
        layout: grid ? ShimmerLayout.grid : ShimmerLayout.listTile,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    final err = s.error;
    if (err != null && s.results.isEmpty) {
      return ErrorState(message: err.message, onRetry: s.refresh);
    }
    if (s.results.isEmpty) {
      final filtered = !s.filters.isEmpty;
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No events found',
        message: filtered
            ? 'Try removing a filter or searching for something else.'
            : s.query.isEmpty
            ? 'No upcoming events right now. Check back soon.'
            : 'Nothing matches "${s.query}". Try a different word.',
        actionLabel: filtered ? 'Clear filters' : null,
        onAction: filtered ? s.clearFilters : null,
      );
    }
    return null;
  }

  Widget _loadMore(SearchProvider s) {
    if (!s.hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Center(
        child: s.loadingMore
            ? const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            : TextButton.icon(
                onPressed: s.loadMore,
                icon: const Icon(Icons.expand_more_rounded),
                label: const Text('Load more events'),
              ),
      ),
    );
  }

  Widget _results(
    SearchProvider s,
    _ResultView view, {
    required EdgeInsets padding,
    bool edge = false,
  }) {
    final user = s.discovery.user;
    final state = _state(s, grid: view == _ResultView.grid);
    if (view == _ResultView.map && state == null) {
      return ClipRRect(
        borderRadius: edge ? BorderRadius.zero : CleanCard.radius,
        child: EventsMapView(events: s.results, user: user),
      );
    }
    final items = s.results;
    final List<Widget> children = state != null
        ? [Padding(padding: padding, child: state)]
        : [
            if (view == _ResultView.grid)
              Padding(
                padding: padding,
                child: DiscoveryGrid(
                  events: items,
                  user: user,
                  now: s.discovery.now,
                  rows: 0,
                ),
              )
            else
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: padding.copyWith(
                    top: i == 0 ? padding.top : 0,
                    bottom: AppSpacing.lg,
                  ),
                  child: DiscoveryListTile(
                    key: ValueKey(items[i].id),
                    event: items[i],
                    user: user,
                  ).staggered(i),
                ),
            _loadMore(s),
          ];
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 300 && s.hasMore) s.loadMore();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(
            top: AppSpacing.lg,
            bottom: edge ? AppSpacing.huge : AppSpacing.xxl,
          ),
          children: children,
        ),
      ),
    );
  }

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(SearchProvider s) {
    final explore = widget.explore;
    final view = _view == _ResultView.map && explore
        ? _ResultView.map
        : _ResultView.list;
    const pad = EdgeInsets.symmetric(horizontal: AppSpacing.page);
    final filter = FilterSquareButton(
      count: s.filters.activeCount,
      onTap: _openFilters,
    );
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSpacing.v12,
          if (explore) ...[
            Padding(
              padding: pad,
              child: Row(
                children: [
                  const Expanded(
                    child: TwoToneTitle(main: 'Explore', soft: 'events.'),
                  ),
                  _mapToggle(view),
                  AppSpacing.h4,
                  const NotificationBellButton(),
                ],
              ),
            ).fadeInUp(),
            AppSpacing.v16,
          ],
          Padding(
            padding: pad,
            child: Row(
              children: [
                if (!explore) ...[
                  CleanIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  AppSpacing.h8,
                ],
                Expanded(child: _searchField(autofocus: !explore)),
                AppSpacing.h8,
                filter,
              ],
            ),
          ).fadeInUp(delay: AppMotion.stagger),
          if (explore) ...[AppSpacing.v16, _categoryBar(s, padding: pad)],
          AppSpacing.v16,
          Padding(
            padding: pad,
            child: Row(
              children: [
                Expanded(child: _countLine(s)),
                AppSpacing.h12,
                Flexible(child: _sortMenu(s, compact: true)),
              ],
            ),
          ),
          _activeChips(s, padding: pad.copyWith(top: AppSpacing.sm)),
          AppSpacing.v4,
          Expanded(
            child: AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.normal),
              child: KeyedSubtree(
                key: ValueKey(view),
                child: _results(s, view, padding: pad, edge: true),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterPanel(SearchProvider s) {
    final p = context.palette;
    return Container(
      width: 300,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: CleanCard.radius,
        border: context.isDark ? Border.all(color: p.border) : null,
        boxShadow: cleanShadow(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: p.primarySoft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                AppSpacing.h12,
                Expanded(
                  child: Text(
                    'Filters',
                    style: AppTextStyles.h3.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: s.filters.activeCount == 0
                      ? null
                      : () => s.setFilters(
                          SearchFilterState(preset: s.filters.preset),
                        ),
                  child: const Text('Reset'),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.sm,
                AppSpacing.xl,
                AppSpacing.xl,
              ),
              child: FilterPanel(
                value: s.filters,
                venues: s.venues,
                onChanged: s.setFilters,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _web(SearchProvider s) {
    final explore = widget.explore;
    final views = [
      _ResultView.grid,
      _ResultView.list,
      if (explore) _ResultView.map,
    ];
    final view = views.contains(_view) ? _view! : _ResultView.grid;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xxxl,
        AppSpacing.xxl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TwoToneTitle(
                      main: explore ? 'Explore' : 'Search',
                      soft: explore ? 'every event.' : 'results.',
                      size: 36,
                    ),
                    AppSpacing.v8,
                    _countLine(s),
                  ],
                ),
              ),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: _searchField(autofocus: !explore),
                ),
              ),
              AppSpacing.h12,
              _sortMenu(s),
              AppSpacing.h12,
              _viewToggle(views, view),
            ],
          ).fadeInUp(),
          AppSpacing.v24,
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                  child: _filterPanel(s),
                ).fadeInUp(delay: AppMotion.stagger),
                const SizedBox(width: AppSpacing.xxxl),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (explore) _categoryBar(s),
                      _activeChips(
                        s,
                        padding: const EdgeInsets.only(top: AppSpacing.md),
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: AppMotion.of(context, AppMotion.normal),
                          child: KeyedSubtree(
                            key: ValueKey(view),
                            child: view == _ResultView.list
                                ? _webList(s)
                                : _results(
                                    s,
                                    view,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.xs,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Web list view: two columns of list tiles.
  Widget _webList(SearchProvider s) {
    final state = _state(s, grid: false);
    if (state != null) return state;
    final user = s.discovery.user;
    final items = s.results;
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xs,
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.xxl,
        ),
        children: [
          for (var r = 0; r < items.length; r += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = r; i < r + 2; i++) ...[
                      if (i > r) AppSpacing.h16,
                      Expanded(
                        child: i < items.length
                            ? DiscoveryListTile(
                                key: ValueKey(items[i].id),
                                event: items[i],
                                user: user,
                              ).staggered(i)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          _loadMore(s),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SearchProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(body: wide ? _web(s) : _phone(s));
      },
    );
  }
}

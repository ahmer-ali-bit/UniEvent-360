import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/audit_log_model.dart';
import '../../../data/repositories/audit_repository.dart';
import '../../../providers/audit_log_provider.dart';
import '../logic/audit_logic.dart';
import '../widgets/audit_widgets.dart';

/// M30 — Audit Logs (`/x/audit` tab for the Super Admin, `/system/audit`
/// for Admins): filters, monthly count, read-only timeline with inline
/// details + diff, search and CSV / PDF export.
class AuditLogsScreen extends StatelessWidget {
  const AuditLogsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => AuditLogProvider(repo: c.read<AuditRepository>())..load(),
      child: const _AuditView(),
    );
  }
}

class _AuditView extends StatefulWidget {
  const _AuditView();

  @override
  State<_AuditView> createState() => _AuditViewState();
}

class _AuditViewState extends State<_AuditView> {
  static const _maxWidth = 1100.0;

  final _open = <String>{};
  final _search = TextEditingController();
  bool _searchOpen = false;

  AuditLogProvider get _a => context.read<AuditLogProvider>();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  /// Sheet on phones, dialog on wide screens.
  Future<T?> _choose<T>({
    required bool wide,
    required String title,
    required Widget Function(BuildContext context) body,
  }) {
    if (!wide) {
      return AppBottomSheet.show<T>(
        context,
        title: title,
        child: Builder(builder: body),
      );
    }
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 460,
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: AppTextStyles.h3.copyWith(
                          color: ctx.palette.textPrimary,
                        ),
                      ),
                    ),
                    CloseButton(onPressed: () => Navigator.of(ctx).pop()),
                  ],
                ),
                AppSpacing.v8,
                Flexible(
                  child: SingleChildScrollView(child: Builder(builder: body)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickAction(bool wide) async {
    final current = _a.filter.action;
    final picked = await _choose<(AuditAction?,)>(
      wide: wide,
      title: 'Action type',
      body: (ctx) => Column(
        children: [
          AuditOptionTile(
            label: 'All actions',
            icon: Icons.all_inclusive_rounded,
            selected: current == null,
            onTap: () => Navigator.of(ctx).pop((null,)),
          ),
          for (final a in AuditAction.values)
            AuditOptionTile(
              label: a.label,
              selected: current == a,
              onTap: () => Navigator.of(ctx).pop((a,)),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    await _a.setAction(picked.$1);
  }

  Future<void> _pickActor(bool wide) async {
    final picked = await _choose<AuditActor>(
      wide: wide,
      title: 'Actor (User)',
      body: (_) =>
          ActorPicker(search: _a.staff, selected: _a.filter.actor?.uid),
    );
    if (picked == null || !mounted) return;
    await _a.setActor(picked.uid.isEmpty ? null : picked);
  }

  Future<void> _pickRange(bool wide) async {
    final f = _a.filter;
    final span = await _choose<AuditSpan>(
      wide: wide,
      title: 'Date range',
      body: (ctx) => Column(
        children: [
          for (final s in AuditSpan.values)
            AuditOptionTile(
              label: s.label,
              icon: s == AuditSpan.custom
                  ? Icons.edit_calendar_rounded
                  : Icons.calendar_today_rounded,
              selected: f.span == s,
              onTap: () => Navigator.of(ctx).pop(s),
            ),
        ],
      ),
    );
    if (span == null || !mounted) return;
    if (span != AuditSpan.custom) return _a.setSpan(span);
    final p = DateUtilsX.nowPkt(_a.now);
    final today = DateTime(p.year, p.month, p.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year - 3),
      lastDate: today,
      initialDateRange: switch ((f.from, f.to)) {
        (final s?, final e?) => DateTimeRange(start: s, end: e),
        _ => DateTimeRange(
          start: DateTime(today.year, today.month),
          end: today,
        ),
      },
      helpText: 'Audit log dates (PKT)',
      saveText: 'Apply',
    );
    if (picked == null || !mounted) return;
    await _a.setSpan(AuditSpan.custom, from: picked.start, to: picked.end);
  }

  Future<void> _export(bool wide) async {
    final total = _a.total;
    final fmt = await _choose<String>(
      wide: wide,
      title: 'Export logs',
      body: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Current filters · '
            '${total == null ? 'all matching logs' : '${Formatters.number(total)} logs'}'
            ' (max ${Formatters.number(AuditLogic.exportCap)}).',
            style: AppTextStyles.caption.copyWith(
              color: ctx.palette.textSecondary,
            ),
          ),
          AppSpacing.v8,
          AuditOptionTile(
            label: 'PDF report',
            subtitle: 'Printable table',
            icon: Icons.picture_as_pdf_outlined,
            color: AppColors.error,
            onTap: () => Navigator.of(ctx).pop('pdf'),
          ),
          AuditOptionTile(
            label: 'CSV data',
            subtitle: 'Opens in Excel / Sheets',
            icon: Icons.table_chart_outlined,
            color: AppColors.success,
            onTap: () => Navigator.of(ctx).pop('csv'),
          ),
        ],
      ),
    );
    if (fmt == null || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & const Size(1, 1);
    try {
      if (fmt == 'pdf') {
        await _a.exportPdf();
      } else {
        await _a.exportCsv(origin: origin);
      }
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  void _toggleSearch() {
    setState(() => _searchOpen = !_searchOpen);
    if (!_searchOpen && _search.text.isNotEmpty) {
      _search.clear();
      _a.setSearch('');
    }
  }

  void _clear() {
    _search.clear();
    setState(() => _searchOpen = false);
    _a.clear();
  }

  void _toggle(AuditLogModel l) {
    final a = _a;
    setState(() {
      if (!_open.remove(l.id)) _open.add(l.id);
    });
    if (_open.contains(l.id)) {
      a.loadUser(l.actorId);
      if (l.targetType == 'user' && AuditLogic.targetEmail(l) == null) {
        a.loadUser(l.targetId);
      }
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 600) {
      _a.loadMore();
    }
    return false;
  }

  // ───────────────────────── Sections ─────────────────────────

  Widget _searchField(AuditLogProvider a) {
    final p = context.palette;
    return AnimatedSize(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !_searchOpen
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSearchBar(
                    controller: _search,
                    autofocus: true,
                    hint: 'Search target name or exact ID',
                    onChanged: a.setSearch,
                    onSubmitted: a.setSearch,
                  ),
                  if (a.filter.searching) ...[
                    AppSpacing.v4,
                    Text(
                      '${a.filter.search.label} · all dates',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  String _actorLabel(AuditFilter f) => f.actor?.name ?? 'All Actors';

  Widget _filtersWide(AuditLogProvider a) {
    final f = a.filter;
    return CleanCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AuditFilterField(
              label: 'Action type',
              value: f.action?.label ?? 'All',
              onTap: () => _pickAction(true),
            ),
          ),
          AppSpacing.h16,
          Expanded(
            child: AuditFilterField(
              label: 'Actor (User)',
              icon: Icons.person_outline_rounded,
              value: _actorLabel(f),
              onTap: () => _pickActor(true),
            ),
          ),
          AppSpacing.h16,
          Expanded(
            child: AuditFilterField(
              label: 'Date range',
              icon: Icons.calendar_month_outlined,
              value: f.rangeLabel(a.now),
              enabled: !f.searching,
              onTap: () => _pickRange(true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filtersPhone(AuditLogProvider a) {
    final f = a.filter;
    final changed = f != const AuditFilter().withSearch(f.search);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          AnimatedSize(
            duration: AppMotion.of(context, AppMotion.fast),
            child: changed
                ? Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: ActionChip(
                      avatar: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Clear'),
                      onPressed: _clear,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          AuditFilterPill(
            icon: Icons.filter_list_rounded,
            label: f.action?.label ?? 'All actions',
            active: f.action != null,
            onTap: () => _pickAction(false),
          ),
          AppSpacing.h8,
          AuditFilterPill(
            icon: Icons.person_outline_rounded,
            label: _actorLabel(f),
            active: f.actor != null,
            onTap: () => _pickActor(false),
          ),
          AppSpacing.h8,
          AuditFilterPill(
            icon: Icons.calendar_month_outlined,
            label: f.span == AuditSpan.custom
                ? f.rangeLabel(a.now)
                : f.span.label,
            active: f.span != AuditSpan.thisMonth,
            enabled: !f.searching,
            onTap: () => _pickRange(false),
          ),
        ],
      ),
    );
  }

  Widget _banners(AuditLogProvider a, {required bool wide}) {
    final f = a.filter;
    final count = AuditCountBanner(
      total: a.total,
      phrase: f.searching ? 'found' : f.span.phrase,
      matching: f.narrowed || f.searching,
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [count, AppSpacing.v8, const AuditLockBanner()],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 3, child: count),
          AppSpacing.h24,
          const Expanded(flex: 2, child: AuditLockBanner()),
        ],
      ),
    );
  }

  Widget? _state(AuditLogProvider a, {required bool compact}) {
    if (a.loading) return AuditTimelineSkeleton(compact: compact);
    if (a.error case final e? when a.items.isEmpty) {
      return ErrorState(message: e.message, onRetry: a.refresh);
    }
    if (a.items.isEmpty) {
      return EmptyState(
        icon: Icons.policy_outlined,
        title: 'No logs found',
        message: a.filter.searching
            ? 'Nothing matches this search. Names are searched from the '
                  'start; IDs must be exact.'
            : 'No admin action matches these filters yet.',
        actionLabel: a.filter == const AuditFilter() ? null : 'Clear filters',
        onAction: a.filter == const AuditFilter() ? null : _clear,
      );
    }
    return null;
  }

  Widget _footer(AuditLogProvider a) {
    final p = context.palette;
    if (a.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }
    if (a.hasMore) {
      return Center(
        child: TextButton.icon(
          onPressed: a.loadMore,
          icon: const Icon(Icons.expand_more_rounded),
          label: const Text('Load more'),
        ),
      );
    }
    if (a.items.isEmpty || a.loading) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lock_outline_rounded, size: 14, color: p.textHint),
          AppSpacing.h4,
          Flexible(
            child: Text(
              'End of the audit trail · ${Formatters.number(a.items.length)} '
              'shown',
              style: AppTextStyles.caption.copyWith(color: p.textHint),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(AuditLogProvider a, int i, {required bool compact}) {
    final l = a.items[i];
    return AuditTimelineTile(
      key: ValueKey(l.id),
      log: l,
      compact: compact,
      first: i == 0,
      last: i == a.items.length - 1 && !a.hasMore,
      expanded: _open.contains(l.id),
      onToggle: () => _toggle(l),
      actor: a.userOf(l.actorId),
      target: l.targetType == 'user' ? a.userOf(l.targetId) : null,
    ).staggered(i % 20 < 8 ? i % 20 : 8);
  }

  Widget _heading(AuditLogProvider a) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Audit Logs',
                style: AppTextStyles.h1.copyWith(color: p.textPrimary),
              ),
              AppSpacing.v4,
              Text(
                'Track all system activities and administrative actions',
                style: AppTextStyles.body.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
        AuditSquareButton(
          icon: Icons.ios_share_rounded,
          label: 'Export',
          busy: a.exporting,
          onTap: () => _export(true),
        ),
        AppSpacing.h12,
        AuditSquareButton(
          icon: Icons.search_rounded,
          label: 'Search',
          active: _searchOpen,
          onTap: _toggleSearch,
        ),
      ],
    );
  }

  // ───────────────────────── Build ─────────────────────────

  Widget _list(AuditLogProvider a, {required bool wide}) {
    final compact = !wide;
    final state = _state(a, compact: compact);
    final header = <Widget>[
      if (wide) ...[_heading(a).fadeInUp(), AppSpacing.v20],
      _searchField(a),
      (wide ? _filtersWide(a) : _filtersPhone(a)).fadeInUp(
        delay: const Duration(milliseconds: 60),
      ),
      SizedBox(height: wide ? AppSpacing.xl : AppSpacing.md),
      _banners(
        a,
        wide: wide,
      ).fadeInUp(delay: const Duration(milliseconds: 120)),
      SizedBox(height: wide ? AppSpacing.xxl : AppSpacing.lg),
      ?state,
    ];
    final count = state == null ? a.items.length : 0;
    Widget frame(Widget child) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? _maxWidth : 640),
        child: child,
      ),
    );
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: RefreshIndicator(
        onRefresh: a.refresh,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: wide
              ? const EdgeInsets.all(AppSpacing.xxl)
              : const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.xs,
                  AppSpacing.page,
                  AppSpacing.xxxl,
                ),
          itemCount: header.length + count + 1,
          itemBuilder: (context, i) {
            if (i < header.length) return frame(header[i]);
            final j = i - header.length;
            if (j < count) return frame(_tile(a, j, compact: compact));
            return frame(_footer(a));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AuditLogProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        if (wide) return Scaffold(body: _list(a, wide: true));
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.md,
                    AppSpacing.page,
                    AppSpacing.sm,
                  ),
                  child: CleanHeader(
                    main: 'Audit',
                    soft: 'Logs',
                    subtitle: 'Every admin action — read-only',
                    actions: [
                      CleanIconButton(
                        icon: Icons.ios_share_rounded,
                        tooltip: 'Export',
                        onPressed: a.exporting ? null : () => _export(false),
                      ),
                      CleanIconButton(
                        icon: _searchOpen
                            ? Icons.search_off_rounded
                            : Icons.search_rounded,
                        tooltip: _searchOpen ? 'Close search' : 'Search',
                        onPressed: _toggleSearch,
                      ),
                    ],
                  ),
                ),
                Expanded(child: _list(a, wide: false)),
              ],
            ),
          ),
        );
      },
    );
  }
}

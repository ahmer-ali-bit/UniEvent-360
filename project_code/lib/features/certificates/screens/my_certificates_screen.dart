import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/certificate_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/certificates_provider.dart';
import '../../profile/widgets/account_web_kit.dart';
import '../logic/certificate_logic.dart';
import '../widgets/certificate_widgets.dart';

/// M14 — My Certificates (`/certificates`): one card per completed event
/// I attended, search, PDF download. Phone: header + 2-column grid.
/// Web: Account center page with a 3-column grid.
class MyCertificatesScreen extends StatelessWidget {
  const MyCertificatesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => CertificatesProvider(
        auth: c.read<AuthProvider>(),
        repo: c.read<CertificateRepository?>(),
      )..start(),
      child: const _CertificatesView(),
    );
  }
}

class _CertificatesView extends StatefulWidget {
  const _CertificatesView();

  @override
  State<_CertificatesView> createState() => _CertificatesViewState();
}

class _CertificatesViewState extends State<_CertificatesView> {
  final _search = TextEditingController();
  bool _searchOpen = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  void _open(CertificateModel c) =>
      context.push(RouteNames.certificate(c.ticketId));

  void _browse() {
    final role = context.read<AuthProvider>().user?.role;
    context.go(
      role == null || role == UserRole.student
          ? RouteNames.studentExplore
          : RouteNames.homeFor(role),
    );
  }

  Future<void> _download(CertificatesProvider p, CertificateModel c) async {
    try {
      final bytes = await p.pdf(c);
      if (bytes == null || !mounted) return;
      await p.save(bytes, c);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    } catch (_) {
      if (mounted) {
        context.showToast('Could not save the PDF', type: ToastType.error);
      }
    }
  }

  void _toggleSearch(CertificatesProvider p) {
    setState(() => _searchOpen = !_searchOpen);
    if (!_searchOpen) {
      _search.clear();
      p.search('');
    }
  }

  bool _onScroll(CertificatesProvider p, ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical &&
        n.metrics.extentAfter < 400 &&
        p.hasMore) {
      p.loadMore();
    }
    return false;
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget? _state(CertificatesProvider p) {
    if (p.loading) {
      return const ShimmerList(
        itemCount: 3,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    if (p.error case final e?) {
      return ErrorState(message: e.message, onRetry: p.refresh);
    }
    if (p.all.isEmpty) return EarnMoreCard(onBrowse: _browse, big: true);
    if (p.shown.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No matches',
        message: 'No certificate matches "${p.query}".',
        compact: true,
        actionLabel: 'Clear search',
        onAction: () {
          _search.clear();
          p.search('');
        },
      );
    }
    return null;
  }

  Widget _grid(CertificatesProvider p, int columns, double width) {
    final cardWidth = (width - AppSpacing.md * (columns - 1)) / columns;
    return CertificateGrid(
      columns: columns,
      children: [
        for (final c in p.shown)
          CertificateCard(
            key: ValueKey(c.code),
            certificate: c,
            compact: cardWidth < 190,
            busy: p.busyCode == c.code,
            onOpen: () => _open(c),
            onDownload: p.busyCode == null ? () => _download(p, c) : null,
          ),
      ],
    );
  }

  Widget _footer(CertificatesProvider p) {
    if (p.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
      );
    }
    if (p.hasMore) {
      return Center(
        child: TextButton.icon(
          onPressed: p.loadMore,
          icon: const Icon(Icons.expand_more_rounded),
          label: const Text('Load more'),
        ),
      );
    }
    return p.query.isEmpty
        ? EarnMoreCard(onBrowse: _browse).fadeInUp()
        : const SizedBox.shrink();
  }

  Widget _content(CertificatesProvider p, int columns, double width) {
    final state = _state(p);
    final Widget child = state != null
        ? state.fadeInUp()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [_grid(p, columns, width), AppSpacing.v20, _footer(p)],
          );
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.normal),
      switchInCurve: AppMotion.enter,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      child: KeyedSubtree(
        key: ValueKey(state?.runtimeType ?? CertificateGrid),
        child: child,
      ),
    );
  }

  Widget _count(CertificatesProvider p) {
    final pal = context.palette;
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.fast),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      child: Text(
        p.loading ? 'Loading…' : p.countLabel,
        key: ValueKey(p.loading ? '' : p.countLabel),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.body.copyWith(color: pal.textSecondary),
      ),
    );
  }

  Widget _searchBar(CertificatesProvider p, {bool autofocus = false}) =>
      AppSearchBar(
        controller: _search,
        hint: 'Search by event, organizer or ID',
        autofocus: autofocus,
        debounce: const Duration(milliseconds: 250),
        onChanged: p.search,
      );

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(CertificatesProvider p) {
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
                main: 'My',
                soft: 'Certificates',
                actions: [
                  CleanIconButton(
                    icon: _searchOpen
                        ? Icons.close_rounded
                        : Icons.search_rounded,
                    tooltip: _searchOpen ? 'Close search' : 'Search',
                    onPressed: p.all.isEmpty && !_searchOpen
                        ? null
                        : () => _toggleSearch(p),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: AppMotion.of(context, AppMotion.normal),
              curve: AppMotion.enter,
              child: _searchOpen
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.page,
                        AppSpacing.xs,
                        AppSpacing.page,
                        AppSpacing.sm,
                      ),
                      child: _searchBar(p, autofocus: true),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = box.maxWidth - AppSpacing.page * 2;
                  final columns = box.maxWidth >= 600 ? 3 : 2;
                  return NotificationListener<ScrollNotification>(
                    onNotification: (n) => _onScroll(p, n),
                    child: RefreshIndicator(
                      onRefresh: p.refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          AppSpacing.xs,
                          AppSpacing.page,
                          AppSpacing.huge,
                        ),
                        children: [
                          _count(p),
                          AppSpacing.v16,
                          _content(p, columns, width),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(CertificatesProvider p) {
    return Scaffold(
      appBar: AppAppBar(
        title: 'My Certificates',
        actions: [
          CleanIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Refresh',
            onPressed: p.loading ? null : p.refresh,
          ),
        ],
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) => _onScroll(p, n),
        child: AccountWebLayout(
          current: AccountPage.certificates,
          title: 'Certificates',
          description:
              'Certificates of the events you attended. Open one to '
              'download, share or add it to LinkedIn.',
          child: LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth >= 640 ? 3 : 2;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.workspace_premium_outlined,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      AppSpacing.h8,
                      Expanded(child: _count(p)),
                      if (p.all.isNotEmpty) ...[
                        AppSpacing.h16,
                        SizedBox(width: 320, child: _searchBar(p)),
                      ],
                    ],
                  ).fadeInUp(),
                  AppSpacing.v20,
                  _content(p, columns, box.maxWidth),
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
    final p = context.watch<CertificatesProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return wide ? _web(p) : _phone(p);
      },
    );
  }
}

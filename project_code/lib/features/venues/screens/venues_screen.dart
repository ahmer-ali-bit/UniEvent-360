import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../data/models/venue_model.dart';
import '../../../data/repositories/venue_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/venues_provider.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../logic/venue_logic.dart';
import '../widgets/venue_widgets.dart';

/// M27 — Venues tab (`/a/venues`): search, campus filter, status totals
/// (tap = filter), venue cards with Edit and Deactivate / Activate.
/// Phone: list (design). Web: toolbar + responsive grid, Ctrl/⌘ + N.
class VenuesScreen extends StatelessWidget {
  const VenuesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => VenuesProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<VenueRepository>(),
      )..load(),
      child: const _VenuesView(),
    );
  }
}

class _VenuesView extends StatefulWidget {
  const _VenuesView();

  @override
  State<_VenuesView> createState() => _VenuesViewState();
}

class _VenuesViewState extends State<_VenuesView> {
  static const _allCampuses = 'All Campuses';

  VenuesProvider get _v => context.read<VenuesProvider>();

  Future<void> _open([VenueModel? venue]) async {
    final v = _v;
    final saved = await context.push<VenueModel>(
      venue == null
          ? RouteNames.adminNewVenue
          : RouteNames.adminEditVenue(venue.id),
      extra: venue,
    );
    if (saved != null) v.upsert(saved);
  }

  Future<void> _toggle(VenueModel venue) async {
    final v = _v;
    final activate = !venue.isActive;
    if (!activate) {
      List<EventModel> events = const [];
      try {
        events = await v.holdingEvents(venue);
      } on AppException {
        events = const []; // the dialog still works without the list
      }
      if (!mounted) return;
      final ok = await showVenueHideDialog(
        context,
        title: 'Deactivate venue?',
        message:
            '${venue.name} will be hidden from new events. You can '
            'activate it again any time.',
        confirmLabel: 'Deactivate',
        events: events,
      );
      if (!ok || !mounted) return;
    }
    try {
      final msg = await v.setActive(venue, activate);
      if (!mounted || msg.isEmpty) return;
      HapticFeedback.lightImpact();
      context.showToast(msg, type: ToastType.success);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Future<void> _seed() async {
    try {
      final n = await _v.seed();
      if (!mounted) return;
      context.showToast(
        n == 0 ? 'Sample venues already added' : '$n sample IUB venues added',
        type: n == 0 ? ToastType.info : ToastType.success,
      );
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Widget _campusFilter(VenuesProvider v) => AppDropdown<String>(
    items: const [_allCampuses, ...VenueCatalog.campuses],
    itemLabel: (c) => c,
    value: v.campus ?? _allCampuses,
    onChanged: (c) => v.setCampus(c == _allCampuses ? null : c),
  );

  Widget _card(VenuesProvider v, VenueModel venue, {required bool grid}) =>
      VenueCard(
        key: ValueKey(venue.id),
        venue: venue,
        grid: grid,
        busy: v.isBusy(venue.id),
        onEdit: () => _open(venue),
        onToggleActive: () => _toggle(venue),
      );

  /// Shimmer / error / empty — or null when there are cards to show.
  Widget? _state(VenuesProvider v) {
    final err = v.error;
    if (!v.isAvailable) {
      return const EmptyState(
        icon: Icons.lock_person_outlined,
        title: 'Not available in preview',
        message: 'Sign in with a real Admin account to manage venues.',
      );
    }
    if (!v.loaded) return const ShimmerList(itemCount: 4, shrinkWrap: true);
    if (err != null && !v.hasVenues) {
      return ErrorState(message: err.message, onRetry: v.load);
    }
    if (!v.hasVenues) {
      return EmptyState(
        icon: Icons.location_city_rounded,
        title: 'No venues yet',
        message: 'Add the first campus venue so organizers can book it.',
        actionLabel: kDebugMode ? 'Seed IUB venues' : 'Add Venue',
        onAction: kDebugMode ? _seed : _open,
      );
    }
    if (v.items.isEmpty) {
      return EmptyState(
        compact: true,
        icon: Icons.search_off_rounded,
        title: 'No matching venues',
        message: 'Try another name, campus or status.',
        actionLabel: 'Clear filters',
        onAction: v.clearFilters,
      );
    }
    return null;
  }

  Widget _list(VenuesProvider v) {
    final items = v.items;
    return Column(
      children: [
        for (final (i, venue) in items.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _card(v, venue, grid: false).staggered(i),
          ),
      ],
    );
  }

  Widget _grid(VenuesProvider v) {
    final items = v.items;
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 1150 ? 3 : (c.maxWidth >= 700 ? 2 : 1);
        final w = (c.maxWidth - (cols - 1) * AppSpacing.lg) / cols;
        return Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.lg,
          children: [
            for (final (i, venue) in items.indexed)
              SizedBox(
                width: w,
                child: _card(v, venue, grid: true).staggered(i),
              ),
          ],
        );
      },
    );
  }

  /// Re-runs the card entrance when filters change.
  Widget _switch(VenuesProvider v, Widget child) => AnimatedSwitcher(
    duration: AppMotion.of(context, AppMotion.normal),
    switchInCurve: AppMotion.enter,
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.topCenter,
      children: [...previous, ?current],
    ),
    child: KeyedSubtree(
      key: ValueKey('${v.campus}|${v.status}|${v.query.trim()}'),
      child: child,
    ),
  );

  Widget _phone(VenuesProvider v) {
    final state = _state(v);
    return RefreshIndicator(
      onRefresh: v.load,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          110,
        ),
        children: [
          CleanHeader(
            main: 'Campus',
            soft: 'Venues',
            actions: [
              if (kDebugMode && v.isAvailable && v.hasVenues)
                CleanIconButton(
                  icon: Icons.auto_awesome_outlined,
                  tooltip: 'Seed IUB venues',
                  onPressed: v.seeding ? null : _seed,
                ),
              const NotificationBellButton(),
            ],
          ),
          AppSpacing.v20,
          if (v.isAvailable && v.hasVenues) ...[
            Row(
              children: [
                Expanded(
                  flex: 11,
                  child: AppSearchBar(
                    hint: 'Search…',
                    onChanged: v.setQuery,
                    debounce: const Duration(milliseconds: 200),
                  ),
                ),
                AppSpacing.h8,
                Expanded(flex: 9, child: _campusFilter(v)),
              ],
            ),
            AppSpacing.v12,
            VenueSummaryBar(
              summary: v.summary,
              status: v.status,
              onStatus: v.toggleStatus,
            ),
            AppSpacing.v12,
          ],
          state ?? _switch(v, _list(v)),
        ],
      ),
    );
  }

  Widget _web(VenuesProvider v) {
    final p = context.palette;
    final state = _state(v);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _open,
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): _open,
      },
      child: Focus(
        autofocus: true,
        child: RefreshIndicator(
          onRefresh: v.load,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Campus venues',
                          style: AppTextStyles.h2.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                        AppSpacing.v4,
                        Text(
                          'Only active venues that are not under maintenance '
                          'can be picked for new events.',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (kDebugMode && v.isAvailable) ...[
                    IntrinsicWidth(
                      child: AppButton(
                        label: 'Seed IUB venues',
                        icon: Icons.auto_awesome_outlined,
                        variant: AppButtonVariant.text,
                        size: AppButtonSize.sm,
                        fullWidth: false,
                        isLoading: v.seeding,
                        onPressed: _seed,
                      ),
                    ),
                    AppSpacing.h8,
                  ],
                  Tooltip(
                    message: 'Add venue (Ctrl + N)',
                    child: IntrinsicWidth(
                      child: AppButton(
                        label: 'Add Venue',
                        icon: Icons.add_rounded,
                        fullWidth: false,
                        onPressed: v.isAvailable ? _open : null,
                      ),
                    ),
                  ),
                ],
              ),
              AppSpacing.v20,
              if (v.isAvailable && v.hasVenues) ...[
                Row(
                  children: [
                    Expanded(
                      child: AppSearchBar(
                        hint: 'Search by name, type or facility…',
                        onChanged: v.setQuery,
                        debounce: const Duration(milliseconds: 200),
                      ),
                    ),
                    AppSpacing.h12,
                    SizedBox(width: 260, child: _campusFilter(v)),
                  ],
                ),
                AppSpacing.v16,
                VenueSummaryBar(
                  summary: v.summary,
                  status: v.status,
                  onStatus: v.toggleStatus,
                ),
                AppSpacing.v20,
              ],
              state ?? _switch(v, _grid(v)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<VenuesProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        // Web: the top bar has the title and bell.
        return Scaffold(
          body: SafeArea(top: !wide, child: wide ? _web(v) : _phone(v)),
          floatingActionButton: wide
              ? null
              : FloatingActionButton.extended(
                  heroTag: null,
                  onPressed: v.isAvailable ? _open : null,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Venue'),
                ),
        );
      },
    );
  }
}

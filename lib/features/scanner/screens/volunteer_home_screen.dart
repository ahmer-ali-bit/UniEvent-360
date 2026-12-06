import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/volunteer_models.dart';
import '../../../data/repositories/duty_repository.dart';
import '../../../data/repositories/scan_repository.dart';
import '../../../data/repositories/volunteer_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/volunteer_home_provider.dart';
import '../../inventory/widgets/inventory_widgets.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../widgets/scanner_widgets.dart';

/// M15 — Volunteer Dashboard (`/v/scanner` tab).
class VolunteerHomeScreen extends StatelessWidget {
  const VolunteerHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => VolunteerHomeProvider(
        auth: c.read<AuthProvider>(),
        volunteers: c.read<VolunteerRepository?>(),
        scans: c.read<ScanRepository?>(),
        dutyRepo: c.read<DutyRepository?>(),
      )..start(),
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatefulWidget {
  const _HomeView();

  @override
  State<_HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<_HomeView> {
  VolunteerHomeProvider get _h => context.read<VolunteerHomeProvider>();

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _scan(VolunteerAssignment a) async {
    await context.push(RouteNames.volunteerScan(a.eventId));
    if (mounted) await _h.refresh();
  }

  Future<void> _history() async {
    await context.push(RouteNames.volunteerHistory);
    if (mounted) await _h.refresh();
  }

  Future<void> _choose(bool wide) async {
    final h = _h;
    final picked = await showInventoryPanel<VolunteerAssignment>(
      context,
      wide: wide,
      title: 'Your Events',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, a) in h.duties.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.event_available_rounded,
                color: AppColors.primary,
              ),
              title: Text(
                a.eventTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${Formatters.dateTime(a.eventStartAt)} · ${a.gate}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: a.id == h.selected?.id
                  ? const Icon(Icons.check_rounded, color: AppColors.primary)
                  : null,
              onTap: () => Navigator.of(ctx).pop(a),
            ).staggered(i),
        ],
      ),
    );
    if (picked != null) await h.select(picked);
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _badges(bool online) => Row(
    children: [
      const SoftPill(
        label: 'VOLUNTEER',
        color: AppColors.info,
        icon: Icons.badge_outlined,
      ),
      const Spacer(),
      ConnectionPill(online: online),
    ],
  );

  Widget? _state(VolunteerHomeProvider h) {
    if (!h.isAvailable) {
      return const EmptyState(
        icon: Icons.qr_code_scanner_rounded,
        title: 'Scanner unavailable',
        message: 'Sign in with a real volunteer account.',
      );
    }
    if (h.error case final err?) {
      return ErrorState(message: err.message, onRetry: h.refresh);
    }
    if (h.loading) {
      return const ShimmerList(
        itemCount: 3,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    return null;
  }

  Widget _noDuty() => const CleanCard(
    padding: EdgeInsets.all(AppSpacing.lg),
    child: EmptyState(
      compact: true,
      icon: Icons.event_available_outlined,
      title: 'No duty assigned yet',
      message:
          'When an organizer adds you to an event team, it shows here '
          'with your gate.',
    ),
  );

  Widget _event(VolunteerHomeProvider h, VolunteerAssignment a, bool wide) =>
      AnimatedOpacity(
        opacity: h.loadingEvent ? 0.5 : 1,
        duration: const Duration(milliseconds: 200),
        child: AssignedEventCard(
          key: ValueKey(a.id),
          assignment: a,
          event: h.event,
          duty: h.duty,
          onChange: h.duties.length > 1 ? () => _choose(wide) : null,
        ),
      );

  Widget _start(VolunteerHomeProvider h, VolunteerAssignment a) {
    final (ok, why) = h.scan;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: 'Start Scanning',
          icon: Icons.photo_camera_rounded,
          color: AppColors.accent,
          onPressed: ok && !h.loadingEvent ? () => _scan(a) : null,
        ),
        if (why != null) ...[
          AppSpacing.v8,
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: p.textHint),
              AppSpacing.h4,
              Flexible(
                child: Text(
                  why,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption.copyWith(color: p.textSecondary),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _counts(VolunteerHomeProvider h) {
    final scans = ScanCountCard(
      label: 'Today’s Scans',
      value: h.today.total,
      icon: Icons.bar_chart_rounded,
      color: AppColors.info,
    );
    final valid = ScanCountCard(
      label: 'Valid Entries',
      value: h.today.valid,
      icon: Icons.verified_outlined,
      color: AppColors.success,
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 330
          ? Column(children: [scans, AppSpacing.v12, valid])
          : Row(
              children: [
                Expanded(child: scans),
                AppSpacing.h12,
                Expanded(child: valid),
              ],
            ),
    );
  }

  Widget _recent(VolunteerHomeProvider h) {
    final p = context.palette;
    return CleanCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.md),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent Activity',
                    style: AppTextStyles.title.copyWith(color: p.textPrimary),
                  ),
                ),
                TextButton(onPressed: _history, child: const Text('View All')),
              ],
            ),
          ),
          if (h.recent.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: EmptyState(
                compact: true,
                icon: Icons.qr_code_2_rounded,
                title: 'No scans yet',
                message: 'Your latest scans show here.',
              ),
            )
          else
            for (final (i, s) in h.recent.indexed) ...[
              if (i > 0) Divider(height: 1, color: p.border),
              ScanTile(key: ValueKey(s.id), scan: s).staggered(i),
            ],
        ],
      ),
    );
  }

  String _name() {
    final n = context.read<AuthProvider>().user?.firstName ?? '';
    return n.isEmpty ? 'Volunteer' : n;
  }

  // ───────────────────────── Layouts ─────────────────────────

  Widget _phone(VolunteerHomeProvider h, bool online) {
    final p = context.palette;
    final state = _state(h);
    final a = h.selected;
    return RefreshIndicator(
      onRefresh: h.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.xxl,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Hello, ${_name()} 👋',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                ),
              ),
              const NotificationBellButton(),
            ],
          ),
          AppSpacing.v8,
          _badges(online),
          AppSpacing.v16,
          if (state != null)
            state
          else ...[
            if (a == null) _noDuty() else _event(h, a, false).staggered(0),
            if (a != null) ...[AppSpacing.v16, _start(h, a).staggered(1)],
            AppSpacing.v16,
            if (a != null) ...[_counts(h).staggered(2), AppSpacing.v16],
            _recent(h).staggered(3),
          ],
        ],
      ),
    );
  }

  Widget _web(VolunteerHomeProvider h, bool online) {
    final p = context.palette;
    final state = _state(h);
    final a = h.selected;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hello, ${_name()} 👋',
                          style: AppTextStyles.h2.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                        AppSpacing.v4,
                        Text(
                          'Verify tickets at your gate — every scan syncs '
                          'live across all gates.',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SoftPill(
                    label: 'VOLUNTEER',
                    color: AppColors.info,
                    icon: Icons.badge_outlined,
                  ),
                  AppSpacing.h12,
                  ConnectionPill(online: online),
                ],
              ),
              AppSpacing.v24,
              if (state != null)
                state
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (a == null)
                            _noDuty()
                          else ...[
                            _event(h, a, true).staggered(0),
                            AppSpacing.v16,
                            _start(h, a).staggered(1),
                          ],
                        ],
                      ),
                    ),
                    AppSpacing.h24,
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (a != null) ...[
                            _counts(h).staggered(2),
                            AppSpacing.v16,
                          ],
                          _recent(h).staggered(3),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = context.watch<VolunteerHomeProvider>();
    final online = context.select<ConnectivityProvider, bool>(
      (c) => c.isOnline,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide ? _web(h, online) : _phone(h, online),
          ),
        );
      },
    );
  }
}

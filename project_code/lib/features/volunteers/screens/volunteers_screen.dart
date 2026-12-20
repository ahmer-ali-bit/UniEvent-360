import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../data/models/volunteer_models.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/volunteer_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/volunteers_provider.dart';
import '../../events/widgets/dashboard_widgets.dart';
import '../../inventory/widgets/inventory_widgets.dart';
import '../logic/volunteer_logic.dart';
import '../widgets/volunteer_widgets.dart';

/// M21 — Manage Volunteers (`/o/event/:id/volunteers`).
class VolunteersScreen extends StatelessWidget {
  const VolunteersScreen({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => VolunteersProvider(
        auth: c.read<AuthProvider>(),
        repository: c.read<VolunteerRepository?>(),
        events: c.read<EventRepository>(),
        eventId: eventId,
        prefs: c.read<SharedPreferences>(),
      )..start(),
      child: const _VolunteersView(),
    );
  }
}

class _VolunteersView extends StatefulWidget {
  const _VolunteersView();

  @override
  State<_VolunteersView> createState() => _VolunteersViewState();
}

class _VolunteersViewState extends State<_VolunteersView> {
  final _search = TextEditingController();

  VolunteersProvider get _v => context.read<VolunteersProvider>();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  void _toast(String msg, [ToastType type = ToastType.success]) {
    if (mounted) context.showToast(msg, type: type);
  }

  Future<void> _pick(bool wide) async {
    final v = _v;
    if (!v.canSwitch) return;
    final picked = await showEventPicker(
      context,
      title: 'Manage volunteers for…',
      events: v.events,
      wide: wide,
    );
    if (picked == null || !mounted) return;
    _search.clear();
    await v.select(picked.id);
  }

  /// Phone: search + gate + results in a sheet.
  Future<void> _openAdd() {
    final v = _v;
    return AppBottomSheet.show<void>(
      context,
      title: 'Add New Volunteer',
      child: ChangeNotifierProvider.value(
        value: v,
        child: Consumer<VolunteersProvider>(
          builder: (_, v, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _add(v, titled: false),
          ),
        ),
      ),
    );
  }

  void _removeGate(String g) {
    if (_v.removeGate(g)) {
      _toast('$g deleted');
    } else {
      _toast('Move the volunteers of $g first', ToastType.warning);
    }
  }

  Future<void> _assign(UserModel u) async {
    final v = _v;
    final make = v.candidateFor(u) == VolunteerCandidate.makeVolunteer;
    final gate = v.gate;
    if (make) {
      final ok = await AppDialog.confirm(
        context,
        title: 'Make ${u.firstName} a volunteer?',
        message:
            '${u.name} switches to the Volunteer app and is assigned to '
            '$gate for ${v.event?.title ?? 'this event'}. You can make them a '
            'Student again when you remove them.',
        confirmLabel: 'Make Volunteer',
        icon: Icons.badge_outlined,
        color: AppColors.accent,
      );
      if (!ok || !mounted) return;
    }
    try {
      await v.assign(u);
      _toast(
        make
            ? '${u.name} has been added as a volunteer and assigned to $gate'
            : '${u.name} has been assigned to $gate',
      );
    } on AppException catch (e) {
      _toast(e.message, ToastType.error);
    }
  }

  Future<void> _edit(VolunteerAssignment a, bool wide) async {
    final v = _v;
    final gate = await showGatePicker(
      context,
      wide: wide,
      name: a.volunteerName,
      gates: v.gates,
      current: a.gate,
    );
    if (gate == null || gate == a.gate || !mounted) return;
    try {
      await v.changeGate(a, gate);
      _toast('${a.volunteerName} moved to $gate');
    } on AppException catch (e) {
      _toast(e.message, ToastType.error);
    }
  }

  Future<void> _remove(VolunteerAssignment a) async {
    final v = _v;
    final ok = await AppDialog.destructive(
      context,
      title: 'Remove Volunteer?',
      message:
          'Are you sure you want to remove ${a.volunteerName} from this '
          'event? This action cannot be undone.',
      confirmLabel: 'Yes, Remove',
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;
    var revert = false;
    if (await v.canRevert(a)) {
      if (!mounted) return;
      revert = await AppDialog.confirm(
        context,
        title: 'Also revert role to Student?',
        message:
            '${a.volunteerName} has no other volunteer duties. Make their '
            'account a Student account again?',
        confirmLabel: 'Make Student',
        cancelLabel: 'Keep Volunteer',
        icon: Icons.school_outlined,
      );
      if (!mounted) return;
    }
    try {
      await v.remove(a, backToStudent: revert);
      _toast(
        revert
            ? '${a.volunteerName} removed and is a Student again'
            : '${a.volunteerName} removed from the event',
      );
    } on AppException catch (e) {
      _toast(e.message, ToastType.error);
    }
  }

  Future<void> _open(VolunteerAssignment a) async {
    final removed = await context.push<bool>(
      RouteNames.organizerAssignment(a.id),
      extra: a,
    );
    if (removed == true && mounted) _v.removedElsewhere(a.id);
  }

  // ───────────────────────── Pieces ─────────────────────────

  Widget _title(String text, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.title.copyWith(
              color: context.palette.textPrimary,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  Widget _eventTile(VolunteersProvider v, bool wide) {
    final e = v.event;
    if (e == null) return const SizedBox.shrink();
    final tile = InventoryEventTile(
      event: e,
      now: v.now,
      onTap: v.canSwitch ? () => _pick(wide) : null,
    );
    return v.canSwitch ? Tooltip(message: 'Switch event', child: tile) : tile;
  }

  Widget _card(VolunteersProvider v, VolunteerAssignment a, bool wide) {
    final open = v.manage.$1;
    return VolunteerCard(
      key: ValueKey(a.id),
      assignment: a,
      onDuty: v.isOnDuty(a.volunteerId),
      scansToday: v.scansToday(a.volunteerId),
      busy: v.isBusy(a.id),
      onTap: () => _open(a),
      onEdit: open ? () => _edit(a, wide) : null,
      onRemove: open ? () => _remove(a) : null,
    );
  }

  Widget _emptyTeam(VolunteersProvider v) => EmptyState(
    compact: true,
    icon: Icons.diversity_3_outlined,
    title: v.filter.isEmpty ? 'No volunteers yet' : 'No match',
    message: v.filter.isEmpty
        ? 'Add students to a gate to build your team.'
        : 'No volunteer matches "${v.filter}".',
  );

  List<Widget> _team(VolunteersProvider v, bool wide) {
    final list = v.visible;
    if (list.isEmpty) return [_emptyTeam(v)];
    return [
      for (final (i, a) in list.indexed) ...[
        if (i > 0) AppSpacing.v12,
        _card(v, a, wide).staggered(i),
      ],
    ];
  }

  Widget _results(VolunteersProvider v) {
    final p = context.palette;
    final results = v.results;
    if (v.searching) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (v.searchError case final err?) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(
          err,
          style: AppTextStyles.caption.copyWith(color: AppColors.error),
        ),
      );
    }
    if (results == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(
          'Search by name, roll number (S23BINFT1M01017) or email.',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
      );
    }
    if (results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(
          'No students found for "${v.query}".',
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
      );
    }
    final open = v.manage.$1;
    return Column(
      children: [
        for (final (i, u) in results.indexed)
          CandidateTile(
            key: ValueKey(u.uid),
            user: u,
            kind: v.candidateFor(u),
            busy: v.isBusy(u.uid),
            onAction: open ? () => _assign(u) : null,
          ).staggered(i),
      ],
    );
  }

  List<Widget> _add(VolunteersProvider v, {bool titled = true}) {
    final p = context.palette;
    final open = v.manage.$1;
    return [
      if (titled) _title('Add New Volunteer'),
      AppSearchBar(
        controller: _search,
        hint: 'Search students to add…',
        debounce: const Duration(milliseconds: 450),
        onChanged: v.search,
        onSubmitted: v.search,
      ),
      AppSpacing.v16,
      Text(
        'Quick Assign Gate',
        style: AppTextStyles.bodyMedium.copyWith(
          color: p.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
      AppSpacing.v8,
      GatePicker(
        gates: v.gates,
        selected: v.gate,
        onSelected: v.setGate,
        onAdd: open && v.canAddGate ? v.addGate : null,
        canRemove: v.canRemoveGate,
        onRemove: open ? _removeGate : null,
      ),
      AppSpacing.v8,
      Text(
        'New volunteers go to ${v.gate}. Tap × to delete an empty gate.',
        style: AppTextStyles.caption.copyWith(color: p.textSecondary),
      ),
      AppSpacing.v8,
      _results(v),
    ];
  }

  Widget? _state(VolunteersProvider v) {
    if (!v.isAvailable) {
      return const EmptyState(
        icon: Icons.diversity_3_outlined,
        title: 'Volunteers unavailable',
        message: 'Sign in with a real organizer account to manage volunteers.',
      );
    }
    if (v.error case final err?) {
      return ErrorState(message: err.message, onRetry: v.refresh);
    }
    if (v.loading || v.event == null) {
      return const ShimmerList(
        itemCount: 5,
        layout: ShimmerLayout.card,
        padding: EdgeInsets.zero,
        shrinkWrap: true,
      );
    }
    return null;
  }

  Widget _switcher(Widget child, Object key) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 300),
    switchInCurve: Curves.easeOutCubic,
    child: KeyedSubtree(key: ValueKey(key), child: child),
  );

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(VolunteersProvider v) {
    final state = _state(v);
    final why = v.manage.$2;
    return RefreshIndicator(
      onRefresh: v.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.huge,
        ),
        children: [
          CleanHeader(
            main: 'Manage',
            soft: 'Volunteers',
            actions: [
              if (state == null && v.manage.$1)
                PillButton(
                  label: 'Add',
                  icon: Icons.add_rounded,
                  style: PillButtonStyle.soft,
                  height: 36,
                  onPressed: _openAdd,
                ),
            ],
          ),
          AppSpacing.v16,
          _switcher(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: state != null
                  ? [state]
                  : [
                      _eventTile(v, false).staggered(0),
                      if (why != null) ...[
                        AppSpacing.v12,
                        InfoBanner(message: why),
                      ],
                      AppSpacing.v16,
                      AppSearchBar(
                        hint: 'Search volunteers…',
                        debounce: const Duration(milliseconds: 200),
                        onChanged: v.setFilter,
                      ),
                      AppSpacing.v20,
                      _title('Current Volunteers (${v.team.length})'),
                      ..._team(v, false),
                    ],
            ),
            '${v.eventId}-${state == null}',
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(VolunteersProvider v) {
    final p = context.palette;
    final state = _state(v);
    final why = v.manage.$2;
    Widget kpi(int i, String label, int value, IconData icon, Color color) =>
        Expanded(
          child: StatCard(
            label: label,
            value: value,
            icon: icon,
            color: color,
          ).staggered(i),
        );
    final Widget content =
        state ??
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                kpi(
                  0,
                  'Volunteers',
                  v.team.length,
                  Icons.diversity_3_outlined,
                  AppColors.primary,
                ),
                AppSpacing.h16,
                kpi(
                  1,
                  'On Duty',
                  v.onDutyCount,
                  Icons.how_to_reg_outlined,
                  AppColors.success,
                ),
                AppSpacing.h16,
                kpi(
                  2,
                  'Scans Today',
                  v.scansTotal,
                  Icons.qr_code_scanner_rounded,
                  AppColors.info,
                ),
                AppSpacing.h16,
                kpi(
                  3,
                  'Gates in Use',
                  v.gatesInUse,
                  Icons.door_front_door_outlined,
                  AppColors.accent,
                ),
              ],
            ),
            AppSpacing.v24,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _eventTile(v, true).staggered(0),
                      if (why != null) ...[
                        AppSpacing.v12,
                        InfoBanner(message: why),
                      ],
                      AppSpacing.v16,
                      _title(
                        'Current Volunteers (${v.team.length})',
                        trailing: SizedBox(
                          width: 280,
                          child: AppSearchBar(
                            hint: 'Filter volunteers…',
                            debounce: const Duration(milliseconds: 200),
                            onChanged: v.setFilter,
                          ),
                        ),
                      ),
                      AppSpacing.v8,
                      LayoutBuilder(
                        builder: (context, c) {
                          final list = v.visible;
                          if (list.isEmpty) return _emptyTeam(v);
                          final cols = c.maxWidth >= 620 ? 2 : 1;
                          final w =
                              (c.maxWidth - AppSpacing.lg * (cols - 1)) / cols;
                          return Wrap(
                            spacing: AppSpacing.lg,
                            runSpacing: AppSpacing.lg,
                            children: [
                              for (final (i, a) in list.indexed)
                                SizedBox(
                                  width: w,
                                  child: _card(v, a, true).staggered(i),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
                if (v.manage.$1) ...[
                  AppSpacing.h24,
                  Expanded(
                    flex: 2,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: AppRadius.brLg,
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _add(v),
                      ),
                    ).staggered(1),
                  ),
                ],
              ],
            ),
          ],
        );
    return RefreshIndicator(
      onRefresh: v.refresh,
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
                      'Volunteer team',
                      style: AppTextStyles.h2.copyWith(color: p.textPrimary),
                    ),
                    AppSpacing.v4,
                    Text(
                      'Gates, duty status and today’s scans of your '
                      'volunteers.',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (state == null && v.canSwitch)
                PillButton(
                  label: 'Switch event',
                  icon: Icons.swap_horiz_rounded,
                  style: PillButtonStyle.soft,
                  onPressed: () => _pick(true),
                ),
            ],
          ),
          AppSpacing.v24,
          _switcher(content, '${v.eventId}-${state == null}'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<VolunteersProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        return Scaffold(
          body: SafeArea(top: !wide, child: wide ? _web(v) : _phone(v)),
        );
      },
    );
  }
}

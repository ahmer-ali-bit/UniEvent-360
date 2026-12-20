import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/enums.dart';
import '../../../core/constants/permissions.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../data/repositories/admin_user_repository.dart';
import '../../../data/repositories/organizer_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/organizer_insights_provider.dart';
import '../../../providers/user_management_provider.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../logic/organizer_logic.dart';
import '../logic/user_admin_logic.dart';
import '../widgets/create_account_form.dart';
import '../widgets/organizer_widgets.dart';
import '../widgets/user_action_dialog.dart';
import '../widgets/user_activity_view.dart';
import '../widgets/user_list_widgets.dart';

/// M29 — User Management (`/a/users` + `/x/users`).
///
/// Phone: search, chip filters, cards, multi-select (long-press or
/// checkbox), "Promote to Admin (N)" FAB for the Super Admin.
/// Web: table with hover rows, bulk bar, activity side panel (Esc closes).
///
/// M26 — the Admin's tab is the "User Search & Promote" design: role
/// chips, cards with "Make Organizer", Suggested Users, Recent Promotions
/// and a way to All Organizers. Every M29 power stays (⋮, bulk, export).
class UserManagementScreen extends StatelessWidget {
  const UserManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (c) => UserManagementProvider(
            auth: c.read<AuthProvider>(),
            repository: c.read<AdminUserRepository?>(),
          )..load(),
        ),
        ChangeNotifierProvider(
          create: (c) {
            final auth = c.read<AuthProvider>();
            final p = OrganizerInsightsProvider(
              auth: auth,
              repository: c.read<OrganizerRepository?>(),
            );
            if (auth.user?.role == UserRole.admin) p.load();
            return p;
          },
        ),
      ],
      child: const _UserManagementView(),
    );
  }
}

class _UserManagementView extends StatefulWidget {
  const _UserManagementView();

  @override
  State<_UserManagementView> createState() => _UserManagementViewState();
}

class _UserManagementViewState extends State<_UserManagementView> {
  UserModel? _open;
  bool _exporting = false;

  UserManagementProvider get _m => context.read<UserManagementProvider>();

  /// M26 layout (Admin panel).
  bool get _promoteView => _m.actor?.role == UserRole.admin;

  // ───────────────────────── Actions ─────────────────────────

  Future<void> _run(List<UserModel> targets, UserAction action) async {
    final actor = _m.actor;
    if (actor == null || targets.isEmpty) return;
    var roles = const <UserRole>[];
    var skipped = 0;
    if (action == UserAction.changeRole) {
      final allowed = Permissions.assignableRoles(actor.role);
      roles = targets.length == 1
          ? UserAdminLogic.rolesFor(actor, targets.first)
          : [
              for (final r in UserRole.values)
                if (allowed.contains(r)) r,
            ];
    } else {
      final plan = _m.plan(targets, action);
      if (plan.valid.isEmpty) {
        context.showToast(
          'Nothing to do — no selected user can be '
          '${action.pastTense}.',
          type: ToastType.warning,
        );
        return;
      }
      skipped = plan.skipped.length;
    }
    final details = action == UserAction.demote
        ? await _demoteNote(targets)
        : null;
    if (!mounted) return;
    final choice = await showUserActionDialog(
      context,
      action: action,
      count: targets.length - skipped,
      roles: roles,
      skipped: skipped,
      details: details,
    );
    if (choice == null || !mounted) return;
    try {
      final msg = await _m.apply(
        targets,
        action,
        role: choice.role,
        reason: choice.reason,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      context.showToast(msg, type: ToastType.success);
      if (_promoteView) context.read<OrganizerInsightsProvider>().load();
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  /// One organizer being demoted → their live / upcoming events (they
  /// stay). Null when there are none or they can't be loaded.
  Future<Widget?> _demoteNote(List<UserModel> targets) async {
    final repo = context.read<OrganizerRepository?>();
    if (targets.length != 1 || repo == null) return null;
    try {
      final events = OrganizerLogic.activeUpcoming(
        await repo.fetchEventsOf(targets.first.uid),
        DateTime.now(),
      );
      return events.isEmpty ? null : ActiveEventsNote(events: events);
    } on AppException {
      return null;
    }
  }

  void _organizers() => context.push(RouteNames.adminOrganizers);

  /// Phone filter sheet: role / status / date + CSV export.
  void _filters() {
    final m = _m;
    AppBottomSheet.show<void>(
      context,
      title: 'Filters',
      child: ChangeNotifierProvider.value(
        value: m,
        child: Consumer<UserManagementProvider>(
          builder: (context, m, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              UserFilterBar(
                filter: m.filter,
                compact: true,
                onRole: m.setRole,
                onStatus: m.setStatus,
                onThisMonth: m.setThisMonth,
              ),
              AppSpacing.v16,
              Text(
                m.total == null
                    ? 'Counting users…'
                    : '${UserAdminLogic.countLabel(m.total!)} match these '
                          'filters',
                style: AppTextStyles.caption.copyWith(
                  color: context.palette.textSecondary,
                ),
              ),
              AppSpacing.v12,
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Clear',
                      variant: AppButtonVariant.outline,
                      onPressed: m.filter.isDefault ? null : m.clearFilters,
                    ),
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: AppButton(
                      label: 'Export CSV',
                      icon: Icons.file_download_outlined,
                      isLoading: _exporting,
                      onPressed: () {
                        Navigator.pop(context);
                        _export();
                      },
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

  Future<void> _export([List<UserModel>? only]) async {
    setState(() => _exporting = true);
    try {
      final users = only ?? await _m.exportUsers();
      if (!mounted) return;
      if (users.isEmpty) {
        context.showToast('No users to export', type: ToastType.warning);
        return;
      }
      final name = UserAdminLogic.csvFileName(DateTime.now());
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              utf8.encode(UserAdminLogic.csv(users)),
              mimeType: 'text/csv',
              name: name,
            ),
          ],
          fileNameOverrides: [name],
          subject: 'UniEvent 360 users',
        ),
      );
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _create(bool wide) {
    final actor = _m.actor;
    if (actor == null) return;
    showCreateStaffAccount(
      context,
      actor: actor,
      onCreate: _m.createAccount,
      wide: wide,
    );
  }

  void _activity(UserModel u, bool wide) {
    HapticFeedback.selectionClick();
    if (wide) {
      setState(() => _open = _open?.uid == u.uid ? null : u);
    } else {
      context.push(RouteNames.systemUserActivity(u.uid), extra: u);
    }
  }

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final m = context.watch<UserManagementProvider>();
    final ins = context.watch<OrganizerInsightsProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final actor = m.actor;
        final Widget body;
        if (!m.isAvailable || actor == null) {
          body = const Center(
            child: EmptyState(
              icon: Icons.lock_person_outlined,
              title: 'Not available in preview',
              message:
                  'Sign in with a real Admin or Super Admin account to '
                  'manage users.',
            ),
          );
        } else {
          body = wide
              ? _web(m, actor, c, ins)
              : _promoteView
              ? _phonePromote(m, actor, ins)
              : _phone(m, actor);
        }
        final selected = m.selectedUsers;
        return Scaffold(
          body: SafeArea(
            top: !wide,
            child: wide || m.isAvailable && actor != null
                ? body
                : Padding(
                    padding: const EdgeInsets.all(AppSpacing.page),
                    child: Column(
                      children: [
                        _title(),
                        Expanded(child: body),
                      ],
                    ),
                  ),
          ),
          floatingActionButton: wide || !m.isAvailable
              ? null
              : AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.normal),
                  transitionBuilder: (child, a) =>
                      ScaleTransition(scale: a, child: child),
                  child: selected.isNotEmpty && m.canCreateAdmins
                      ? FloatingActionButton.extended(
                          key: const ValueKey('promote'),
                          heroTag: null,
                          onPressed: m.busy
                              ? null
                              : () => _run(selected, UserAction.promoteAdmin),
                          icon: const Icon(Icons.person_add_alt_1_rounded),
                          label: Text('Promote to Admin (${selected.length})'),
                        )
                      : selected.isEmpty
                      ? FloatingActionButton.extended(
                          key: const ValueKey('create'),
                          heroTag: null,
                          onPressed: m.busy ? null : () => _create(false),
                          icon: const Icon(Icons.person_add_alt_1_rounded),
                          label: const Text('Add Staff'),
                        )
                      : const SizedBox.shrink(),
                ),
        );
      },
    );
  }

  /// Phone heading: two-tone title, All organizers (Admin) and the bell.
  Widget _title() => CleanHeader(
    main: 'User',
    soft: 'Management',
    actions: [
      if (_promoteView)
        CleanIconButton(
          icon: Icons.groups_2_outlined,
          tooltip: 'All organizers',
          onPressed: _organizers,
        ),
      const NotificationBellButton(),
    ],
  );

  List<Widget> _header(UserManagementProvider m, {required bool compact}) {
    final p = context.palette;
    final selected = m.selectedUsers;
    return [
      UserFilterBar(
        filter: m.filter,
        compact: compact,
        onRole: m.setRole,
        onStatus: m.setStatus,
        onThisMonth: m.setThisMonth,
      ),
      if (m.filter.search.kind != UserSearchKind.none) ...[
        AppSpacing.v8,
        Text(
          m.filter.search.label,
          style: AppTextStyles.caption.copyWith(color: p.textSecondary),
        ),
      ],
      AppSpacing.v12,
      UsersTotalCard(
        total: m.total,
        newThisMonth: m.newThisMonth,
        filtered: !m.filter.isDefault,
        exporting: _exporting,
        onExport: _export,
      ),
      AnimatedSize(
        duration: AppMotion.of(context, AppMotion.normal),
        curve: AppMotion.emphasized,
        child: selected.isEmpty
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: BulkActionBar(
                  count: selected.length,
                  allSelected: m.allVisibleSelected,
                  canPromote: m.canCreateAdmins,
                  onToggleAll: m.toggleAllVisible,
                  onClear: m.clearSelection,
                  onExport: () => _export(selected),
                  onAction: (a) => _run(selected, a),
                ),
              ),
      ),
      AppSpacing.v12,
    ];
  }

  Widget? _state(UserManagementProvider m) {
    final err = m.error;
    if (m.loading && m.items.isEmpty) {
      return const ShimmerList(itemCount: 6, shrinkWrap: true);
    }
    if (err != null && m.items.isEmpty) {
      return ErrorState(message: err.message, onRetry: m.load);
    }
    if (m.items.isEmpty) {
      return EmptyState(
        compact: true,
        icon: Icons.person_search_rounded,
        title: 'No users found',
        message: m.filter.isDefault
            ? 'Nobody has signed up yet.'
            : 'Try another search or clear the filters.',
        actionLabel: m.filter.isDefault ? null : 'Clear filters',
        onAction: m.filter.isDefault ? null : m.clearFilters,
      );
    }
    return null;
  }

  Widget _searchBar(UserManagementProvider m) => AppSearchBar(
    hint: 'Search name, email or roll number…',
    onChanged: m.search,
  );

  // ───────────────────────── Phone ─────────────────────────

  Widget _phone(UserManagementProvider m, UserModel actor) {
    final state = _state(m);
    return RefreshIndicator(
      onRefresh: m.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 400) m.loadMore();
          return false;
        },
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.md,
                AppSpacing.page,
                0,
              ),
              sliver: SliverList.list(
                children: [
                  _title(),
                  AppSpacing.v20,
                  _searchBar(m),
                  AppSpacing.v12,
                  ..._header(m, compact: true),
                ],
              ),
            ),
            if (state != null)
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                sliver: SliverToBoxAdapter(child: state),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.page,
                ),
                sliver: SliverList.builder(
                  itemCount: m.items.length,
                  itemBuilder: (context, i) {
                    final u = m.items[i];
                    return UserTile(
                      key: ValueKey(u.uid),
                      user: u,
                      actor: actor,
                      selected: m.isSelected(u.uid),
                      selectable: m.canSelect(u),
                      onToggle: () {
                        HapticFeedback.selectionClick();
                        m.toggle(u);
                      },
                      onAction: (u, a) => _run([u], a),
                      onActivity: () => _activity(u, false),
                    ).staggered(i % UserAdminLogic.pageSize);
                  },
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, AppSpacing.sm, 0, 110),
                child: Center(
                  child: m.loadingMore
                      ? const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── Phone (Admin · M26) ─────────────────────────

  /// Suggested Users + Recent Promotions (only on the unfiltered list).
  List<Widget> _insights(
    UserManagementProvider m,
    OrganizerInsightsProvider ins, {
    required bool wide,
  }) {
    if (!m.filter.isDefault || !ins.loaded || ins.error != null) {
      return const [];
    }
    final suggestions = ins.suggestions.isEmpty
        ? null
        : SuggestedUsersSection(
            users: ins.suggestions,
            onPromote: (u) => _run([u], UserAction.makeOrganizer),
            onOpen: (u) => _activity(u, wide),
          );
    final strip = RecentPromotionStrip(
      latest: ins.latestPromotion,
      onViewAll: () =>
          showPromotionsList(context, load: ins.allPromotions, wide: wide),
    );
    if (!wide) {
      return [?suggestions, if (suggestions != null) AppSpacing.v12, strip];
    }
    return [
      if (suggestions != null) ...[
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: suggestions,
        ),
        AppSpacing.v12,
      ],
      strip,
      AppSpacing.v16,
    ];
  }

  Widget _phonePromote(
    UserManagementProvider m,
    UserModel actor,
    OrganizerInsightsProvider ins,
  ) {
    final p = context.palette;
    final state = _state(m);
    final selected = m.selectedUsers;
    final f = m.filter;
    final extraFilters =
        (f.status != UserStatusFilter.all ? 1 : 0) +
        (f.thisMonth ? 1 : 0) +
        (f.role != null && !PromoteRoleChips.roles.contains(f.role) ? 1 : 0);
    final insights = _insights(m, ins, wide: false);
    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([m.refresh(), ins.load()]);
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 400) m.loadMore();
          return false;
        },
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.md,
                AppSpacing.page,
                0,
              ),
              sliver: SliverList.list(
                children: [
                  _title(),
                  AppSpacing.v20,
                  AppSearchBar(
                    hint: 'Search by name, roll, or email…',
                    onChanged: m.search,
                    onFilterTap: _filters,
                    activeFilters: extraFilters,
                  ),
                  AppSpacing.v12,
                  PromoteRoleChips(role: f.role, onRole: m.setRole),
                  if (f.search.kind != UserSearchKind.none) ...[
                    AppSpacing.v8,
                    Text(
                      f.search.label,
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                  if (insights.isNotEmpty) ...[AppSpacing.v16, ...insights],
                  AppSpacing.v16,
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Search Results',
                          style: AppTextStyles.h3.copyWith(
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                      if (m.total case final t?)
                        Text(
                          t == 1 ? '1 user found' : '$t users found',
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                    ],
                  ),
                  AnimatedSize(
                    duration: AppMotion.of(context, AppMotion.normal),
                    curve: AppMotion.emphasized,
                    child: selected.isEmpty
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.md),
                            child: BulkActionBar(
                              count: selected.length,
                              allSelected: m.allVisibleSelected,
                              canPromote: false,
                              onToggleAll: m.toggleAllVisible,
                              onClear: m.clearSelection,
                              onExport: () => _export(selected),
                              onAction: (a) => _run(selected, a),
                            ),
                          ),
                  ),
                  AppSpacing.v12,
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              sliver: state != null
                  ? SliverToBoxAdapter(child: state)
                  : SliverList.builder(
                      itemCount: m.items.length,
                      itemBuilder: (context, i) {
                        final u = m.items[i];
                        return PromoteUserCard(
                          key: ValueKey(u.uid),
                          user: u,
                          actor: actor,
                          selected: m.isSelected(u.uid),
                          selectable: m.canSelect(u),
                          selecting: selected.isNotEmpty,
                          onToggle: () {
                            HapticFeedback.selectionClick();
                            m.toggle(u);
                          },
                          onAction: (u, a) => _run([u], a),
                          onOpen: () => _activity(u, false),
                        ).staggered(i % UserAdminLogic.pageSize);
                      },
                    ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, AppSpacing.sm, 0, 110),
                child: Center(
                  child: m.loadingMore
                      ? const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── Web ─────────────────────────

  Widget _web(
    UserManagementProvider m,
    UserModel actor,
    BoxConstraints c,
    OrganizerInsightsProvider ins,
  ) {
    final p = context.palette;
    final open = _open;
    final panel = open != null && c.maxWidth >= 980;
    final state = _state(m);
    final total = m.total ?? m.items.length;

    final content = CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          sliver: SliverList.list(
            children: [
              Row(
                children: [
                  Expanded(child: _searchBar(m)),
                  if (_promoteView) ...[
                    AppSpacing.h12,
                    IntrinsicWidth(
                      child: AppButton(
                        label: 'All Organizers',
                        icon: Icons.groups_2_outlined,
                        variant: AppButtonVariant.outline,
                        fullWidth: false,
                        onPressed: _organizers,
                      ),
                    ),
                  ],
                  AppSpacing.h12,
                  IntrinsicWidth(
                    child: AppButton(
                      label: 'Create Account',
                      icon: Icons.person_add_alt_1_rounded,
                      fullWidth: false,
                      onPressed: m.busy ? null : () => _create(true),
                    ),
                  ),
                ],
              ),
              AppSpacing.v16,
              ..._header(m, compact: false),
              if (_promoteView) ..._insights(m, ins, wide: true),
              if (state != null)
                state
              else
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: CleanCard.radius,
                    border: context.isDark ? Border.all(color: p.border) : null,
                    boxShadow: cleanShadow(context),
                  ),
                  child: UserTable(
                    users: m.items,
                    actor: actor,
                    compact: panel,
                    openUid: open?.uid,
                    isSelected: m.isSelected,
                    canSelect: m.canSelect,
                    onToggle: m.toggle,
                    allSelected: m.allVisibleSelected,
                    onToggleAll: m.toggleAllVisible,
                    onAction: (u, a) => _run([u], a),
                    onActivity: (u) => _activity(u, true),
                  ),
                ),
              if (state == null) ...[
                AppSpacing.v12,
                Row(
                  children: [
                    Text(
                      'Showing ${Formatters.number(m.items.length)} of '
                      '${Formatters.number(total)}',
                      style: AppTextStyles.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    if (m.hasMore)
                      IntrinsicWidth(
                        child: AppButton(
                          label: 'Load more',
                          icon: Icons.expand_more_rounded,
                          variant: AppButtonVariant.outline,
                          size: AppButtonSize.sm,
                          fullWidth: false,
                          isLoading: m.loadingMore,
                          onPressed: m.loadMore,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_open != null) {
            setState(() => _open = null);
          } else {
            m.clearSelection();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: content),
            AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.normal),
              curve: AppMotion.emphasized,
              width: panel ? 380 : 0,
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(left: BorderSide(color: p.border)),
              ),
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  minWidth: 380,
                  maxWidth: 380,
                  child: open == null
                      ? const SizedBox.shrink()
                      : UserActivityView(
                          key: ValueKey(open.uid),
                          uid: open.uid,
                          initial: open,
                          onClose: () => setState(() => _open = null),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

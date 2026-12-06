import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/clean_header.dart';
import '../../../core/widgets/web_frame_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../data/repositories/admin_user_repository.dart';
import '../../../data/repositories/organizer_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/organizers_provider.dart';
import '../logic/user_admin_logic.dart';
import '../widgets/organizer_widgets.dart';
import '../widgets/user_action_dialog.dart';

/// M26 — All Organizers (`/a/organizers`): summary, sort chips, organizer
/// cards with View Events and Demote / Deactivate / Reactivate.
/// Phone: list. Web: 2–3 column grid, dialogs instead of sheets.
class AllOrganizersScreen extends StatelessWidget {
  const AllOrganizersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => OrganizersProvider(
        auth: c.read<AuthProvider>(),
        organizers: c.read<OrganizerRepository?>(),
        users: c.read<AdminUserRepository?>(),
      )..load(),
      child: const _AllOrganizersView(),
    );
  }
}

class _AllOrganizersView extends StatefulWidget {
  const _AllOrganizersView();

  @override
  State<_AllOrganizersView> createState() => _AllOrganizersViewState();
}

class _AllOrganizersViewState extends State<_AllOrganizersView> {
  OrganizersProvider get _o => context.read<OrganizersProvider>();

  /// "Promote" → back to User Search & Promote.
  void _promote() =>
      context.canPop() ? context.pop() : context.go(RouteNames.adminUsers);

  void _events(UserModel u, bool wide) {
    HapticFeedback.selectionClick();
    showOrganizerEvents(
      context,
      organizer: u,
      load: () => _o.eventsOf(u),
      wide: wide,
    );
  }

  void _activity(UserModel u) =>
      context.push(RouteNames.systemUserActivity(u.uid), extra: u);

  Future<void> _action(UserModel u, UserAction action) async {
    final o = _o;
    Widget? details;
    if (action == UserAction.demote) {
      try {
        final events = await o.activeUpcoming(u);
        if (events.isNotEmpty) details = ActiveEventsNote(events: events);
      } on AppException {
        details = null; // the dialog still works without the list
      }
    }
    if (!mounted) return;
    final choice = await showUserActionDialog(
      context,
      action: action,
      count: 1,
      details: details,
    );
    if (choice == null || !mounted) return;
    try {
      final msg = await o.apply(u, action, reason: choice.reason);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      context.showToast(msg, type: ToastType.success);
    } on AppException catch (e) {
      if (mounted) context.showToast(e.message, type: ToastType.error);
    }
  }

  Widget _card(OrganizersProvider o, UserModel u, bool wide) => OrganizerCard(
    key: ValueKey(u.uid),
    user: u,
    canDemote: o.can(u, UserAction.demote),
    canSetActive: o.can(
      u,
      u.isActive ? UserAction.deactivate : UserAction.reactivate,
    ),
    onEvents: () => _events(u, wide),
    onAction: (a) => _action(u, a),
    onActivity: () => _activity(u),
  );

  Widget _list(OrganizersProvider o, bool wide) {
    final items = o.items;
    if (!wide) {
      return Column(
        children: [
          for (final (i, u) in items.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _card(o, u, false).staggered(i),
            ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 1200 ? 3 : (c.maxWidth >= 720 ? 2 : 1);
        final w = (c.maxWidth - (cols - 1) * AppSpacing.lg) / cols;
        return Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.lg,
          children: [
            for (final (i, u) in items.indexed)
              SizedBox(width: w, child: _card(o, u, true).staggered(i)),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = context.watch<OrganizersProvider>();
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900 || WebFrameScope.active(context);
        final err = o.error;
        final List<Widget> children;
        if (!o.isAvailable) {
          children = const [
            EmptyState(
              icon: Icons.lock_person_outlined,
              title: 'Not available in preview',
              message:
                  'Sign in with a real Admin account to manage organizers.',
            ),
          ];
        } else if (!o.loaded) {
          children = const [ShimmerList(itemCount: 5, shrinkWrap: true)];
        } else if (err != null && o.items.isEmpty) {
          children = [ErrorState(message: err.message, onRetry: o.load)];
        } else if (o.items.isEmpty) {
          children = [
            EmptyState(
              icon: Icons.groups_2_outlined,
              title: 'No organizers yet',
              message: 'Promote an active student to create the first one.',
              actionLabel: 'Promote',
              onAction: _promote,
            ),
          ];
        } else {
          children = [
            OrganizerSummaryCard(summary: o.summary),
            AppSpacing.v16,
            OrganizerSortChips(sort: o.sort, onChanged: o.setSort),
            AppSpacing.v16,
            AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.normal),
              switchInCurve: AppMotion.enter,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: KeyedSubtree(key: ValueKey(o.sort), child: _list(o, wide)),
            ),
            AppSpacing.v8,
            const OrganizerTrustNote(),
          ];
        }

        return Scaffold(
          // Web: Promote moves to the page bar; phone: in the heading.
          appBar: !wide
              ? null
              : AppAppBar(
                  title: 'All Organizers',
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.md),
                      child: IntrinsicWidth(
                        child: AppButton(
                          label: 'Promote',
                          icon: Icons.person_add_alt_1_rounded,
                          variant: AppButtonVariant.outline,
                          size: AppButtonSize.sm,
                          fullWidth: false,
                          onPressed: _promote,
                        ),
                      ),
                    ),
                  ],
                ),
          body: SafeArea(
            top: !wide,
            child: RefreshIndicator(
              onRefresh: o.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(
                  wide ? AppSpacing.xxl : AppSpacing.page,
                ),
                children: [
                  if (!wide) ...[
                    CleanHeader(
                      main: 'All',
                      soft: 'Organizers',
                      actions: [
                        PillButton(
                          label: 'Promote',
                          icon: Icons.person_add_alt_1_rounded,
                          style: PillButtonStyle.soft,
                          onPressed: _promote,
                        ),
                      ],
                    ),
                    AppSpacing.v20,
                  ],
                  ...children,
                  const SizedBox(height: AppSpacing.xxl),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

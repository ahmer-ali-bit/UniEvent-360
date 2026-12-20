import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/router/role_tabs.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/auth_provider.dart';
import '../logic/account_logic.dart';
import '../logic/profile_logic.dart';

/// The account pages, used to highlight the sub-menu item.
enum AccountPage {
  overview,
  editProfile,
  interests,
  certificates,
  settings,
  password,
  deleteAccount,
  help,
}

/// White card of the clean style: radius 24 + soft shadow (thin border in
/// dark mode). [danger] adds a red outline (danger zone).
BoxDecoration accountCardDecoration(
  BuildContext context, {
  bool danger = false,
  bool raised = false,
}) {
  final p = context.palette;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: p.surface,
    borderRadius: CleanCard.radius,
    border: danger
        ? Border.all(color: AppColors.error.withValues(alpha: 0.45))
        : dark
        ? Border.all(color: p.border)
        : null,
    boxShadow: cleanShadow(context, raised: raised),
  );
}

/// WEB "Account center" layout (GitHub / Stripe style).
///
/// ```
/// ┌──────────────┬───────────────────────────────────┐
/// │ (AA) Ahmer   │  Page title                        │
/// │ ACCOUNT      │  description              [action] │
/// │ ▌Overview    │  ───────────────────────────────── │
/// │  Profile     │  page content (scrolls)            │
/// │ PREFERENCES  │                                    │
/// │  …           │                                    │
/// └──────────────┴───────────────────────────────────┘
/// ```
/// * Content ≥ 860 px: sticky sub-menu on the left.
/// * Narrower: the sub-menu becomes a scrollable tab strip on top.
/// * Only used by the WIDE branch of the account screens — phones keep
///   their own mobile layout.
class AccountWebLayout extends StatelessWidget {
  const AccountWebLayout({
    super.key,
    required this.current,
    required this.child,
    this.title,
    this.description,
    this.actions = const [],
    this.canLeave,
    this.maxWidth = 960,
  });

  final AccountPage current;
  final String? title;
  final String? description;
  final List<Widget> actions;
  final Widget child;
  final double maxWidth;

  /// Asked before leaving through the sub-menu (unsaved-changes guard).
  final Future<bool> Function()? canLeave;

  static const double navWidth = 248;

  /// Profile home of a role (Super Admin has no Profile tab → `/me`).
  static String overviewPath(UserRole role) {
    for (final t in RoleTabs.of(role)) {
      if (t.path.endsWith('/profile')) return t.path;
    }
    return RouteNames.me;
  }

  /// "Log out?" dialog → sign out.
  static Future<void> confirmLogout(BuildContext context) async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Log out?',
      message: 'You can sign back in any time with your email.',
      confirmLabel: 'Log out',
      icon: Icons.logout_rounded,
      color: AppColors.error,
    );
    if (!ok || !context.mounted) return;
    await context.read<AuthProvider>().signOut();
  }

  Future<void> _open(BuildContext context, _NavItem item) async {
    if (item.page != null && item.page == current) return;
    final guard = canLeave;
    if (guard != null && !await guard()) return;
    if (!context.mounted) return;
    if (item.page == AccountPage.overview) {
      context.go(item.path); // back to the profile home (closes the stack)
    } else if (current == AccountPage.overview || item.page == null) {
      context.push(item.path);
    } else {
      context.pushReplacement(item.path); // sibling page → no deep stack
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, UserModel?>((a) => a.user);
    if (user == null) return const SizedBox.shrink();
    final groups = _groupsFor(user);

    final header = title == null
        ? null
        : _PageHeader(
            title: title!,
            description: description,
            actions: actions,
          );

    Widget content(EdgeInsets padding) => SingleChildScrollView(
      padding: padding,
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [?header, if (header != null) AppSpacing.v24, child],
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 860) {
          final p = context.palette;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: navWidth,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.xxl,
                    AppSpacing.md,
                    AppSpacing.xxl,
                  ),
                  child: _SideNav(
                    user: user,
                    groups: groups,
                    current: current,
                    onOpen: (i) => _open(context, i),
                  ),
                ),
              ),
              Container(width: 1, color: p.border.withValues(alpha: 0.5)),
              Expanded(
                child: content(
                  const EdgeInsets.fromLTRB(
                    AppSpacing.xxxl + 8,
                    AppSpacing.xxl + 4,
                    AppSpacing.xxxl,
                    AppSpacing.huge + 16,
                  ),
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TabStrip(
              groups: groups,
              current: current,
              onOpen: (i) => _open(context, i),
            ),
            Expanded(
              child: content(
                const EdgeInsets.fromLTRB(
                  AppSpacing.xxl,
                  AppSpacing.xl,
                  AppSpacing.xxl,
                  AppSpacing.huge,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ───────────────────────────── Sub-menu ─────────────────────────────

class _NavItem {
  const _NavItem(
    this.page,
    this.label,
    this.icon,
    this.path, {
    this.danger = false,
  });

  /// Null = an outside link (always pushed, never highlighted).
  final AccountPage? page;
  final String label;
  final IconData icon;
  final String path;
  final bool danger;
}

List<(String, List<_NavItem>)> _groupsFor(UserModel user) {
  final student = ProfileLogic.showsStudentStuff(user.role);
  final system = RoleTabs.systemLinksOf(user.role);
  return [
    (
      'Account',
      [
        _NavItem(
          AccountPage.overview,
          'Overview',
          Icons.space_dashboard_outlined,
          AccountWebLayout.overviewPath(user.role),
        ),
        const _NavItem(
          AccountPage.editProfile,
          'Public profile',
          Icons.person_outline_rounded,
          RouteNames.editProfile,
        ),
        if (student) ...const [
          _NavItem(
            AccountPage.interests,
            'Interests',
            Icons.interests_outlined,
            RouteNames.interests,
          ),
          _NavItem(
            AccountPage.certificates,
            'Certificates',
            Icons.workspace_premium_outlined,
            RouteNames.certificates,
          ),
        ],
      ],
    ),
    (
      'Preferences',
      const [
        _NavItem(
          AccountPage.settings,
          'Notifications & theme',
          Icons.tune_rounded,
          RouteNames.settings,
        ),
      ],
    ),
    (
      'Security',
      [
        const _NavItem(
          AccountPage.password,
          'Password',
          Icons.lock_outline_rounded,
          RouteNames.changePassword,
        ),
        if (AccountLogic.canDeleteAccount(user.role))
          const _NavItem(
            AccountPage.deleteAccount,
            'Delete account',
            Icons.delete_outline_rounded,
            RouteNames.deleteAccount,
            danger: true,
          ),
      ],
    ),
    if (system.isNotEmpty)
      (
        'System',
        [for (final l in system) _NavItem(null, l.label, l.icon, l.path)],
      ),
    (
      'Support',
      const [
        _NavItem(
          AccountPage.help,
          'Help & Support',
          Icons.support_agent_outlined,
          RouteNames.help,
        ),
      ],
    ),
  ];
}

/// Left sub-menu: who is signed in, grouped links, Log out.
///
/// ✨ The highlight SLIDES from the previous page's item to the new one
/// (its last position is remembered between pages).
class _SideNav extends StatelessWidget {
  const _SideNav({
    required this.user,
    required this.groups,
    required this.current,
    required this.onOpen,
  });

  final UserModel user;
  final List<(String, List<_NavItem>)> groups;
  final AccountPage current;
  final ValueChanged<_NavItem> onOpen;

  static const double _labelH = 30;
  static const double _itemH = 40;
  static const double _gap = 2;
  static const double _groupGap = 14;

  /// Where the highlight was on the previous page.
  static double? _lastY;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final rows = <Widget>[];
    double y = 0;
    double? selectedY;
    for (final (label, items) in groups) {
      rows.add(
        SizedBox(
          height: _labelH,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: AppSpacing.md),
              child: Text(
                label.toUpperCase(),
                maxLines: 1,
                style: AppTextStyles.micro.copyWith(
                  color: p.textHint,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
      y += _labelH;
      for (final item in items) {
        final selected = item.page != null && item.page == current;
        if (selected) selectedY = y;
        rows.add(
          SizedBox(
            height: _itemH,
            child: _SideNavItem(
              item: item,
              selected: selected,
              onTap: () => onOpen(item),
            ),
          ),
        );
        rows.add(const SizedBox(height: _gap));
        y += _itemH + _gap;
      }
      rows.add(const SizedBox(height: _groupGap));
      y += _groupGap;
    }
    final from = _lastY ?? selectedY;
    _lastY = selectedY;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Identity(user: user),
        AppSpacing.v20,
        Stack(
          children: [
            if (selectedY != null)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: from, end: selectedY),
                duration: AppMotion.of(context, AppMotion.slow),
                curve: AppMotion.emphasized,
                builder: (context, top, _) => Positioned(
                  top: top,
                  left: 0,
                  right: 0,
                  height: _itemH,
                  child: const _Highlight(),
                ),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ],
        ),
        Divider(height: AppSpacing.xl, color: p.border.withValues(alpha: 0.6)),
        SizedBox(
          height: _itemH,
          child: _SideNavItem(
            item: const _NavItem(null, 'Log out', Icons.logout_rounded, ''),
            selected: false,
            danger: true,
            onTap: () => AccountWebLayout.confirmLogout(context),
          ),
        ),
      ],
    );
  }
}

class _Highlight extends StatelessWidget {
  const _Highlight();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      alignment: Alignment.centerLeft,
      child: Container(
        width: 3,
        height: 18,
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _Identity extends StatelessWidget {
  const _Identity({required this.user});
  final UserModel user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = RoleTabs.colorOf(user.role);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        children: [
          AppAvatar(name: user.name, imageUrl: user.photoUrl, size: 40),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        user.role.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SideNavItem extends StatefulWidget {
  const _SideNavItem({
    required this.item,
    required this.selected,
    required this.onTap,
    this.danger = false,
  });

  final _NavItem item;
  final bool selected;
  final bool danger;
  final VoidCallback onTap;

  @override
  State<_SideNavItem> createState() => _SideNavItemState();
}

class _SideNavItemState extends State<_SideNavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final danger = widget.danger || widget.item.danger;
    final fg = widget.selected
        ? AppColors.primary
        : danger
        ? (_hover ? AppColors.error : AppColors.error.withValues(alpha: 0.85))
        : (_hover ? p.textPrimary : p.textSecondary);
    return Semantics(
      button: true,
      selected: widget.selected,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            hoverColor: widget.selected
                ? Colors.transparent
                : (danger ? p.errorSoft : p.surfaceVariant).withValues(
                    alpha: 0.7,
                  ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  // ✨ Icon nudges right on hover.
                  AnimatedSlide(
                    duration: AppMotion.of(context, AppMotion.fast),
                    offset: Offset(_hover && !widget.selected ? 0.15 : 0, 0),
                    child: Icon(widget.item.icon, size: 19, color: fg),
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: Text(
                      widget.item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body.copyWith(
                        color: fg,
                        fontWeight: widget.selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (widget.item.page == null && widget.item.path.isNotEmpty)
                    Icon(Icons.north_east_rounded, size: 14, color: p.textHint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Narrow web (< 860 px content): the sub-menu as a tab strip.
class _TabStrip extends StatelessWidget {
  const _TabStrip({
    required this.groups,
    required this.current,
    required this.onOpen,
  });

  final List<(String, List<_NavItem>)> groups;
  final AccountPage current;
  final ValueChanged<_NavItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final items = [for (final g in groups) ...g.$2];
    return Container(
      height: 56,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: p.border.withValues(alpha: 0.6)),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.sm + 2,
        ),
        itemCount: items.length,
        separatorBuilder: (_, _) => AppSpacing.h8,
        itemBuilder: (context, i) {
          final item = items[i];
          final selected = item.page != null && item.page == current;
          return Material(
            color: selected ? p.primarySoft : Colors.transparent,
            borderRadius: BorderRadius.circular(40),
            child: InkWell(
              borderRadius: BorderRadius.circular(40),
              onTap: () => onOpen(item),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.icon,
                      size: 17,
                      color: selected ? AppColors.primary : p.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      item.label,
                      style: AppTextStyles.label.copyWith(
                        color: selected ? AppColors.primary : p.textSecondary,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    required this.description,
    required this.actions,
  });

  final String title;
  final String? description;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cut = title.lastIndexOf(' ');
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // "Account overview" → dark "Account" + soft "overview."
        TwoToneTitle(
          main: cut < 0 ? title : title.substring(0, cut),
          soft: cut < 0 ? '' : '${title.substring(cut + 1)}.',
          size: 30,
        ),
        if (description != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            description!,
            style: AppTextStyles.body.copyWith(color: p.textSecondary),
          ),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.md,
          children: [
            text,
            if (actions.isNotEmpty)
              Wrap(spacing: AppSpacing.sm, children: actions),
          ],
        ),
      ],
    ).fadeInUp();
  }
}

// ───────────────────────────── Building blocks ─────────────────────────────

/// Settings row in two columns: title + description on the LEFT, controls
/// on the RIGHT (stacks when narrow). Classic web-settings pattern.
class AccountSection extends StatelessWidget {
  const AccountSection({
    super.key,
    required this.title,
    required this.description,
    required this.child,
    this.footer,
    this.index = 0,
  });

  final String title;
  final String description;
  final Widget child;
  final Widget? footer;
  final int index;

  /// Thin line between two sections.
  static Widget divider(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl + 4),
    child: Divider(
      height: 1,
      color: context.palette.border.withValues(alpha: 0.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: AppTextStyles.title.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.xs + 2),
        Text(
          description,
          style: AppTextStyles.caption.copyWith(
            color: p.textSecondary,
            height: 1.5,
          ),
        ),
        if (footer != null) ...[AppSpacing.v12, footer!],
      ],
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 720) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 232, child: info),
              const SizedBox(width: AppSpacing.huge),
              Expanded(child: child),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [info, AppSpacing.v16, child],
        );
      },
    ).staggered(index);
  }
}

/// Soft card; children are separated by thin lines.
class WebPanel extends StatelessWidget {
  const WebPanel({super.key, required this.children, this.danger = false});

  final List<Widget> children;

  /// Red border (danger zone).
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final line = Divider(height: 1, color: p.border.withValues(alpha: 0.5));
    return Container(
      decoration: accountCardDecoration(context, danger: danger),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) line,
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One dense web row: icon · title/subtitle · trailing control.
/// Hover tint when tappable; chevron nudges on hover ✨.
class WebRow extends StatefulWidget {
  const WebRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.trailing,
    this.onTap,
    this.danger = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  State<WebRow> createState() => _WebRowState();
}

class _WebRowState extends State<WebRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tappable = widget.onTap != null;
    final titleColor = widget.danger ? AppColors.error : p.textPrimary;
    return MouseRegion(
      cursor: tappable ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          hoverColor: p.surfaceVariant.withValues(alpha: 0.55),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.md + 2,
            ),
            child: Row(
              children: [
                if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: 20,
                    color:
                        widget.iconColor ??
                        (widget.danger ? AppColors.error : p.textSecondary),
                  ),
                  AppSpacing.h16,
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: titleColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (widget.subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.subtitle!,
                          style: AppTextStyles.caption.copyWith(
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.trailing != null) ...[
                  AppSpacing.h16,
                  widget.trailing!,
                ] else if (tappable) ...[
                  AppSpacing.h12,
                  AnimatedSlide(
                    duration: AppMotion.of(context, AppMotion.fast),
                    offset: Offset(_hover ? 0.25 : 0, 0),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: _hover ? AppColors.primary : p.textHint,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Card with a header line (title + optional action) — dashboards.
class WebCard extends StatelessWidget {
  const WebCard({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.action,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.xl,
      AppSpacing.sm,
      AppSpacing.xl,
      AppSpacing.lg,
    ),
  });

  final String title;
  final IconData? icon;
  final Widget? action;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: accountCardDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Icon(icon, size: 17, color: AppColors.primary),
                  ),
                  AppSpacing.h12,
                ],
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.title.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SizedBox(height: 36, child: action),
              ],
            ),
          ),
          Divider(height: 1, color: p.border.withValues(alpha: 0.4)),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// "Label ……… value" line of a definition list.
class WebInfoRow extends StatelessWidget {
  const WebInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.locked = false,
    this.placeholder = 'Not added',
  });

  final String label;
  final String? value;

  /// 🔒 = comes from the university email, cannot be edited.
  final bool locked;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final empty = value == null || value!.trim().isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md - 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 128,
            child: Text(
              label,
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ),
          AppSpacing.h12,
          Expanded(
            child: Text(
              empty ? placeholder : value!,
              style: AppTextStyles.body.copyWith(
                color: empty ? p.textHint : p.textPrimary,
                fontWeight: empty ? FontWeight.w400 : FontWeight.w600,
                fontStyle: empty ? FontStyle.italic : null,
              ),
            ),
          ),
          if (locked)
            Tooltip(
              message: 'From your university email',
              child: Icon(
                Icons.lock_outline_rounded,
                size: 15,
                color: p.textHint,
              ),
            ),
        ],
      ),
    );
  }
}

/// ✨ KPI tile: Indigo icon chip, big number (counts up) or text, label.
/// Lifts a little on hover.
class WebStatTile extends StatefulWidget {
  const WebStatTile({
    super.key,
    required this.icon,
    required this.label,
    this.value,
    this.text,
  });

  final IconData icon;
  final String label;
  final int? value;
  final String? text;

  @override
  State<WebStatTile> createState() => _WebStatTileState();
}

class _WebStatTileState extends State<WebStatTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTextStyles.h2.copyWith(color: p.textPrimary);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.normal),
        curve: AppMotion.enter,
        transform: Matrix4.translationValues(0, _hover ? -4 : 0, 0),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: accountCardDecoration(context, raised: _hover),
        child: Row(
          children: [
            AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.fast),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _hover ? AppColors.primary : p.primarySoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(
                widget.icon,
                color: _hover ? Colors.white : AppColors.primary,
                size: 20,
              ),
            ),
            AppSpacing.h12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: widget.value != null
                        ? AnimatedCount(value: widget.value!, style: style)
                        : Text(widget.text ?? '—', style: style),
                  ),
                  Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lays children out in [columns] equal columns (wraps into rows).
class WebGrid extends StatelessWidget {
  const WebGrid({
    super.key,
    required this.children,
    required this.minItemWidth,
    this.maxColumns = 4,
    this.gap = AppSpacing.lg,
  });

  final List<Widget> children;
  final double minItemWidth;
  final int maxColumns;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final fit = ((c.maxWidth + gap) / (minItemWidth + gap)).floor();
        final cols = fit.clamp(1, math.min(maxColumns, children.length));
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children) SizedBox(width: w, child: child),
          ],
        );
      },
    );
  }
}

// ───────────────────────────── Theme picker ─────────────────────────────

/// ✨ Web theme picker: three mini app-window previews (System is split
/// light / dark). The chosen one gets a ring, a check badge and pops.
class ThemePreviewPicker extends StatelessWidget {
  const ThemePreviewPicker({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    const options = [
      (ThemeMode.system, 'System', Icons.brightness_auto_rounded),
      (ThemeMode.light, 'Light', Icons.light_mode_rounded),
      (ThemeMode.dark, 'Dark', Icons.dark_mode_rounded),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: _ThemeCard(
              mode: options[i].$1,
              label: options[i].$2,
              icon: options[i].$3,
              selected: mode == options[i].$1,
              onTap: () => onChanged(options[i].$1),
            ),
          ),
        ],
      ],
    );
  }
}

class _ThemeCard extends StatefulWidget {
  const _ThemeCard({
    required this.mode,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final ThemeMode mode;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ThemeCard> createState() => _ThemeCardState();
}

class _ThemeCardState extends State<_ThemeCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fast = AppMotion.of(context, AppMotion.fast);
    final sel = widget.selected;
    final preview = switch (widget.mode) {
      ThemeMode.light => const _MiniWindow(dark: false),
      ThemeMode.dark => const _MiniWindow(dark: true),
      ThemeMode.system => const Stack(
        fit: StackFit.expand,
        children: [
          _MiniWindow(dark: false),
          ClipPath(clipper: _DiagonalClipper(), child: _MiniWindow(dark: true)),
        ],
      ),
    };
    return Semantics(
      button: true,
      selected: sel,
      label: '${widget.label} theme',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedScale(
                scale: sel ? 1 : (_hover ? 0.985 : 0.965),
                duration: AppMotion.of(context, AppMotion.normal),
                curve: Curves.easeOutBack,
                child: AnimatedContainer(
                  duration: fast,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(
                      width: 2,
                      color: sel
                          ? AppColors.primary
                          : (_hover ? p.textHint : p.border),
                    ),
                    boxShadow: [
                      if (sel)
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.25),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                    ],
                  ),
                  child: AspectRatio(
                    aspectRatio: 1.6,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          child: preview,
                        ),
                        Positioned(
                          top: 6,
                          right: 6,
                          child: AnimatedScale(
                            scale: sel ? 1 : 0,
                            duration: AppMotion.of(context, AppMotion.normal),
                            curve: Curves.elasticOut,
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              AppSpacing.v12,
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.icon,
                    size: 16,
                    color: sel ? AppColors.primary : p.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.label.copyWith(
                        color: sel ? AppColors.primary : p.textPrimary,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                      ),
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
}

/// A tiny drawing of the app window (top bar, sidebar, cards).
class _MiniWindow extends StatelessWidget {
  const _MiniWindow({required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xFF0B1020) : const Color(0xFFF1F5F9);
    final panel = dark ? const Color(0xFF1F2937) : Colors.white;
    final line = dark ? const Color(0xFF374151) : const Color(0xFFE2E8F0);
    Widget bar(double w, {Color? color, double h = 5}) => FractionallySizedBox(
      widthFactor: w,
      alignment: Alignment.centerLeft,
      child: Container(
        height: h,
        decoration: BoxDecoration(
          color: color ?? line,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
    return ColoredBox(
      color: bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 12,
            color: panel,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                for (final c in const [
                  Color(0xFFEF4444),
                  Color(0xFFF59E0B),
                  Color(0xFF22C55E),
                ])
                  Container(
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 26,
                  color: panel,
                  padding: const EdgeInsets.all(5),
                  child: Column(
                    children: [
                      bar(1, color: AppColors.primary, h: 4),
                      const SizedBox(height: 4),
                      bar(0.8, h: 4),
                      const SizedBox(height: 4),
                      bar(0.9, h: 4),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        bar(0.55, color: AppColors.primary),
                        const SizedBox(height: 4),
                        bar(0.8),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Row(
                            children: [
                              for (var i = 0; i < 2; i++) ...[
                                if (i > 0) const SizedBox(width: 4),
                                Expanded(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: panel,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps the bottom-right triangle (System = half light, half dark).
class _DiagonalClipper extends CustomClipper<Path> {
  const _DiagonalClipper();

  @override
  Path getClip(Size size) => Path()
    ..moveTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_DiagonalClipper oldClipper) => false;
}

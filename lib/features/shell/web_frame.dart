import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/enums.dart';
import '../../core/router/role_tabs.dart';
import '../../core/router/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/extensions.dart';
import '../../core/widgets/web_frame_scope.dart';
import '../../core/widgets/widgets.dart';
import '../../providers/auth_provider.dart';
import '../notifications/widgets/notification_bell_button.dart';
import 'brand_mark.dart';

/// Dark indigo used by the web navigation (navbar + sidebar).
const Color _navy = Color(0xFF1E1B4B);
const Color _navyDeep = Color(0xFF17153B);

/// The web / desktop frame (≥ 1024 px). Two real web layouts:
///
/// - **Students + volunteers → website**: dark navbar on top (logo, links,
///   search, theme, bell, avatar), a white page bar with back + breadcrumb
///   on pushed pages, and the page below (pages end with [WebFooter]).
/// - **Organizer / Admin / Super Admin → dashboard**: dark collapsible
///   sidebar (Ctrl+B), white top bar, light grey work area.
///
/// Used by the role tabs ([AdaptiveShell]) and every pushed page
/// ([PageFrame]), so the navigation never disappears.
class WebFrame extends StatelessWidget {
  const WebFrame({
    super.key,
    required this.role,
    required this.title,
    required this.onTab,
    required this.child,
    this.selectedIndex,
    this.subtitle,
    this.crumbs = const [],
    this.onBack,
    this.headerAnimation,
    this.actions,
  });

  final UserRole role;

  /// Page / tab title (dashboard top bar, website page bar).
  final String title;
  final String? subtitle;

  /// Breadcrumb parents, e.g. `['Profile', 'Settings']`.
  final List<String> crumbs;

  /// Highlighted tab (null = none, e.g. a shared page).
  final int? selectedIndex;
  final ValueChanged<int> onTab;

  /// Back button (pushed pages). Esc does the same.
  final VoidCallback? onBack;

  /// Route animation to fade the title in with the page.
  final Animation<double>? headerAnimation;

  /// Slot the page's app-bar actions are moved into (pushed pages).
  final ValueNotifier<List<Widget>?>? actions;
  final Widget child;

  /// Width of the website content column (navbar, page bar, pages).
  static const double contentMax = 1200;

  /// Dashboard sidebar preference. Null follows the responsive default.
  static final ValueNotifier<bool?> sidebarCollapsed = ValueNotifier(null);

  /// Keep enough room for wide dashboard pages beside the sidebar.
  static const double sidebarAutoCollapseBreakpoint = 1200;

  static void toggleSidebar(BuildContext context) {
    final current = sidebarCollapsed.value ??
        MediaQuery.sizeOf(context).width < sidebarAutoCollapseBreakpoint;
    sidebarCollapsed.value = !current;
  }

  /// Students and volunteers get the website layout.
  static bool isSite(UserRole role) =>
      role == UserRole.student || role == UserRole.volunteer;

  @override
  Widget build(BuildContext context) {
    final tabs = RoleTabs.of(role);
    final site = isSite(role);
    final heading = _Heading(
      key: ValueKey('$title|${crumbs.join('/')}'),
      title: title,
      subtitle: subtitle,
      crumbs: crumbs,
    );
    return WebShortcuts(
      tabCount: tabs.length,
      onTab: onTab,
      onBack: onBack,
      onToggleSidebar: site ? null : () => toggleSidebar(context),
      child: site
          ? _SiteLayout(frame: this, tabs: tabs, heading: heading)
          : _DashLayout(frame: this, tabs: tabs, heading: heading),
    );
  }
}

/// Desktop keyboard shortcuts: Ctrl/⌘+K = search, Alt+1…5 = tabs,
/// Esc = back (pushed pages), Ctrl+B = collapse sidebar (dashboard).
class WebShortcuts extends StatelessWidget {
  const WebShortcuts({
    super.key,
    required this.tabCount,
    required this.onTab,
    required this.child,
    this.onBack,
    this.onToggleSidebar,
  });

  final int tabCount;
  final ValueChanged<int> onTab;
  final VoidCallback? onBack;
  final VoidCallback? onToggleSidebar;
  final Widget child;

  static const _digits = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
  ];

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            context.push(RouteNames.search),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            context.push(RouteNames.search),
        for (var i = 0; i < tabCount && i < _digits.length; i++)
          SingleActivator(_digits[i], alt: true): () => onTab(i),
        const SingleActivator(LogicalKeyboardKey.escape): ?onBack,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true):
            ?onToggleSidebar,
      },
      child: Focus(autofocus: true, child: child),
    );
  }
}

/// Fades / slides [child] in with the route (titles of pushed pages).
Widget _withEntrance(
  BuildContext context,
  Animation<double>? animation,
  Widget child,
) {
  if (animation == null || AppMotion.reduced(context)) return child;
  final curved = CurvedAnimation(parent: animation, curve: AppMotion.enter);
  return FadeTransition(
    opacity: curved,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0.04, 0),
        end: Offset.zero,
      ).animate(curved),
      child: child,
    ),
  );
}

/// Title swap animation used by both layouts.
Widget _switcher(BuildContext context, Widget child) => AnimatedSwitcher(
  duration: AppMotion.of(context, AppMotion.normal),
  transitionBuilder: (child, a) => FadeTransition(
    opacity: a,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.25),
        end: Offset.zero,
      ).animate(a),
      child: child,
    ),
  ),
  layoutBuilder: (current, previous) =>
      Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
  child: child,
);

/// Page actions (e.g. "Save") moved here from the page's app bar.
Widget _actionsSlot(ValueNotifier<List<Widget>?>? slot) => slot == null
    ? const SizedBox.shrink()
    : ValueListenableBuilder<List<Widget>?>(
        valueListenable: slot,
        builder: (context, list, _) => list == null
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(left: AppSpacing.md),
                child: Row(mainAxisSize: MainAxisSize.min, children: list),
              ),
      );

// ═════════════════════════════ Website layout ═════════════════════════════

class _SiteLayout extends StatelessWidget {
  const _SiteLayout({
    required this.frame,
    required this.tabs,
    required this.heading,
  });

  final WebFrame frame;
  final List<RoleTab> tabs;
  final Widget heading;

  @override
  Widget build(BuildContext context) {
    final back = frame.onBack;
    return Material(
      color: context.palette.background,
      child: Column(
        children: [
          _SiteNavbar(
            tabs: tabs,
            selectedIndex: frame.selectedIndex,
            onTab: frame.onTab,
          ),
          if (back != null)
            _PageBar(
              onBack: back,
              heading: _withEntrance(context, frame.headerAnimation, heading),
              actions: frame.actions,
            ),
          // Pages line up with the navbar's centred content column.
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: WebFrame.contentMax,
                ),
                child: WebFrameScope(
                  actions: frame.actions,
                  child: frame.child,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dark website navbar: logo · links · search · theme · bell · avatar.
class _SiteNavbar extends StatelessWidget {
  const _SiteNavbar({
    required this.tabs,
    required this.selectedIndex,
    required this.onTab,
  });

  final List<RoleTab> tabs;
  final int? selectedIndex;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isMac = Theme.of(context).platform == TargetPlatform.macOS;
    final profile = tabs.indexWhere((t) => t.path.endsWith('/profile'));
    return Container(
      height: 72,
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [_navyDeep, _navy, Color(0xFF2B2670)]),
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: WebFrame.contentMax),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
              child: Row(
                children: [
                  InkWell(
                    borderRadius: AppRadius.brMd,
                    onTap: () => onTab(0),
                    child: const BrandMark(
                      size: 38,
                      showName: true,
                      nameColor: Colors.white,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xxl),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (var i = 0; i < tabs.length; i++)
                            if (i != profile)
                              _NavLink(
                                tab: tabs[i],
                                selected: i == selectedIndex,
                                shortcut: 'Alt+${i + 1}',
                                onTap: () => onTab(i),
                              ),
                        ],
                      ),
                    ),
                  ),
                  if (width >= 1180)
                    SizedBox(
                      width: 260,
                      child: _SearchLauncher(
                        hint: isMac ? '⌘K' : 'Ctrl+K',
                        dark: true,
                      ),
                    )
                  else
                    IconButton(
                      tooltip: 'Search',
                      onPressed: () => context.push(RouteNames.search),
                      icon: const Icon(
                        Icons.search_rounded,
                        color: Colors.white,
                      ),
                    ),
                  const SizedBox(width: AppSpacing.sm),
                  const ThemeToggleButton(color: Colors.white),
                  const NotificationBellButton(color: Colors.white),
                  const SizedBox(width: AppSpacing.sm),
                  AccountMenu(
                    tabs: tabs,
                    onTab: onTab,
                    ringColor: selectedIndex != null && selectedIndex == profile
                        ? Colors.white
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One navbar link: white text, soft pill + underline when active.
class _NavLink extends StatefulWidget {
  const _NavLink({
    required this.tab,
    required this.selected,
    required this.shortcut,
    required this.onTap,
  });

  final RoleTab tab;
  final bool selected;
  final String shortcut;
  final VoidCallback onTap;

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final d = AppMotion.of(context, AppMotion.fast);
    final fg = selected || _hover
        ? Colors.white
        : Colors.white.withValues(alpha: 0.68);
    return Tooltip(
      message: '${widget.tab.label}  (${widget.shortcut})',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Semantics(
          button: true,
          selected: selected,
          label: widget.tab.label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: SizedBox(
              height: 72,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedContainer(
                    duration: d,
                    curve: AppMotion.enter,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(
                        alpha: selected ? 0.14 : (_hover ? 0.07 : 0),
                      ),
                      borderRadius: AppRadius.brPill,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          selected ? widget.tab.activeIcon : widget.tab.icon,
                          size: 18,
                          color: fg,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          widget.tab.label,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: fg,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ✨ Underline grows in under the active link.
                  Positioned(
                    bottom: 0,
                    child: AnimatedContainer(
                      duration: AppMotion.of(context, AppMotion.normal),
                      curve: AppMotion.emphasized,
                      width: selected ? 28 : 0,
                      height: 3,
                      decoration: const BoxDecoration(
                        color: Color(0xFFA5B4FC),
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// White bar under the navbar on pushed pages: back · breadcrumb · title.
class _PageBar extends StatelessWidget {
  const _PageBar({
    required this.onBack,
    required this.heading,
    required this.actions,
  });

  final VoidCallback onBack;
  final Widget heading;
  final ValueNotifier<List<Widget>?>? actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 84,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: WebFrame.contentMax),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
            child: Row(
              children: [
                _BackButton(onTap: onBack),
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: _switcher(context, heading)),
                _actionsSlot(actions),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════ Dashboard layout ════════════════════════════

class _DashLayout extends StatelessWidget {
  const _DashLayout({
    required this.frame,
    required this.tabs,
    required this.heading,
  });

  final WebFrame frame;
  final List<RoleTab> tabs;
  final Widget heading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Light grey work area so white cards and tables stand out.
    final work = context.isDark
        ? context.palette.background
        : const Color(0xFFF5F6FA);
    return Material(
      color: work,
      child: Row(
        children: [
          ValueListenableBuilder<bool?>(
            valueListenable: WebFrame.sidebarCollapsed,
            builder: (context, preference, _) => _Sidebar(
              tabs: tabs,
              links: RoleTabs.systemLinksOf(frame.role),
              role: frame.role,
              selectedIndex: frame.selectedIndex,
              onTap: frame.onTab,
              collapsed: preference ??
                  MediaQuery.sizeOf(context).width <
                      WebFrame.sidebarAutoCollapseBreakpoint,
            ),
          ),
          Expanded(
            child: Column(
              children: [
                _TopBar(
                  heading: _withEntrance(
                    context,
                    frame.headerAnimation,
                    heading,
                  ),
                  onBack: frame.onBack,
                  tabs: tabs,
                  onTab: frame.onTab,
                  actions: frame.actions,
                ),
                Expanded(
                  child: Theme(
                    data: theme.copyWith(scaffoldBackgroundColor: work),
                    child: WebFrameScope(
                      actions: frame.actions,
                      child: frame.child,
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

/// Dark collapsible sidebar (264 px ↔ 84 px icons only).
class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.tabs,
    required this.links,
    required this.role,
    required this.selectedIndex,
    required this.onTap,
    required this.collapsed,
  });

  final List<RoleTab> tabs;
  final List<RoleTab> links;
  final UserRole role;
  final int? selectedIndex;
  final ValueChanged<int> onTap;
  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final user = context
        .select<AuthProvider, ({String name, String email, String? photo})>(
          (a) => (
            name: a.user?.name ?? 'Guest',
            email: a.user?.email ?? '',
            photo: a.user?.photoUrl,
          ),
        );
    final path = GoRouter.maybeOf(
      context,
    )?.routerDelegate.currentConfiguration.uri.path;

    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.emphasized,
      width: collapsed ? 84 : 264,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_navy, _navyDeep],
        ),
      ),
      child: SafeArea(
        right: false,
        // Labels only once the animated width has room for them.
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 200;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? AppSpacing.xl : 0,
                    AppSpacing.xl,
                    wide ? AppSpacing.lg : 0,
                    AppSpacing.sm,
                  ),
                  child: wide
                      ? Row(
                          children: [
                            const Expanded(
                              child: BrandMark(
                                size: 38,
                                showName: true,
                                nameColor: Colors.white,
                              ),
                            ),
                            RoleBadge(role: role.value, dense: true),
                          ],
                        )
                      : const Center(child: BrandMark(size: 40)),
                ),
                _SectionLabel('MENU', wide: wide),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        _SideItem(
                          tab: tabs[i],
                          selected: i == selectedIndex,
                          shortcut: 'Alt+${i + 1}',
                          wide: wide,
                          onTap: () => onTap(i),
                        ),
                      if (links.isNotEmpty) ...[
                        _SectionLabel('SYSTEM', wide: wide, left: 16),
                        for (final link in links)
                          _SideItem(
                            tab: link,
                            selected: path == link.path,
                            shortcut: 'opens page',
                            trailingIcon: Icons.north_east_rounded,
                            wide: wide,
                            onTap: () => context.push(link.path),
                          ),
                      ],
                    ],
                  ),
                ),
                _UserCard(
                  name: user.name,
                  email: user.email,
                  photo: user.photo,
                  wide: wide,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {required this.wide, this.left = 28});
  final String text;
  final bool wide;

  /// Lines the label up with the item icons.
  final double left;

  @override
  Widget build(BuildContext context) {
    if (!wide) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.md,
        ),
        child: Divider(height: 1, color: Colors.white.withValues(alpha: 0.12)),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(left, AppSpacing.lg, 16, AppSpacing.sm),
      child: Text(
        text,
        style: AppTextStyles.label.copyWith(
          color: Colors.white.withValues(alpha: 0.38),
          letterSpacing: 1.4,
        ),
      ),
    );
  }
}

class _SideItem extends StatefulWidget {
  const _SideItem({
    required this.tab,
    required this.selected,
    required this.shortcut,
    required this.wide,
    required this.onTap,
    this.trailingIcon,
  });

  final RoleTab tab;
  final bool selected;
  final String shortcut;
  final bool wide;

  /// Small hint icon on the right (↗ for links that open a page).
  final IconData? trailingIcon;
  final VoidCallback onTap;

  @override
  State<_SideItem> createState() => _SideItemState();
}

class _SideItemState extends State<_SideItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final wide = widget.wide;
    final d = AppMotion.of(context, AppMotion.fast);
    // Active item: solid white pill with indigo ink.
    final fg = selected
        ? AppColors.primary
        : Colors.white.withValues(alpha: _hover ? 1 : 0.72);
    final bg = selected
        ? Colors.white
        : Colors.white.withValues(alpha: _hover ? 0.08 : 0);
    final icon = AnimatedSlide(
      duration: d,
      offset: Offset(_hover && !selected && wide ? 0.12 : 0, 0),
      child: Icon(
        selected ? widget.tab.activeIcon : widget.tab.icon,
        color: fg,
        size: 22,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Tooltip(
        message: '${widget.tab.label}  (${widget.shortcut})',
        waitDuration: Duration(milliseconds: wide ? 600 : 0),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: Semantics(
            button: true,
            selected: selected,
            label: widget.tab.label,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: AnimatedContainer(
                duration: d,
                curve: AppMotion.enter,
                height: 48,
                padding: EdgeInsets.symmetric(
                  horizontal: wide ? AppSpacing.lg : 0,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: AppRadius.brPill,
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ]
                      : null,
                ),
                child: wide
                    ? Row(
                        children: [
                          icon,
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              widget.tab.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.body.copyWith(
                                color: fg,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (widget.trailingIcon != null)
                            Icon(widget.trailingIcon, size: 16, color: fg),
                        ],
                      )
                    : Center(child: icon),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.name,
    required this.email,
    required this.photo,
    required this.wide,
  });

  final String name;
  final String email;
  final String? photo;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final signOut = IconButton(
      tooltip: 'Sign out',
      icon: Icon(
        Icons.logout_rounded,
        color: Colors.white.withValues(alpha: 0.7),
        size: 20,
      ),
      onPressed: () => context.read<AuthProvider>().signOut(),
    );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Container(
        padding: EdgeInsets.all(wide ? AppSpacing.md : AppSpacing.xs),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: wide
            ? Row(
                children: [
                  AppAvatar(name: name, imageUrl: photo, size: 40),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.body.copyWith(
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            color: Colors.white.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  signOut,
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: AppSpacing.xs),
                  AppAvatar(name: name, imageUrl: photo, size: 36),
                  signOut,
                ],
              ),
      ),
    );
  }
}

/// Dashboard top bar: collapse · back · title · actions · search · icons.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.heading,
    required this.onBack,
    required this.tabs,
    required this.onTab,
    required this.actions,
  });

  final Widget heading;
  final VoidCallback? onBack;
  final List<RoleTab> tabs;
  final ValueChanged<int> onTab;
  final ValueNotifier<List<Widget>?>? actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final width = MediaQuery.sizeOf(context).width;
    final isMac = Theme.of(context).platform == TargetPlatform.macOS;
    final back = onBack;
    return Container(
      height: 72,
      padding: const EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.xxl,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          ValueListenableBuilder<bool?>(
            valueListenable: WebFrame.sidebarCollapsed,
            builder: (context, preference, _) {
              final collapsed = preference ??
                  width < WebFrame.sidebarAutoCollapseBreakpoint;
              return IconButton(
                tooltip: collapsed
                    ? 'Expand sidebar (Ctrl+B)'
                    : 'Collapse sidebar (Ctrl+B)',
                onPressed: () => WebFrame.toggleSidebar(context),
                icon: AnimatedRotation(
                  turns: collapsed ? 0.5 : 0,
                  duration: AppMotion.of(context, AppMotion.normal),
                  child: Icon(Icons.menu_open_rounded, color: p.textSecondary),
                ),
              );
            },
          ),
          const SizedBox(width: AppSpacing.sm),
          if (back != null) ...[
            _BackButton(onTap: back),
            const SizedBox(width: AppSpacing.lg),
          ],
          Expanded(child: _switcher(context, heading)),
          _actionsSlot(actions),
          const SizedBox(width: AppSpacing.lg),
          SizedBox(
            width: width >= 1280 ? 340 : 240,
            child: _SearchLauncher(hint: isMac ? '⌘K' : 'Ctrl+K'),
          ),
          const SizedBox(width: AppSpacing.md),
          const ThemeToggleButton(),
          const SizedBox(width: AppSpacing.xs),
          const NotificationBellButton(),
          const SizedBox(width: AppSpacing.sm),
          AccountMenu(tabs: tabs, onTab: onTab),
        ],
      ),
    );
  }
}

// ═══════════════════════════════ Shared bits ═══════════════════════════════

/// Breadcrumb + title, or title + subtitle.
class _Heading extends StatelessWidget {
  const _Heading({
    super.key,
    required this.title,
    required this.subtitle,
    required this.crumbs,
  });

  final String title;
  final String? subtitle;
  final List<String> crumbs;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sub = subtitle;
    final crumbStyle = AppTextStyles.caption.copyWith(color: p.textHint);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (crumbs.isNotEmpty)
          Text.rich(
            TextSpan(
              children: [
                for (final c in crumbs) ...[
                  TextSpan(text: c),
                  const TextSpan(text: '  ›  '),
                ],
                TextSpan(
                  text: title,
                  style: crumbStyle.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: crumbStyle,
          ),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.h2.copyWith(fontSize: 22, color: p.textPrimary),
        ),
        if (crumbs.isEmpty && sub != null && sub.isNotEmpty)
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
      ],
    );
  }
}

class _BackButton extends StatefulWidget {
  const _BackButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_BackButton> createState() => _BackButtonState();
}

class _BackButtonState extends State<_BackButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: 'Back  (Esc)',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: _hover ? p.primarySoft : p.surfaceVariant,
              shape: BoxShape.circle,
            ),
            // ✨ Arrow slides left on hover.
            child: AnimatedSlide(
              duration: AppMotion.of(context, AppMotion.fast),
              offset: Offset(_hover ? -0.08 : 0, 0),
              child: Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: _hover ? AppColors.primary : p.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pill that opens Search (Ctrl/⌘+K). [dark] = on the dark navbar.
class _SearchLauncher extends StatefulWidget {
  const _SearchLauncher({required this.hint, this.dark = false});
  final String hint;
  final bool dark;

  @override
  State<_SearchLauncher> createState() => _SearchLauncherState();
}

class _SearchLauncherState extends State<_SearchLauncher> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = widget.dark;
    final ink = dark ? Colors.white.withValues(alpha: 0.7) : p.textHint;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => context.push(RouteNames.search),
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: dark
                ? Colors.white.withValues(alpha: _hover ? 0.16 : 0.10)
                : p.surfaceVariant,
            borderRadius: AppRadius.brPill,
            border: Border.all(
              color: _hover && !dark
                  ? AppColors.primary.withValues(alpha: 0.5)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 20, color: ink),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Search events, people...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body.copyWith(color: ink),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.12)
                      : p.surface,
                  borderRadius: AppRadius.brPill,
                ),
                child: Text(
                  widget.hint,
                  style: AppTextStyles.caption.copyWith(
                    color: dark ? Colors.white : p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Avatar → menu: My profile / Settings / Sign out (web + tablet rail).
/// Roles without a Profile tab (Super Admin) open `/me` instead.
class AccountMenu extends StatelessWidget {
  const AccountMenu({
    super.key,
    required this.tabs,
    required this.onTab,
    this.avatarSize = 40,
    this.ringColor,
  });

  final List<RoleTab> tabs;
  final ValueChanged<int> onTab;
  final double avatarSize;

  /// Ring around the avatar (e.g. Profile is the open page).
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final profileIndex = tabs.indexWhere((t) => t.path.endsWith('/profile'));

    return PopupMenuButton<String>(
      tooltip: 'Account',
      offset: const Offset(0, 52),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      onSelected: (value) {
        switch (value) {
          case 'profile':
            profileIndex >= 0
                ? onTab(profileIndex)
                : context.push(RouteNames.me);
          case 'settings':
            context.push(RouteNames.settings);
          case 'signout':
            context.read<AuthProvider>().signOut();
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'profile',
          child: ListTile(
            leading: Icon(Icons.person_outline_rounded),
            title: Text('My profile'),
          ),
        ),
        const PopupMenuItem(
          value: 'settings',
          child: ListTile(
            leading: Icon(Icons.settings_outlined),
            title: Text('Settings'),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'signout',
          child: ListTile(
            leading: Icon(Icons.logout_rounded, color: AppColors.error),
            title: Text('Sign out', style: TextStyle(color: AppColors.error)),
          ),
        ),
      ],
      child: AppAvatar(
        name: user?.name ?? 'Guest',
        imageUrl: user?.photoUrl,
        size: avatarSize,
        borderColor: ringColor,
      ),
    );
  }
}

/// Sun / moon button with a rotate + fade swap.
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key, this.color});

  /// Icon colour (white on the dark navbar).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return IconButton(
      tooltip: dark ? 'Light mode' : 'Dark mode',
      onPressed: () =>
          context.read<ThemeProvider>().toggle(Theme.of(context).brightness),
      icon: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.normal),
        transitionBuilder: (child, a) => RotationTransition(
          turns: Tween<double>(begin: 0.75, end: 1).animate(a),
          child: FadeTransition(opacity: a, child: child),
        ),
        child: Icon(
          dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
          key: ValueKey(dark),
          color: dark
              ? AppColors.gold
              : (color ?? context.palette.textSecondary),
        ),
      ),
    );
  }
}

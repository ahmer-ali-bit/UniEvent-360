import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/enums.dart';
import '../../core/router/role_tabs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/extensions.dart';
import '../../core/widgets/widgets.dart';
import '../notifications/widgets/notification_permission_prompt.dart';
import 'brand_mark.dart';
import 'web_frame.dart';

/// The frame around every role's tabs. One widget, three layouts:
///
/// - Phone  (< 600 px): bottom navigation bar.
/// - Tablet (600–1023): navigation rail on the left.
/// - Web / desktop (≥ 1024 px): [WebFrame] — fixed sidebar + top bar
///   (search, theme toggle, notifications, account menu) and keyboard
///   shortcuts (Ctrl/⌘+K = search, Alt+1…5 = switch tab). Pushed pages use
///   the SAME frame (see PageFrame), so the sidebar never disappears.
/// After sign-in it also asks once for notification permission (M03).
class AdaptiveShell extends StatelessWidget {
  const AdaptiveShell({super.key, required this.shell, required this.role});

  final StatefulNavigationShell shell;
  final UserRole role;

  static const double railBreakpoint = 600;
  static const double sidebarBreakpoint = 1024;

  void _goTab(int index) {
    // Tapping the current tab again returns it to its first page.
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) =>
      NotificationPermissionPrompt(child: _layout(context));

  Widget _layout(BuildContext context) {
    final tabs = RoleTabs.of(role);
    final width = MediaQuery.sizeOf(context).width;

    if (width < railBreakpoint) {
      return Scaffold(
        body: shell,
        bottomNavigationBar: AppBottomNav(
          currentIndex: shell.currentIndex,
          onTap: _goTab,
          items: [
            for (final t in tabs)
              AppNavItem(
                icon: t.icon,
                activeIcon: t.activeIcon,
                label: t.label,
              ),
          ],
        ),
      );
    }

    if (width >= sidebarBreakpoint) {
      final tab = tabs[shell.currentIndex];
      return Scaffold(
        body: WebFrame(
          role: role,
          title: tab.label,
          subtitle: tab.description,
          selectedIndex: shell.currentIndex,
          onTab: _goTab,
          child: shell,
        ),
      );
    }

    return WebShortcuts(
      tabCount: tabs.length,
      onTab: _goTab,
      child: Scaffold(
        body: SafeArea(
          top: false,
          bottom: false,
          child: Row(
            children: [
              _Rail(
                tabs: tabs,
                links: RoleTabs.systemLinksOf(role),
                currentIndex: shell.currentIndex,
                onTap: _goTab,
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: context.palette.border,
              ),
              Expanded(child: shell),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Tablet rail ───────────────────────────

class _Rail extends StatelessWidget {
  const _Rail({
    required this.tabs,
    required this.links,
    required this.currentIndex,
    required this.onTap,
  });

  final List<RoleTab> tabs;
  final List<RoleTab> links;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return NavigationRail(
      selectedIndex: currentIndex,
      onDestinationSelected: (i) {
        if (i != currentIndex) HapticFeedback.selectionClick();
        onTap(i);
      },
      labelType: NavigationRailLabelType.all,
      scrollable: true,
      // Clean style: solid indigo pill behind the active icon.
      indicatorColor: AppColors.primary,
      indicatorShape: const StadiumBorder(),
      selectedIconTheme: const IconThemeData(color: Colors.white),
      unselectedIconTheme: IconThemeData(color: context.palette.textSecondary),
      selectedLabelTextStyle: AppTextStyles.label.copyWith(
        color: AppColors.primary,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: AppTextStyles.label.copyWith(
        color: context.palette.textSecondary,
      ),
      trailingAtBottom: true,
      leading: const Padding(
        padding: EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.lg),
        child: BrandMark(size: 40),
      ),
      trailing: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (links.isNotEmpty) _SystemMenuButton(links: links),
            const ThemeToggleButton(),
            const SizedBox(height: AppSpacing.sm),
            AccountMenu(tabs: tabs, onTab: onTap, avatarSize: 36),
          ],
        ),
      ),
      destinations: [
        for (final t in tabs)
          NavigationRailDestination(
            icon: Icon(t.icon),
            selectedIcon: Icon(t.activeIcon),
            label: Text(t.label),
          ),
      ],
    );
  }
}

/// Tablet rail: one button that opens the "System" links in a menu.
class _SystemMenuButton extends StatelessWidget {
  const _SystemMenuButton({required this.links});

  final List<RoleTab> links;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'System tools',
      icon: Icon(
        Icons.admin_panel_settings_outlined,
        color: context.palette.textSecondary,
      ),
      position: PopupMenuPosition.over,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      onSelected: (path) => context.push(path),
      itemBuilder: (_) => [
        for (final link in links)
          PopupMenuItem(
            value: link.path,
            child: ListTile(leading: Icon(link.icon), title: Text(link.label)),
          ),
      ],
    );
  }
}

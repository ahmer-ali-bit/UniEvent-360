import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/enums.dart';
import '../../core/router/app_page_transitions.dart';
import '../../core/router/role_tabs.dart';
import '../../core/router/route_names.dart';
import '../../core/theme/app_motion.dart';
import '../../providers/auth_provider.dart';
import 'adaptive_shell.dart';
import 'web_frame.dart';

/// Wraps a PUSHED page (Settings, Edit Profile, placeholders, …).
///
/// - Phone / tablet (< 1024 px): returns the page unchanged (full screen,
///   normal mobile transition).
/// - Web (≥ 1024 px, signed in): puts the page inside the same [WebFrame]
///   as the tabs → sidebar stays, top bar shows "Profile › Settings" with
///   a back button (Esc works too), and only the CONTENT animates in.
class PageFrame extends StatefulWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.crumbs = const [],
    this.section,
  });

  final String title;
  final String? subtitle;
  final List<String> crumbs;

  /// Tab to highlight in the sidebar, by the end of its path
  /// (e.g. `'profile'` → /s/profile). Null = none.
  final String? section;
  final Widget child;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AdaptiveShell.sidebarBreakpoint;

  @override
  State<PageFrame> createState() => _PageFrameState();
}

class _PageFrameState extends State<PageFrame> {
  /// The page's app-bar actions, shown in the top bar.
  final _actions = ValueNotifier<List<Widget>?>(null);

  @override
  void dispose() {
    _actions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    final role = context.select<AuthProvider, UserRole?>(
      (a) => a.status == AuthStatus.authenticated ? a.role : null,
    );
    if (!PageFrame.isWide(context) || role == null) return child;

    final tabs = RoleTabs.of(role);
    final s = widget.section;
    final index = s == null
        ? -1
        : tabs.indexWhere((t) => t.path.endsWith('/$s'));
    final route = ModalRoute.of(context);

    void back() {
      final nav = Navigator.of(context);
      if (nav.canPop()) {
        nav.maybePop(); // respects PopScope (unsaved-changes dialogs)
      } else {
        context.go(RouteNames.homeFor(role)); // opened by URL
      }
    }

    return Scaffold(
      body: WebFrame(
        role: role,
        title: widget.title,
        subtitle: widget.subtitle,
        crumbs: widget.crumbs,
        actions: _actions,
        selectedIndex: index < 0 ? null : index,
        onTab: (i) => context.go(tabs[i].path),
        onBack: back,
        headerAnimation: route?.animation,
        child: _ContentEntrance(animation: route?.animation, child: child),
      ),
    );
  }
}

/// ✨ Fades + lifts the page content in (the frame itself stays still).
class _ContentEntrance extends StatelessWidget {
  const _ContentEntrance({required this.animation, required this.child});

  final Animation<double>? animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final a = animation;
    if (a == null || AppMotion.reduced(context)) return child;
    final curved = CurvedAnimation(
      parent: a,
      curve: AppMotion.enter,
      reverseCurve: Curves.easeIn,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.025),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// go_router page for a framed route.
///
/// Web: a plain page with NO route transition (the sidebar + top bar must
/// not slide) — [PageFrame] animates only the content. Phone / tablet:
/// the normal [kind] transition from [AppPageTransitions].
Page<dynamic> framedPage(
  BuildContext context,
  GoRouterState state, {
  required String title,
  required Widget child,
  String? subtitle,
  List<String> crumbs = const [],
  String? section,
  PageTransitionKind kind = PageTransitionKind.sharedAxis,
}) {
  final framed = PageFrame(
    title: title,
    subtitle: subtitle,
    crumbs: crumbs,
    section: section,
    child: child,
  );
  if (PageFrame.isWide(context)) {
    return _WebFramePage(key: state.pageKey, name: state.name, child: framed);
  }
  return switch (kind) {
    PageTransitionKind.sharedAxis => AppPageTransitions.sharedAxis(
      key: state.pageKey,
      name: state.name,
      child: framed,
    ),
    PageTransitionKind.fadeThrough => AppPageTransitions.fadeThrough(
      key: state.pageKey,
      name: state.name,
      child: framed,
    ),
    PageTransitionKind.slideUp => AppPageTransitions.slideUp(
      key: state.pageKey,
      name: state.name,
      child: framed,
    ),
  };
}

class _WebFramePage extends Page<void> {
  const _WebFramePage({super.key, super.name, required this.child});
  final Widget child;

  @override
  Route<void> createRoute(BuildContext context) {
    return PageRouteBuilder<void>(
      settings: this,
      transitionDuration: AppMotion.normal,
      reverseTransitionDuration: AppMotion.fast,
      pageBuilder: (context, _, _) => child,
      transitionsBuilder: (context, animation, secondary, child) => child,
    );
  }
}

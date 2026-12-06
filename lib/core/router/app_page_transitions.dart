import 'package:animations/animations.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_motion.dart';

/// go_router page builders with Material motion (Context Section 14.2).
///
/// - [sharedAxis]: default push (horizontal shared axis).
/// - [fadeThrough]: bottom-nav tab switches / replacing content.
/// - [slideUp]: full-screen modals (filters, scanner result, create flows).
///
/// On iOS, [sharedAxis] uses the native Cupertino transition so the
/// back-swipe gesture keeps working.
abstract final class AppPageTransitions {
  static Page<T> sharedAxis<T>({
    required LocalKey key,
    required Widget child,
    String? name,
    Object? arguments,
  }) {
    return _AdaptiveSharedAxisPage<T>(
      key: key,
      name: name,
      arguments: arguments,
      child: child,
    );
  }

  static CustomTransitionPage<T> fadeThrough<T>({
    required LocalKey key,
    required Widget child,
    String? name,
  }) {
    return CustomTransitionPage<T>(
      key: key,
      name: name,
      child: child,
      transitionDuration: AppMotion.normal,
      reverseTransitionDuration: AppMotion.normal,
      transitionsBuilder: (context, animation, secondary, child) {
        if (AppMotion.reduced(context)) return child;
        return FadeThroughTransition(
          animation: animation,
          secondaryAnimation: secondary,
          child: child,
        );
      },
    );
  }

  static CustomTransitionPage<T> slideUp<T>({
    required LocalKey key,
    required Widget child,
    String? name,
    bool fullscreenDialog = true,
  }) {
    return CustomTransitionPage<T>(
      key: key,
      name: name,
      child: child,
      fullscreenDialog: fullscreenDialog,
      transitionDuration: AppMotion.normal,
      reverseTransitionDuration: AppMotion.normal,
      transitionsBuilder: (context, animation, secondary, child) {
        if (AppMotion.reduced(context)) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: AppMotion.enter,
          reverseCurve: AppMotion.exit,
        );
        return SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(
            opacity: Tween<double>(begin: 0.6, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  /// Convenience for `GoRoute(pageBuilder: AppPageTransitions.builder((c, s) => MyScreen()))`.
  static Page<dynamic> Function(BuildContext, GoRouterState) builder(
    Widget Function(BuildContext context, GoRouterState state) screen, {
    PageTransitionKind kind = PageTransitionKind.sharedAxis,
  }) {
    return (context, state) {
      final child = screen(context, state);
      switch (kind) {
        case PageTransitionKind.sharedAxis:
          return sharedAxis(key: state.pageKey, name: state.name, child: child);
        case PageTransitionKind.fadeThrough:
          return fadeThrough(
            key: state.pageKey,
            name: state.name,
            child: child,
          );
        case PageTransitionKind.slideUp:
          return slideUp(key: state.pageKey, name: state.name, child: child);
      }
    };
  }
}

enum PageTransitionKind { sharedAxis, fadeThrough, slideUp }

/// Uses Cupertino transition on iOS (keeps the edge back-swipe) and the
/// Material shared-axis transition everywhere else.
class _AdaptiveSharedAxisPage<T> extends Page<T> {
  const _AdaptiveSharedAxisPage({
    super.key,
    super.name,
    super.arguments,
    required this.child,
  });
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) {
    final platform = Theme.of(context).platform;
    if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
      return _CupertinoPageRouteSettings<T>(page: this);
    }
    return PageRouteBuilder<T>(
      settings: this,
      transitionDuration: AppMotion.normal,
      reverseTransitionDuration: AppMotion.normal,
      pageBuilder: (context, _, _) => child,
      transitionsBuilder: (context, animation, secondary, child) {
        if (AppMotion.reduced(context)) return child;
        return SharedAxisTransition(
          animation: animation,
          secondaryAnimation: secondary,
          transitionType: SharedAxisTransitionType.horizontal,
          fillColor: Theme.of(context).scaffoldBackgroundColor,
          child: child,
        );
      },
    );
  }
}

/// A Cupertino route bound to a [Page] (so go_router can manage it).
class _CupertinoPageRouteSettings<T> extends PageRoute<T>
    with CupertinoRouteTransitionMixin<T> {
  _CupertinoPageRouteSettings({required _AdaptiveSharedAxisPage<T> page})
    : super(settings: page);

  _AdaptiveSharedAxisPage<T> get _page =>
      settings as _AdaptiveSharedAxisPage<T>;

  @override
  Widget buildContent(BuildContext context) => _page.child;

  @override
  String? get title => null;

  @override
  bool get maintainState => true;

  @override
  String get debugLabel => '${super.debugLabel}(${_page.name})';
}

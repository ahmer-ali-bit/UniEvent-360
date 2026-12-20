import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';
import '../utils/responsive.dart';

/// Standard screen wrapper — solves keyboard overflow + tablet width once.
///
/// * Tap outside a field → keyboard closes.
/// * [scrollable] body (default) so nothing overflows when keyboard opens.
/// * [bottomBar] (e.g. "Continue" button) floats above the keyboard.
/// * Content centred with [maxWidth] on tablets.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.bottomBar,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.scrollable = true,
    this.maxWidth = AppBreakpoints.formMaxWidth,
    this.padding = AppSpacing.pageAll,
    this.backgroundColor,
    this.safeTop = true,
    this.controller,
  });

  final Widget body;
  final PreferredSizeWidget? appBar;

  /// Sticky bottom action area (stays above the keyboard).
  final Widget? bottomBar;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final bool scrollable;
  final double maxWidth;
  final EdgeInsets padding;
  final Color? backgroundColor;
  final bool safeTop;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        appBar: appBar,
        backgroundColor: backgroundColor,
        resizeToAvoidBottomInset: true,
        floatingActionButton: floatingActionButton,
        bottomNavigationBar: bottomNavigationBar,
        body: SafeArea(
          top: appBar == null && safeTop,
          bottom: bottomBar == null && bottomNavigationBar == null,
          child: Column(
            children: [
              Expanded(
                child: KeyboardAwareBody(
                  scrollable: scrollable,
                  maxWidth: maxWidth,
                  padding: padding,
                  controller: controller,
                  child: body,
                ),
              ),
              if (bottomBar != null)
                _BottomBar(maxWidth: maxWidth, child: bottomBar!),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.child, required this.maxWidth});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = context.isKeyboardOpen;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        bottom: !keyboardOpen,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.sm,
                AppSpacing.page,
                AppSpacing.md,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Scroll + centre + max-width body. Use directly inside custom Scaffolds / sheets.
class KeyboardAwareBody extends StatelessWidget {
  const KeyboardAwareBody({
    super.key,
    required this.child,
    this.scrollable = true,
    this.maxWidth = AppBreakpoints.formMaxWidth,
    this.padding = AppSpacing.pageAll,
    this.controller,
  });

  final Widget child;
  final bool scrollable;
  final double maxWidth;
  final EdgeInsets padding;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final constrained = Center(
      heightFactor: scrollable ? 1 : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
    if (!scrollable) return constrained;
    return SingleChildScrollView(
      controller: controller,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      child: Align(alignment: Alignment.topCenter, child: constrained),
    );
  }
}

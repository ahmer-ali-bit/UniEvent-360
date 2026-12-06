import 'package:flutter/widgets.dart';

/// Marks "this page is shown INSIDE the web frame" (sidebar + top bar).
///
/// The frame's top bar already shows the page title and a back button, so
/// widgets like [AppAppBar] check [WebFrameScope.active] and hide their
/// mobile-style bar. Only present on wide screens (≥ 1024 px).
///
/// [actions]: on pushed pages the page's app-bar actions (e.g. "Save")
/// are moved into the top bar through this slot.
class WebFrameScope extends InheritedWidget {
  const WebFrameScope({super.key, required super.child, this.actions});

  /// Slot for app-bar actions shown in the top bar (null = no slot).
  final ValueNotifier<List<Widget>?>? actions;

  static WebFrameScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WebFrameScope>();

  /// True when the calling widget sits inside the web frame.
  static bool active(BuildContext context) => maybeOf(context) != null;

  @override
  bool updateShouldNotify(WebFrameScope oldWidget) =>
      oldWidget.actions != actions;
}

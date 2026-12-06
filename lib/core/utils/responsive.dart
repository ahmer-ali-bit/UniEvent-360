import 'package:flutter/widgets.dart';

/// Breakpoints (Context Section 14.3).
abstract final class AppBreakpoints {
  static const double medium = 600;
  static const double expanded = 840;

  /// Max width of form-like pages on tablets.
  static const double formMaxWidth = 600;

  /// Max width of dashboards / grids on tablets.
  static const double contentMaxWidth = 900;
}

enum ScreenSize { compact, medium, expanded }

extension ResponsiveContext on BuildContext {
  Size get screenSize => MediaQuery.sizeOf(this);
  double get screenWidth => MediaQuery.sizeOf(this).width;
  double get screenHeight => MediaQuery.sizeOf(this).height;
  EdgeInsets get viewInsets => MediaQuery.viewInsetsOf(this);
  EdgeInsets get viewPadding => MediaQuery.viewPaddingOf(this);
  bool get isKeyboardOpen => MediaQuery.viewInsetsOf(this).bottom > 0;

  ScreenSize get screenClass {
    final w = screenWidth;
    if (w >= AppBreakpoints.expanded) return ScreenSize.expanded;
    if (w >= AppBreakpoints.medium) return ScreenSize.medium;
    return ScreenSize.compact;
  }

  bool get isCompact => screenClass == ScreenSize.compact;
  bool get isMedium => screenClass == ScreenSize.medium;
  bool get isExpanded => screenClass == ScreenSize.expanded;

  /// Picks a value by screen class; falls back to the next smaller one.
  T responsive<T>({required T compact, T? medium, T? expanded}) {
    switch (screenClass) {
      case ScreenSize.expanded:
        return expanded ?? medium ?? compact;
      case ScreenSize.medium:
        return medium ?? compact;
      case ScreenSize.compact:
        return compact;
    }
  }

  /// Grid columns: 2 → 3 → 4.
  int get gridColumns => responsive(compact: 2, medium: 3, expanded: 4);
}

import 'package:flutter/widgets.dart';

/// Motion tokens (Context Section 14.2). Never hard-code durations in features.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 300);
  static const Duration slow = Duration(milliseconds: 500);

  /// Delay between items of a staggered list.
  static const Duration stagger = Duration(milliseconds: 50);

  /// Only the first N items of a list are staggered.
  static const int maxStaggerItems = 10;

  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;
  static const Curve bounce = Curves.elasticOut;

  /// True when the user enabled "reduce motion" in OS accessibility settings.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Returns [d] or [Duration.zero] when reduce-motion is on.
  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;
}

import 'package:flutter/widgets.dart';

/// Spacing scale: 4, 8, 12, 16, 20, 24, 32, 40.
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 40;

  /// Default horizontal page padding.
  static const double page = 16;
  static const EdgeInsets pagePadding = EdgeInsets.symmetric(horizontal: page);
  static const EdgeInsets pageAll = EdgeInsets.all(page);
  static const EdgeInsets card = EdgeInsets.all(lg);

  // Vertical gaps
  static const SizedBox v4 = SizedBox(height: xs);
  static const SizedBox v8 = SizedBox(height: sm);
  static const SizedBox v12 = SizedBox(height: md);
  static const SizedBox v16 = SizedBox(height: lg);
  static const SizedBox v20 = SizedBox(height: xl);
  static const SizedBox v24 = SizedBox(height: xxl);
  static const SizedBox v32 = SizedBox(height: xxxl);
  static const SizedBox v40 = SizedBox(height: huge);

  // Horizontal gaps
  static const SizedBox h4 = SizedBox(width: xs);
  static const SizedBox h8 = SizedBox(width: sm);
  static const SizedBox h12 = SizedBox(width: md);
  static const SizedBox h16 = SizedBox(width: lg);
  static const SizedBox h24 = SizedBox(width: xxl);
}

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../widgets/app_toast.dart';

extension ThemeContext on BuildContext {
  ThemeData get theme => Theme.of(this);
  TextTheme get textTheme => Theme.of(this).textTheme;
  ColorScheme get colors => Theme.of(this).colorScheme;

  /// Mode-aware colour tokens (background, surface, text…).
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;

  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  void showToast(String message, {ToastType type = ToastType.info}) =>
      AppToast.show(this, message, type: type);

  /// Hides the keyboard.
  void unfocus() => FocusScope.of(this).unfocus();
}

extension StringX on String {
  /// `ahmer ali` → `Ahmer ali`
  String get capitalize =>
      isEmpty ? this : '${this[0].toUpperCase()}${substring(1)}';

  /// `ahmer ali khan` → `Ahmer Ali Khan`
  String get titleCase => split(
    RegExp(r'\s+'),
  ).where((w) => w.isNotEmpty).map((w) => w.toLowerCase().capitalize).join(' ');

  /// `Ahmer Ali` → `AA`, `ahmer` → `A`, `` → `?`
  String get initials {
    final parts = trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  String? get nullIfEmpty => trim().isEmpty ? null : this;
}

extension NullableStringX on String? {
  bool get isNullOrEmpty => this == null || this!.trim().isEmpty;
}

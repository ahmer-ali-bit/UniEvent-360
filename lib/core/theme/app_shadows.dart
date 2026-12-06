import 'package:material_ui/material_ui.dart';

/// Soft indigo-tinted shadows (clean style). In dark mode borders do the work.
abstract final class AppShadows {
  static List<BoxShadow> card(Brightness b) => b == Brightness.dark
      ? const []
      : const [
          BoxShadow(
            color: Color(0x0F1E1B4B),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ];

  static List<BoxShadow> elevated(Brightness b) => b == Brightness.dark
      ? const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x1F1E1B4B),
            blurRadius: 32,
            offset: Offset(0, 14),
          ),
        ];

  /// Coloured glow under primary buttons / FABs.
  static final List<BoxShadow> primaryGlow = [
    BoxShadow(
      color: const Color(0xFF4F46E5).withValues(alpha: 0.30),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];
}

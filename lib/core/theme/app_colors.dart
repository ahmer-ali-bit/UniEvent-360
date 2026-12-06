import 'package:material_ui/material_ui.dart';

/// Brand + semantic colour tokens (Context Section 6).
///
/// Mode-independent colours are `static const`. Colours that change between
/// light and dark mode live in [AppPalette] (a [ThemeExtension]) and are read
/// with `context.palette` (see `extensions.dart`).
abstract final class AppColors {
  // Brand
  static const Color primary = Color(0xFF4F46E5);
  static const Color primaryDark = Color(0xFF4338CA);
  static const Color primaryLight = Color(0xFFEEF2FF);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color accent = Color(0xFFF97316); // orange highlights
  static const Color accentLight = Color(0xFFFFEDD5);

  // Semantic
  static const Color success = Color(0xFF16A34A);
  static const Color successLight = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color error = Color(0xFFDC2626);
  static const Color errorLight = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF2563EB);
  static const Color infoLight = Color(0xFFDBEAFE);

  // Light surfaces
  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFF3F4F8);
  static const Color lightBorder = Color(0xFFEBEDF3);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF64748B);
  static const Color lightTextHint = Color(0xFFA1A7B8);

  // Dark surfaces
  static const Color darkBackground = Color(0xFF0B1020);
  static const Color darkSurface = Color(0xFF111827);
  static const Color darkSurfaceVariant = Color(0xFF1F2937);
  static const Color darkBorder = Color(0xFF374151);
  static const Color darkTextPrimary = Color(0xFFF9FAFB);
  static const Color darkTextSecondary = Color(0xFF9CA3AF);
  static const Color darkTextHint = Color(0xFF6B7280);

  // Role accents (badges only)
  static const Color roleStudent = Color(0xFF4F46E5);
  static const Color roleVolunteer = Color(0xFFF97316);
  static const Color roleOrganizer = Color(0xFF0EA5E9);
  static const Color roleAdmin = Color(0xFFDC2626);
  static const Color roleSuperAdmin = Color(0xFF7C3AED);

  // Misc
  static const Color gold = Color(0xFFF59E0B); // rating stars
  static const Color scrim = Color(0x99000000);

  /// Gradient used on banners / splash / hero headers.
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF4F46E5), Color(0xFF6D28D9)],
  );

  /// Dark overlay on event images so white text stays readable.
  static const LinearGradient imageOverlay = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00000000), Color(0x22000000), Color(0xCC000000)],
    stops: [0.0, 0.45, 1.0],
  );

  /// Palette of chart series colours (fl_chart wrappers).
  static const List<Color> chartSeries = [
    primary,
    accent,
    Color(0xFF0EA5E9),
    success,
    Color(0xFF7C3AED),
    warning,
    error,
  ];
}

/// Mode-dependent colours. Access with `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textHint,
    required this.primarySoft,
    required this.accentSoft,
    required this.successSoft,
    required this.warningSoft,
    required this.errorSoft,
    required this.infoSoft,
    required this.shimmerBase,
    required this.shimmerHighlight,
  });

  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textHint;

  /// Soft tinted backgrounds for chips / badges / banners.
  final Color primarySoft;
  final Color accentSoft;
  final Color successSoft;
  final Color warningSoft;
  final Color errorSoft;
  final Color infoSoft;

  final Color shimmerBase;
  final Color shimmerHighlight;

  /// Fill for locked / disabled inputs (a bit darker than [surfaceVariant]).
  Color get fieldLocked => Color.lerp(surfaceVariant, border, 0.85)!;

  static const AppPalette light = AppPalette(
    background: AppColors.lightBackground,
    surface: AppColors.lightSurface,
    surfaceVariant: AppColors.lightSurfaceVariant,
    border: AppColors.lightBorder,
    textPrimary: AppColors.lightTextPrimary,
    textSecondary: AppColors.lightTextSecondary,
    textHint: AppColors.lightTextHint,
    primarySoft: AppColors.primaryLight,
    accentSoft: AppColors.accentLight,
    successSoft: AppColors.successLight,
    warningSoft: AppColors.warningLight,
    errorSoft: AppColors.errorLight,
    infoSoft: AppColors.infoLight,
    shimmerBase: Color(0xFFECEEF4),
    shimmerHighlight: Color(0xFFF8F9FC),
  );

  static const AppPalette dark = AppPalette(
    background: AppColors.darkBackground,
    surface: AppColors.darkSurface,
    surfaceVariant: AppColors.darkSurfaceVariant,
    border: AppColors.darkBorder,
    textPrimary: AppColors.darkTextPrimary,
    textSecondary: AppColors.darkTextSecondary,
    textHint: AppColors.darkTextHint,
    primarySoft: Color(0xFF1E1B4B),
    accentSoft: Color(0xFF431407),
    successSoft: Color(0xFF052E16),
    warningSoft: Color(0xFF451A03),
    errorSoft: Color(0xFF450A0A),
    infoSoft: Color(0xFF172554),
    shimmerBase: Color(0xFF1F2937),
    shimmerHighlight: Color(0xFF374151),
  );

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textHint,
    Color? primarySoft,
    Color? accentSoft,
    Color? successSoft,
    Color? warningSoft,
    Color? errorSoft,
    Color? infoSoft,
    Color? shimmerBase,
    Color? shimmerHighlight,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textHint: textHint ?? this.textHint,
      primarySoft: primarySoft ?? this.primarySoft,
      accentSoft: accentSoft ?? this.accentSoft,
      successSoft: successSoft ?? this.successSoft,
      warningSoft: warningSoft ?? this.warningSoft,
      errorSoft: errorSoft ?? this.errorSoft,
      infoSoft: infoSoft ?? this.infoSoft,
      shimmerBase: shimmerBase ?? this.shimmerBase,
      shimmerHighlight: shimmerHighlight ?? this.shimmerHighlight,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textHint: Color.lerp(textHint, other.textHint, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      errorSoft: Color.lerp(errorSoft, other.errorSoft, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      shimmerBase: Color.lerp(shimmerBase, other.shimmerBase, t)!,
      shimmerHighlight: Color.lerp(
        shimmerHighlight,
        other.shimmerHighlight,
        t,
      )!,
    );
  }
}

import '../constants/departments.dart';

/// Parsed parts of an IUB roll number like `S23BINFT1M01017`.
class RollNumberInfo {
  const RollNumberInfo({
    required this.normalized,
    required this.sessionCode,
    required this.year,
    required this.programCode,
    required this.sectionDigit,
    required this.shiftCode,
    required this.serial,
    this.program,
  });

  /// Upper-case roll number without spaces/dashes (used as the uniqueness key).
  final String normalized;

  /// `S` = Spring, `F` = Fall.
  final String sessionCode;

  /// Full admission year, e.g. 2023.
  final int year;
  final String programCode;
  final String sectionDigit;

  /// `M` = Morning, `E` = Evening.
  final String shiftCode;
  final String serial;

  /// Known program (null when the code isn't in [IubDirectory.programs]).
  final Program? program;

  String get session => sessionCode == 'S' ? 'Spring' : 'Fall';
  String get shift => shiftCode == 'M' ? 'Morning' : 'Evening';
  String get sessionLabel => '$session $year';
  bool get isKnownProgram => program != null;
}

abstract final class RollNumberParser {
  /// IUB student emails are `<rollnumber>@iub.edu.pk`, e.g.
  /// `s23binft1m01017@iub.edu.pk`. The roll number is NEVER typed
  /// separately — it is always read from the email.
  static const String iubDomain = 'iub.edu.pk';

  /// Session · 2-digit year · program letters · digit · shift · 5-digit serial.
  static final RegExp _pattern = RegExp(
    r'^([SF])(\d{2})([A-Z]{2,6})(\d)([ME])(\d{5})$',
  );

  /// Upper-cases and removes spaces / dashes / slashes.
  static String normalize(String input) =>
      input.toUpperCase().replaceAll(RegExp(r'[\s\-/]'), '');

  /// Returns null when the format is invalid.
  static RollNumberInfo? parse(String input) {
    final value = normalize(input);
    final m = _pattern.firstMatch(value);
    if (m == null) return null;
    final code = m.group(3)!;
    return RollNumberInfo(
      normalized: value,
      sessionCode: m.group(1)!,
      year: 2000 + int.parse(m.group(2)!),
      programCode: code,
      sectionDigit: m.group(4)!,
      shiftCode: m.group(5)!,
      serial: m.group(6)!,
      program: IubDirectory.program(code),
    );
  }

  static bool isValid(String input) => parse(input) != null;

  /// True for any `...@iub.edu.pk` address (case-insensitive).
  static bool isIubEmail(String email) =>
      email.trim().toLowerCase().endsWith('@$iubDomain');

  /// Roll number hidden in an IUB email (the part before `@iub.edu.pk`).
  /// `S23BINFT1M01017@iub.edu.pk` → info for `S23BINFT1M01017`.
  /// Null for non-IUB emails or when the part before @ is not a roll number.
  static RollNumberInfo? fromEmail(String email) {
    final e = email.trim().toLowerCase();
    if (!isIubEmail(e)) return null;
    final local = e.substring(0, e.length - iubDomain.length - 1);
    // Strict: letters + digits only (Firestore rules check the same thing).
    if (!RegExp(r'^[a-z0-9]+$').hasMatch(local)) return null;
    return parse(local);
  }
}

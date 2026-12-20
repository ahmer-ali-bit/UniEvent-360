import '../../../core/utils/roll_number_parser.dart';
import '../../../core/utils/validators.dart';

/// Validators used only by the auth forms (login, register, complete
/// profile). Each returns `null` when valid, otherwise a friendly message.
abstract final class AuthValidators {
  static final RegExp _name = RegExp(r"^[A-Za-z][A-Za-z .'\-]*$");

  /// The 10 digits typed after the fixed "+92" prefix, e.g. `3001234567`.
  static final RegExp _mobile10 = RegExp(r'^3\d{9}$');

  /// Full name: 3–50 characters, letters / spaces / . ' - only.
  static String? fullName(String? value) {
    final v = (value ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (v.isEmpty) return 'Full name is required';
    if (v.length < 3) return 'Name must be at least 3 characters';
    if (v.length > 50) return 'Name must be at most 50 characters';
    if (!_name.hasMatch(v)) return 'Use letters and spaces only';
    return null;
  }

  /// Pakistani mobile typed after "+92": `3XXXXXXXXX` (10 digits).
  /// A leading 0 (`03...`) is accepted too and removed by [mobileDigits].
  static String? mobile(String? value) {
    final v = mobileDigits(value ?? '');
    if (v.isEmpty) return 'Phone number is required';
    if (!_mobile10.hasMatch(v)) return 'Enter 10 digits, e.g. 3001234567';
    return null;
  }

  /// Keeps digits only and drops a leading 0 or 92 the user may type.
  static String mobileDigits(String value) {
    var d = value.replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('92') && d.length == 12) d = d.substring(2);
    if (d.startsWith('0') && d.length == 11) d = d.substring(1);
    return d;
  }

  /// `3001234567` → `+923001234567` (the format saved in Firestore).
  static String toE164(String value) => '+92${mobileDigits(value)}';

  /// IUB roll number, e.g. `S23BINFT1M01017`. The program code must be known
  /// so the department can be detected.
  static String? rollNumber(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Roll number is required';
    final info = RollNumberParser.parse(v);
    if (info == null) return 'Invalid format. Example: S23BINFT1M01017';
    if (!info.isKnownProgram) {
      return 'Unknown program code "${info.programCode}". Please check your roll number.';
    }
    return null;
  }

  /// Sign-up email: ONLY IUB student emails (`<rollnumber>@iub.edu.pk`).
  /// The roll number + department are read from it, so the part before
  /// the @ must be a real roll number with a known program code.
  static String? universityEmail(String? value) {
    final base = Validators.email(value);
    if (base != null) return base;
    final v = value!.trim().toLowerCase();
    if (!RollNumberParser.isIubEmail(v)) {
      return 'Only IUB university emails can sign up';
    }
    final info = RollNumberParser.fromEmail(v);
    if (info == null) {
      return 'Use your student email, e.g. s23binft1m01017@iub.edu.pk';
    }
    if (!info.isKnownProgram) {
      return 'Unknown program code "${info.programCode}" in your email.';
    }
    return null;
  }

  /// Login only checks that something was typed (the server decides).
  static String? loginPassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    return null;
  }
}

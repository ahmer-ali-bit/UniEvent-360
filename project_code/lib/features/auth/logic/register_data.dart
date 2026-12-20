import '../../../core/utils/roll_number_parser.dart';
import 'auth_validators.dart';

/// Everything the Register / Complete-profile forms collect.
/// Built from raw form text with [RegisterData.fromForm], which cleans
/// every value (trim, lower-case email, +92 phone).
///
/// Only IUB university emails can sign up. The roll number is NOT typed by
/// the user: it is read from the email
/// (`s23binft1m01017@iub.edu.pk` → `S23BINFT1M01017`).
class RegisterData {
  const RegisterData({
    required this.name,
    required this.email,
    required this.phone,
    this.password = '',
    this.photoUrl,
  });

  factory RegisterData.fromForm({
    required String name,
    required String email,
    required String phoneDigits,
    String password = '',
    String? photoUrl,
  }) {
    return RegisterData(
      name: name.trim().replaceAll(RegExp(r'\s+'), ' '),
      email: email.trim().toLowerCase(),
      phone: AuthValidators.toE164(phoneDigits),
      password: password,
      photoUrl: photoUrl,
    );
  }

  final String name;

  /// Always lower-case.
  final String email;

  /// `+923XXXXXXXXX`
  final String phone;

  /// Empty on the Complete-profile screen (account already exists).
  final String password;
  final String? photoUrl;

  /// Parsed roll number from the email (null if the email is not valid).
  RollNumberInfo? get rollInfo => RollNumberParser.fromEmail(email);

  /// Upper-case roll number (e.g. `S23BINFT1M01017`).
  String? get rollNumber => rollInfo?.normalized;

  /// IUB student = email is `<valid roll number>@iub.edu.pk`.
  bool get isIubStudent => rollNumber != null;

  /// First validation error, or null when everything is fine.
  /// The UI validates field-by-field too; this is the last safety net
  /// before anything is written.
  String? validate({bool requirePassword = true}) {
    final nameError = AuthValidators.fullName(name);
    if (nameError != null) return nameError;
    final emailError = AuthValidators.universityEmail(email);
    if (emailError != null) return emailError;
    final phoneError = AuthValidators.mobile(phone);
    if (phoneError != null) return phoneError;
    if (requirePassword && password.length < 8) {
      return 'Password must be at least 8 characters';
    }
    return null;
  }
}

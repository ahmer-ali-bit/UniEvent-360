/// Form validators. Each returns `null` when valid, otherwise a friendly message.
///
/// Usage: `validator: Validators.email` or compose with [Validators.combine].
abstract final class Validators {
  static final RegExp _email = RegExp(
    r'^[\w.+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$',
  );
  static final RegExp _phoneLocal = RegExp(r'^03\d{9}$');
  static final RegExp _phoneIntl = RegExp(r'^\+923\d{9}$');
  static final RegExp _upper = RegExp(r'[A-Z]');
  static final RegExp _lower = RegExp(r'[a-z]');
  static final RegExp _digit = RegExp(r'\d');
  static final RegExp _special = RegExp(
    r'''[!@#$%^&*(),.?":{}|<>_\-+=~`\[\]\\/;']''',
  );

  /// Runs validators in order and returns the first error.
  static String? Function(String?) combine(
    List<String? Function(String?)> validators,
  ) {
    return (value) {
      for (final v in validators) {
        final r = v(value);
        if (r != null) return r;
      }
      return null;
    };
  }

  static String? required(String? value, {String field = 'This field'}) {
    if (value == null || value.trim().isEmpty) return '$field is required';
    return null;
  }

  static String? Function(String?) requiredField(String field) =>
      (v) => required(v, field: field);

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Email is required';
    if (!_email.hasMatch(v)) return 'Enter a valid email address';
    return null;
  }

  /// 8+ chars with upper, lower, digit and special character.
  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Password is required';
    if (v.length < 8) return 'Password must be at least 8 characters';
    if (!_upper.hasMatch(v)) return 'Add at least 1 uppercase letter';
    if (!_lower.hasMatch(v)) return 'Add at least 1 lowercase letter';
    if (!_digit.hasMatch(v)) return 'Add at least 1 number';
    if (!_special.hasMatch(v)) return 'Add at least 1 special character';
    return null;
  }

  static String? Function(String?) confirmPassword(String Function() original) {
    return (value) {
      if (value == null || value.isEmpty) return 'Please confirm your password';
      if (value != original()) return 'Passwords do not match';
      return null;
    };
  }

  /// Pakistani mobile: `03XXXXXXXXX` or `+923XXXXXXXXX` (spaces/dashes ignored).
  static String? phone(String? value) {
    final v = (value ?? '').replaceAll(RegExp(r'[\s\-]'), '');
    if (v.isEmpty) return 'Phone number is required';
    if (!_phoneLocal.hasMatch(v) && !_phoneIntl.hasMatch(v)) {
      return 'Enter a valid number (03XXXXXXXXX)';
    }
    return null;
  }

  /// Same as [phone] but allows empty.
  static String? optionalPhone(String? value) =>
      (value == null || value.trim().isEmpty) ? null : phone(value);

  static String? Function(String?) minLength(
    int min, {
    String field = 'This field',
  }) {
    return (value) {
      final v = value?.trim() ?? '';
      if (v.length < min) return '$field must be at least $min characters';
      return null;
    };
  }

  static String? Function(String?) maxLength(
    int max, {
    String field = 'This field',
  }) {
    return (value) {
      final v = value?.trim() ?? '';
      if (v.length > max) return '$field must be at most $max characters';
      return null;
    };
  }

  static String? positiveInt(String? value, {String field = 'Value'}) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return '$field is required';
    final n = int.tryParse(v);
    if (n == null) return '$field must be a whole number';
    if (n <= 0) return '$field must be greater than 0';
    return null;
  }

  /// Price in rupees: 0 allowed (free), max 2 decimals, max 1,000,000.
  static String? price(String? value) {
    final v = (value ?? '').trim().replaceAll(',', '');
    if (v.isEmpty) return 'Price is required';
    final n = num.tryParse(v);
    if (n == null) return 'Enter a valid amount';
    if (n < 0) return 'Price cannot be negative';
    if (n > 1000000) return 'Price is too high';
    if (v.contains('.') && v.split('.').last.length > 2) {
      return 'Max 2 decimal places';
    }
    return null;
  }

  /// Normalises a Pakistani phone number to `+923XXXXXXXXX`.
  static String normalizePhone(String value) {
    final v = value.replaceAll(RegExp(r'[\s\-]'), '');
    if (_phoneLocal.hasMatch(v)) return '+92${v.substring(1)}';
    return v;
  }
}

/// Password rule checks shared by [PasswordStrengthMeter] and the checklist.
enum PasswordRule {
  minLength('At least 8 characters'),
  upper('At least 1 uppercase letter'),
  lower('At least 1 lowercase letter'),
  digit('At least 1 number'),
  special('At least 1 special character');

  const PasswordRule(this.label);
  final String label;

  bool check(String p) {
    switch (this) {
      case PasswordRule.minLength:
        return p.length >= 8;
      case PasswordRule.upper:
        return Validators._upper.hasMatch(p);
      case PasswordRule.lower:
        return Validators._lower.hasMatch(p);
      case PasswordRule.digit:
        return Validators._digit.hasMatch(p);
      case PasswordRule.special:
        return Validators._special.hasMatch(p);
    }
  }
}

enum PasswordStrength {
  empty('', 0),
  weak('Weak', 1),
  fair('Fair', 2),
  good('Good', 3),
  strong('Strong', 4);

  const PasswordStrength(this.label, this.segments);
  final String label;
  final int segments;

  static PasswordStrength of(String password) {
    if (password.isEmpty) return PasswordStrength.empty;
    final passed = PasswordRule.values.where((r) => r.check(password)).length;
    if (passed <= 2) return PasswordStrength.weak;
    if (passed == 3) return PasswordStrength.fair;
    if (passed == 4) return PasswordStrength.good;
    return PasswordStrength.strong;
  }
}

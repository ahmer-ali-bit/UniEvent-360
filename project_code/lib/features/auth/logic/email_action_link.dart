/// The two email steps the app can finish itself.
enum EmailActionMode { verifyEmail, resetPassword }

/// A Firebase email link (verify email / reset password) pasted by the user.
///
/// Firebase sometimes sends these links with an empty `apiKey`, so its own
/// web page fails ("The selected page mode is invalid"). The app only needs
/// `mode` + `oobCode` from the link and finishes the step with the Firebase
/// SDK, which already knows the key.
class EmailActionLink {
  const EmailActionLink({required this.mode, required this.code});

  final EmailActionMode mode;
  final String code;

  static final _url = RegExp(r'https?://\S+');

  /// Params that may wrap the real link (Gmail redirect, app links).
  static const _wrappers = ['q', 'url', 'link', 'continueUrl', 'deep_link_id'];

  /// Finds the link anywhere in [input] (a copied link, or the whole email
  /// text). Null when there is no usable link.
  static EmailActionLink? tryParse(String input) {
    final text = input.replaceAll('&amp;', '&');
    for (final m in _url.allMatches(text)) {
      final found = _fromUri(Uri.tryParse(m.group(0)!), 0);
      if (found != null) return found;
    }
    return null;
  }

  static EmailActionLink? _fromUri(Uri? uri, int depth) {
    if (uri == null || depth > 3) return null;
    final q = uri.queryParameters;
    final code = q['oobCode']?.trim() ?? '';
    final mode = switch (q['mode']) {
      'verifyEmail' => EmailActionMode.verifyEmail,
      'resetPassword' => EmailActionMode.resetPassword,
      _ => null,
    };
    if (code.isNotEmpty && mode != null) {
      return EmailActionLink(mode: mode, code: code);
    }
    for (final key in _wrappers) {
      final inner = q[key];
      if (inner == null || !inner.startsWith('http')) continue;
      final found = _fromUri(Uri.tryParse(inner), depth + 1);
      if (found != null) return found;
    }
    return null;
  }

  /// Form validator: the pasted text must hold a [want] link.
  static String? validate(String? input, EmailActionMode want) {
    if ((input ?? '').trim().isEmpty) return 'Paste the link from the email';
    final link = tryParse(input!);
    if (link == null) return "This isn't the link from our email";
    if (link.mode != want) {
      return want == EmailActionMode.verifyEmail
          ? 'This is a password reset link, not a verification link'
          : 'This is a verification link, not a password reset link';
    }
    return null;
  }
}

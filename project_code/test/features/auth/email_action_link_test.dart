import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/features/auth/logic/email_action_link.dart';

void main() {
  const verify =
      'https://unievent360-ahmer.firebaseapp.com/__/auth/action'
      '?mode=verifyEmail&oobCode=ABC123&apiKey=&lang=en';
  const reset =
      'https://unievent360-ahmer.firebaseapp.com/__/auth/action'
      '?mode=resetPassword&oobCode=XYZ789&apiKey=&lang=en';

  group('EmailActionLink.tryParse', () {
    test('reads mode + code even with an empty apiKey', () {
      final v = EmailActionLink.tryParse(verify)!;
      expect(v.mode, EmailActionMode.verifyEmail);
      expect(v.code, 'ABC123');
      final r = EmailActionLink.tryParse(reset)!;
      expect(r.mode, EmailActionMode.resetPassword);
      expect(r.code, 'XYZ789');
    });

    test('finds the link inside the whole copied email text', () {
      final link = EmailActionLink.tryParse(
        'Hello,\nFollow this link to verify your email address.\n'
        '$verify\nThanks,\nYour team',
      );
      expect(link?.code, 'ABC123');
    });

    test('handles &amp; from copied HTML and spaces around it', () {
      final link = EmailActionLink.tryParse(
        '  ${verify.replaceAll('&', '&amp;')}  ',
      );
      expect(link?.mode, EmailActionMode.verifyEmail);
      expect(link?.code, 'ABC123');
    });

    test('unwraps a Gmail redirect and a forwarded ?link=', () {
      final gmail = Uri.https('www.google.com', '/url', {
        'q': reset,
        'source': 'gmail',
      }).toString();
      expect(EmailActionLink.tryParse(gmail)?.code, 'XYZ789');
      final forwarded = Uri.https('unievent360-ahmer.web.app', '/auth/action', {
        'link': verify,
      }).toString();
      expect(EmailActionLink.tryParse(forwarded)?.code, 'ABC123');
    });

    test('reads the real Firebase /__/auth/links email link', () {
      final link = EmailActionLink.tryParse(
        'https://unievent360-ahmer.firebaseapp.com/__/auth/links'
        '?link=https://unievent360-ahmer.firebaseapp.com/__/auth/action'
        '?apiKey%26mode%3DresetPassword%26oobCode%3DQW12%26continueUrl'
        '%3Dhttps://unievent360-ahmer.web.app/auth/action%26lang%3Den',
      );
      expect(link?.mode, EmailActionMode.resetPassword);
      expect(link?.code, 'QW12');
    });

    test('our own page link works too', () {
      final link = EmailActionLink.tryParse(
        'https://unievent360-ahmer.web.app/auth/action'
        '?mode=resetPassword&oobCode=Q1&apiKey=k',
      );
      expect(link?.mode, EmailActionMode.resetPassword);
    });

    test('null for text without a usable link', () {
      expect(EmailActionLink.tryParse(''), isNull);
      expect(EmailActionLink.tryParse('hello there'), isNull);
      expect(EmailActionLink.tryParse('https://google.com'), isNull);
      expect(
        EmailActionLink.tryParse(
          'https://x.firebaseapp.com/__/auth/action?mode=verifyEmail',
        ),
        isNull,
      );
      expect(
        EmailActionLink.tryParse(
          'https://x.firebaseapp.com/__/auth/action?mode=signIn&oobCode=A',
        ),
        isNull,
      );
    });
  });

  group('EmailActionLink.validate', () {
    test('empty / not ours / wrong kind / ok', () {
      const want = EmailActionMode.verifyEmail;
      expect(
        EmailActionLink.validate('', want),
        'Paste the link from the email',
      );
      expect(
        EmailActionLink.validate(null, want),
        'Paste the link from the email',
      );
      expect(
        EmailActionLink.validate('https://google.com', want),
        "This isn't the link from our email",
      );
      expect(
        EmailActionLink.validate(reset, want),
        'This is a password reset link, not a verification link',
      );
      expect(
        EmailActionLink.validate(verify, EmailActionMode.resetPassword),
        'This is a verification link, not a password reset link',
      );
      expect(EmailActionLink.validate(verify, want), isNull);
      expect(
        EmailActionLink.validate(reset, EmailActionMode.resetPassword),
        isNull,
      );
    });
  });
}

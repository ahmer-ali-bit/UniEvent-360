import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/utils/roll_number_parser.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/features/auth/logic/auth_status_resolver.dart';
import 'package:unievent_360/features/auth/logic/auth_validators.dart';
import 'package:unievent_360/features/auth/logic/login_attempt_limiter.dart';
import 'package:unievent_360/features/auth/logic/register_data.dart';
import 'package:unievent_360/providers/auth_provider.dart';

AuthUserInfo _user({bool verified = true, bool password = true}) =>
    AuthUserInfo(
      uid: 'u1',
      email: 'ahmer@iub.edu.pk',
      emailVerified: verified,
      isPasswordAccount: password,
    );

void main() {
  group('AuthValidators', () {
    test('fullName', () {
      expect(AuthValidators.fullName(''), isNotNull);
      expect(AuthValidators.fullName('Al'), isNotNull);
      expect(AuthValidators.fullName('Ahmer 123'), isNotNull);
      expect(AuthValidators.fullName('  Ahmer   Ali  '), isNull);
      expect(AuthValidators.fullName("Muhammad O'Neil-Khan"), isNull);
    });

    test('mobile accepts 3XXXXXXXXX and 03XXXXXXXXX', () {
      expect(AuthValidators.mobile('3001234567'), isNull);
      expect(AuthValidators.mobile('03001234567'), isNull);
      expect(AuthValidators.mobile('+923001234567'), isNull);
      expect(AuthValidators.mobile('2001234567'), isNotNull);
      expect(AuthValidators.mobile('300123'), isNotNull);
      expect(AuthValidators.mobile(''), isNotNull);
      expect(AuthValidators.toE164('03001234567'), '+923001234567');
    });

    test('rollNumber needs a known program', () {
      expect(AuthValidators.rollNumber('S23BINFT1M01017'), isNull);
      expect(AuthValidators.rollNumber('s23binft1m01017'), isNull);
      expect(AuthValidators.rollNumber('S23ZZZZ1M01017'), contains('Unknown'));
      expect(AuthValidators.rollNumber('hello'), contains('Invalid'));
      expect(AuthValidators.rollNumber(''), isNotNull);
    });
  });

  group('roll number from email', () {
    test('IUB roll-number email → roll + department', () {
      final info = RollNumberParser.fromEmail(' S23BINFT1M01017@IUB.edu.pk ');
      expect(info?.normalized, 'S23BINFT1M01017');
      expect(info?.program?.code, 'BINFT');
      expect(RollNumberParser.fromEmail('ahmer@iub.edu.pk'), isNull);
      expect(RollNumberParser.fromEmail('s23-binft1m01017@iub.edu.pk'), isNull);
      expect(RollNumberParser.fromEmail('s23binft1m01017@gmail.com'), isNull);
      expect(RollNumberParser.isIubEmail('x@IUB.EDU.PK'), isTrue);
    });

    test('universityEmail validator: only IUB roll-number emails', () {
      expect(
        AuthValidators.universityEmail('s23binft1m01017@iub.edu.pk'),
        isNull,
      );
      expect(
        AuthValidators.universityEmail('someone@gmail.com'),
        contains('Only IUB'),
      );
      expect(
        AuthValidators.universityEmail('ahmer@iub.edu.pk'),
        contains('student email'),
      );
      expect(
        AuthValidators.universityEmail('s23zzzz1m01017@iub.edu.pk'),
        contains('Unknown'),
      );
      expect(AuthValidators.universityEmail('nope'), isNotNull);
    });
  });

  group('RegisterData', () {
    test('fromForm cleans values and reads the roll from the email', () {
      final d = RegisterData.fromForm(
        name: '  Ahmer    Ali ',
        email: ' S23BINFT1M01017@IUB.edu.pk ',
        phoneDigits: '03001234567',
        password: 'Secret#123',
      );
      expect(d.name, 'Ahmer Ali');
      expect(d.email, 's23binft1m01017@iub.edu.pk');
      expect(d.phone, '+923001234567');
      expect(d.rollNumber, 'S23BINFT1M01017');
      expect(d.isIubStudent, isTrue);
      expect(d.rollInfo?.program?.code, 'BINFT');
      expect(d.validate(), isNull);
    });

    test('non-IUB email cannot sign up', () {
      final d = RegisterData.fromForm(
        name: 'Outside User',
        email: 'g@gmail.com',
        phoneDigits: '3001234567',
        password: 'Secret#123',
      );
      expect(d.rollNumber, isNull);
      expect(d.isIubStudent, isFalse);
      expect(d.validate(), contains('Only IUB'));
    });

    test('password is required on Register only', () {
      final d = RegisterData.fromForm(
        name: 'Ahmer Ali',
        email: 's23binft1m01017@iub.edu.pk',
        phoneDigits: '3001234567',
      );
      expect(d.validate(requirePassword: false), isNull);
      expect(d.validate(), isNotNull);
    });

    test('IUB email without a roll number is rejected', () {
      final d = RegisterData.fromForm(
        name: 'Some Teacher',
        email: 'teacher@iub.edu.pk',
        phoneDigits: '3001234567',
      );
      expect(d.isIubStudent, isFalse);
      expect(d.validate(requirePassword: false), contains('student email'));
    });
  });

  group('resolveAuthStatus', () {
    test('every branch', () {
      expect(
        resolveAuthStatus(user: null, docLoaded: false),
        AuthStatus.unauthenticated,
      );
      expect(
        resolveAuthStatus(user: _user(verified: false), docLoaded: true),
        AuthStatus.emailNotVerified,
      );
      expect(
        resolveAuthStatus(user: _user(), docLoaded: false),
        AuthStatus.unknown,
      );
      expect(
        resolveAuthStatus(user: _user(), docLoaded: true),
        AuthStatus.profileIncomplete,
      );
      final doc = AuthProvider.demoUser(UserRole.student);
      expect(
        resolveAuthStatus(user: _user(), docLoaded: true, doc: doc),
        AuthStatus.authenticated,
      );
      expect(
        resolveAuthStatus(
          user: _user(),
          docLoaded: true,
          doc: doc.copyWith(isActive: false),
        ),
        AuthStatus.blocked,
      );
    });

    test('M29 staff accounts: email link first, then the temp password', () {
      final staff = AuthProvider.demoUser(
        UserRole.organizer,
      ).copyWith(mustChangePassword: true);
      final created = UserModel.fromMap({
        ...staff.toMap(),
        'createdBy': 'sa',
      }, staff.uid);
      // Unverified + profile still loading → wait (splash).
      expect(
        resolveAuthStatus(user: _user(verified: false), docLoaded: false),
        AuthStatus.unknown,
      );
      expect(
        resolveAuthStatus(
          user: _user(verified: false),
          docLoaded: true,
          doc: created,
        ),
        AuthStatus.emailNotVerified,
      );
      expect(
        resolveAuthStatus(user: _user(), docLoaded: true, doc: created),
        AuthStatus.passwordSetupRequired,
      );
      // Older staff accounts that already set a password stay signed in.
      expect(
        resolveAuthStatus(
          user: _user(verified: false),
          docLoaded: true,
          doc: created.copyWith(mustChangePassword: false),
        ),
        AuthStatus.authenticated,
      );
      // Self sign-up (no createdBy) still needs the email link.
      expect(
        resolveAuthStatus(
          user: _user(verified: false),
          docLoaded: true,
          doc: staff,
        ),
        AuthStatus.emailNotVerified,
      );
      // Deactivated wins over the password step.
      expect(
        resolveAuthStatus(
          user: _user(),
          docLoaded: true,
          doc: created.copyWith(isActive: false),
        ),
        AuthStatus.blocked,
      );
    });

    test('non-password accounts skip the verify-email step', () {
      expect(
        resolveAuthStatus(
          user: _user(verified: false, password: false),
          docLoaded: true,
        ),
        AuthStatus.profileIncomplete,
      );
    });
  });

  group('LoginAttemptLimiter', () {
    test('locks after 5 failures, unlocks after the cooldown', () {
      var now = DateTime(2026, 10, 16, 12);
      final l = LoginAttemptLimiter(clock: () => now);
      for (var i = 0; i < 4; i++) {
        expect(l.recordFailure(), isFalse);
      }
      expect(l.isLocked, isFalse);
      expect(l.recordFailure(), isTrue);
      expect(l.isLocked, isTrue);
      expect(l.secondsLeft, 30);
      now = now.add(const Duration(seconds: 12));
      expect(l.secondsLeft, 18);
      now = now.add(const Duration(seconds: 18));
      expect(l.isLocked, isFalse);
      expect(l.failures, 0);
    });

    test('reset clears everything', () {
      final l = LoginAttemptLimiter();
      l
        ..recordFailure()
        ..recordFailure()
        ..reset();
      expect(l.failures, 0);
      expect(l.isLocked, isFalse);
    });
  });
}

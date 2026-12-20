import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/repositories/auth_repository.dart';
import 'package:unievent_360/features/auth/logic/auth_status_resolver.dart';
import 'package:unievent_360/features/auth/logic/register_data.dart';
import 'package:unievent_360/providers/auth_provider.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _App extends Mock implements FirebaseApp {}

class _User extends Mock implements User {}

class _Credential extends Mock implements UserCredential {}

class _Repo extends Mock implements AuthRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => registerFallbackValue(ActionCodeSettings(url: 'x')));

  const verifyLink =
      'https://p.firebaseapp.com/__/auth/action'
      '?mode=verifyEmail&oobCode=V1&apiKey=&lang=en';
  const resetLink =
      'https://p.firebaseapp.com/__/auth/action'
      '?mode=resetPassword&oobCode=R1&apiKey=&lang=en';

  late _Auth auth;
  late _User user;
  late AuthRepository repo;

  setUp(() {
    auth = _Auth();
    user = _User();
    final app = _App();
    when(() => auth.app).thenReturn(app);
    when(() => app.options).thenReturn(
      const FirebaseOptions(
        apiKey: 'k',
        appId: 'a',
        messagingSenderId: 'm',
        projectId: 'unievent360-test',
      ),
    );
    when(() => auth.currentUser).thenReturn(user);
    repo = AuthRepository(auth: auth);
  });

  group('AuthRepository email links', () {
    test('registration sends verification but defers profile creation', () async {
      final firestore = FakeFirebaseFirestore();
      final credential = _Credential();
      when(
        () => auth.createUserWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => credential);
      when(() => credential.user).thenReturn(user);
      when(() => user.uid).thenReturn('new-student');
      when(() => user.updateDisplayName(any())).thenAnswer((_) async {});
      when(
        () => user.sendEmailVerification(any()),
      ).thenAnswer((_) async {});

      final registration = AuthRepository(auth: auth, firestore: firestore);
      await registration.registerWithEmail(
        const RegisterData(
          name: 'Ali Raza',
          email: 's23binft1m01017@iub.edu.pk',
          phone: '+923001234567',
          password: 'New@123456',
        ),
      );

      verify(() => user.updateDisplayName('Ali Raza')).called(1);
      verify(() => user.sendEmailVerification(any())).called(1);
      expect((await firestore.doc('users/new-student').get()).exists, isFalse);
      expect(
        (await firestore.doc('rollNumbers/S23BINFT1M01017').get()).exists,
        isFalse,
      );
    });

    test('reset email forwards to our Hosting page', () async {
      when(
        () => auth.sendPasswordResetEmail(
          email: any(named: 'email'),
          actionCodeSettings: any(named: 'actionCodeSettings'),
        ),
      ).thenAnswer((_) async {});
      await repo.sendPasswordReset('  A@IUB.edu.pk ');
      final s =
          verify(
                () => auth.sendPasswordResetEmail(
                  email: 'a@iub.edu.pk',
                  actionCodeSettings: captureAny(named: 'actionCodeSettings'),
                ),
              ).captured.single
              as ActionCodeSettings;
      expect(s.url, 'https://unievent360-test.web.app/auth/action');
      expect(s.handleCodeInApp, isTrue);
    });

    test('settings refused → the plain link is sent', () async {
      var calls = 0;
      when(() => user.sendEmailVerification(any())).thenAnswer((inv) async {
        calls++;
        if (inv.positionalArguments.first != null) {
          throw FirebaseAuthException(code: 'unauthorized-continue-uri');
        }
      });
      await repo.sendEmailVerification();
      expect(calls, 2);
      verify(() => user.sendEmailVerification(null)).called(1);
    });

    test('a real error is not retried', () async {
      when(
        () => user.sendEmailVerification(any()),
      ).thenThrow(FirebaseAuthException(code: 'too-many-requests'));
      await expectLater(
        repo.sendEmailVerification(),
        throwsA(isA<AppException>()),
      );
      verify(() => user.sendEmailVerification(any())).called(1);
    });

    test('pasted codes go straight to Firebase', () async {
      when(() => auth.applyActionCode(any())).thenAnswer((_) async {});
      when(
        () => auth.confirmPasswordReset(
          code: any(named: 'code'),
          newPassword: any(named: 'newPassword'),
        ),
      ).thenAnswer((_) async {});
      await repo.applyVerificationCode('V1');
      await repo.resetPasswordWithCode('R1', 'New@1234');
      verify(() => auth.applyActionCode('V1')).called(1);
      verify(
        () => auth.confirmPasswordReset(code: 'R1', newPassword: 'New@1234'),
      ).called(1);
    });

    test('an expired code becomes a friendly error', () async {
      when(
        () => auth.applyActionCode(any()),
      ).thenThrow(FirebaseAuthException(code: 'expired-action-code'));
      await expectLater(
        repo.applyVerificationCode('V1'),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            'This link has expired. Please request a new one.',
          ),
        ),
      );
    });
  });

  group('AuthProvider with a pasted link', () {
    late _Repo r;
    late AuthProvider p;

    setUp(() {
      r = _Repo();
      when(() => r.userChanges()).thenAnswer((_) => const Stream.empty());
      p = AuthProvider(repository: r, minSplash: Duration.zero);
    });
    tearDown(() => p.dispose());

    AuthUserInfo info(bool verified) => AuthUserInfo(
      uid: 'u1',
      email: 'u1@gmail.com',
      emailVerified: verified,
      isPasswordAccount: true,
    );

    test(
      'verify: applies the code, true when this account is verified',
      () async {
        when(() => r.applyVerificationCode(any())).thenAnswer((_) async {});
        when(() => r.reloadUser()).thenAnswer((_) async => info(true));
        when(
          () => r.watchUserDoc(any()),
        ).thenAnswer((_) => const Stream.empty());
        expect(await p.verifyEmailWithLink(verifyLink), isTrue);
        verify(() => r.applyVerificationCode('V1')).called(1);
      },
    );

    test('verify: false when the link was for another account', () async {
      when(() => r.applyVerificationCode(any())).thenAnswer((_) async {});
      when(() => r.reloadUser()).thenAnswer((_) async => info(false));
      expect(await p.verifyEmailWithLink(verifyLink), isFalse);
    });

    test('reset: sets the password with the code', () async {
      when(
        () => r.resetPasswordWithCode(any(), any()),
      ).thenAnswer((_) async {});
      await p.resetPasswordWithLink(resetLink, 'New@1234');
      verify(() => r.resetPasswordWithCode('R1', 'New@1234')).called(1);
    });

    test('wrong kind of link never reaches Firebase', () async {
      await expectLater(
        p.verifyEmailWithLink(resetLink),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            'This is a password reset link, not a verification link',
          ),
        ),
      );
      await expectLater(
        p.resetPasswordWithLink('not a link', 'New@1234'),
        throwsA(isA<AppException>()),
      );
      verifyNever(() => r.applyVerificationCode(any()));
      verifyNever(() => r.resetPasswordWithCode(any(), any()));
    });
  });
}

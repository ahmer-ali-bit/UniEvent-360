import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/utils/validators.dart';

void main() {
  group('Validators.email', () {
    test('accepts valid emails', () {
      expect(Validators.email('ahmer@iub.edu.pk'), isNull);
      expect(Validators.email('  a.b+c@gmail.com '), isNull);
    });
    test('rejects empty / bad emails', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email(null), isNotNull);
      expect(Validators.email('ahmer@'), isNotNull);
      expect(Validators.email('ahmer.iub.edu.pk'), isNotNull);
    });
  });

  group('Validators.password', () {
    test(
      'strong password passes',
      () => expect(Validators.password('Abcdef1!'), isNull),
    );
    test('each missing rule fails', () {
      expect(Validators.password('Ab1!'), contains('8'));
      expect(Validators.password('abcdef1!'), contains('uppercase'));
      expect(Validators.password('ABCDEF1!'), contains('lowercase'));
      expect(Validators.password('Abcdefg!'), contains('number'));
      expect(Validators.password('Abcdefg1'), contains('special'));
    });
    test('confirm password', () {
      final v = Validators.confirmPassword(() => 'Abcdef1!');
      expect(v('Abcdef1!'), isNull);
      expect(v('nope'), 'Passwords do not match');
      expect(v(''), isNotNull);
    });
  });

  group('Validators.phone', () {
    test('accepts PK formats', () {
      expect(Validators.phone('03001234567'), isNull);
      expect(Validators.phone('+923001234567'), isNull);
      expect(Validators.phone('0300-123 4567'), isNull);
    });
    test('rejects wrong numbers', () {
      expect(Validators.phone('0300123'), isNotNull);
      expect(Validators.phone('04001234567'), isNotNull);
      expect(Validators.optionalPhone(''), isNull);
    });
    test(
      'normalizes',
      () => expect(Validators.normalizePhone('0300 1234567'), '+923001234567'),
    );
  });

  group('Validators misc', () {
    test('required', () {
      expect(Validators.required('  '), 'This field is required');
      expect(Validators.requiredField('Title')(''), 'Title is required');
      expect(Validators.required('x'), isNull);
    });
    test('price', () {
      expect(Validators.price('0'), isNull);
      expect(Validators.price('1,500'), isNull);
      expect(Validators.price('99.99'), isNull);
      expect(Validators.price('-1'), isNotNull);
      expect(Validators.price('1.234'), isNotNull);
      expect(Validators.price('abc'), isNotNull);
    });
    test('positiveInt', () {
      expect(Validators.positiveInt('5'), isNull);
      expect(Validators.positiveInt('0'), isNotNull);
      expect(Validators.positiveInt('2.5'), isNotNull);
    });
    test('combine stops at first error', () {
      final v = Validators.combine([
        Validators.requiredField('Name'),
        Validators.minLength(3, field: 'Name'),
      ]);
      expect(v(''), 'Name is required');
      expect(v('ab'), contains('at least 3'));
      expect(v('abc'), isNull);
    });
  });

  group('PasswordStrength', () {
    test('levels', () {
      expect(PasswordStrength.of(''), PasswordStrength.empty);
      expect(PasswordStrength.of('abc'), PasswordStrength.weak);
      expect(PasswordStrength.of('abcdefgh1'), PasswordStrength.fair);
      expect(PasswordStrength.of('Abcdefgh1'), PasswordStrength.good);
      expect(PasswordStrength.of('Abcdefgh1!'), PasswordStrength.strong);
    });
  });
}

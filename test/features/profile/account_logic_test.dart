import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/features/profile/logic/account_logic.dart';

void main() {
  group('Delete account', () {
    test('only the exact word DELETE confirms', () {
      expect(AccountLogic.isDeleteConfirmed('DELETE'), isTrue);
      expect(AccountLogic.isDeleteConfirmed('  DELETE '), isTrue);
      expect(AccountLogic.isDeleteConfirmed('delete'), isFalse);
      expect(AccountLogic.isDeleteConfirmed('DELET'), isFalse);
      expect(AccountLogic.isDeleteConfirmed(''), isFalse);
    });

    test('Super Admin cannot delete, everyone else can', () {
      expect(AccountLogic.canDeleteAccount(UserRole.superAdmin), isFalse);
      for (final r in UserRole.values.where((r) => r != UserRole.superAdmin)) {
        expect(AccountLogic.canDeleteAccount(r), isTrue, reason: r.name);
      }
    });
  });

  group('Change password', () {
    final validate = AccountLogic.newPasswordValidator(() => 'Old@1234');

    test('weak passwords are rejected with a clear message', () {
      expect(validate(''), 'Password is required');
      expect(validate('abc'), contains('8 characters'));
      expect(validate('abcdefgh'), contains('uppercase'));
    });

    test('must differ from the current password', () {
      expect(validate('Old@1234'), contains('different'));
      expect(validate('New@12345'), isNull);
    });

    test('wrong-password codes are recognised', () {
      expect(AccountLogic.isWrongPassword('wrong-password'), isTrue);
      expect(AccountLogic.isWrongPassword('invalid-credential'), isTrue);
      expect(AccountLogic.isWrongPassword('network'), isFalse);
    });
  });

  group('Settings footer + data export', () {
    test('version label', () {
      expect(
        AccountLogic.versionLabel('1.3.0', '45'),
        'Version 1.3.0 (Build 45)',
      );
      expect(AccountLogic.versionLabel('1.0.0', ''), 'Version 1.0.0');
      expect(AccountLogic.versionLabel('', ''), 'Version —');
    });

    test('export has the profile but no secrets, and is valid JSON', () {
      const user = UserModel(
        uid: 'u1',
        name: 'Ahmer Ali',
        searchName: 'ahmer ali',
        email: 's23binft1m01017@iub.edu.pk',
        rollNumber: 'S23BINFT1M01017',
        role: UserRole.student,
        interestTags: ['tech', 'music'],
      );
      final map = AccountLogic.exportData(user);
      expect(map['name'], 'Ahmer Ali');
      expect(map['rollNumber'], 'S23BINFT1M01017');
      expect(map.containsKey('uid'), isFalse);
      final decoded = jsonDecode(AccountLogic.exportJson(user)) as Map;
      expect(decoded['interestTags'], ['tech', 'music']);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/features/profile/logic/profile_logic.dart';

void main() {
  const user = UserModel(
    uid: 'u1',
    name: 'Ahmer Ali',
    searchName: 'ahmer ali',
    email: 's23binft1m01017@iub.edu.pk',
    phone: '+923001234567',
    photoUrl: 'https://res.cloudinary.com/x/image/upload/a.jpg',
    role: UserRole.student,
  );

  group('ProfileUpdate.diff', () {
    test('nothing changed → empty', () {
      final u = ProfileUpdate.diff(
        user,
        nameInput: '  Ahmer   Ali ',
        phoneInput: '3001234567',
      );
      expect(u.isEmpty, isTrue);
      expect(u.toMap(), isEmpty);
    });

    test('name change also updates searchName', () {
      final u = ProfileUpdate.diff(
        user,
        nameInput: 'Ahmer Abid',
        phoneInput: '3001234567',
      );
      expect(u.toMap(), {'name': 'Ahmer Abid', 'searchName': 'ahmer abid'});
    });

    test('phone with leading 0 becomes +92 format', () {
      final u = ProfileUpdate.diff(
        user,
        nameInput: 'Ahmer Ali',
        phoneInput: '03111234567',
      );
      expect(u.toMap(), {'phone': '+923111234567'});
    });

    test('remove photo → photoUrl null; ignored if no photo', () {
      final u = ProfileUpdate.diff(
        user,
        nameInput: 'Ahmer Ali',
        phoneInput: '3001234567',
        removePhoto: true,
      );
      expect(u.toMap(), {'photoUrl': null});

      final noPhoto = ProfileUpdate.diff(
        user.copyWith(photoUrl: ''),
        nameInput: 'Ahmer Ali',
        phoneInput: '3001234567',
        removePhoto: true,
      );
      expect(noPhoto.isEmpty, isTrue);
    });

    test('withPhoto adds the uploaded url', () {
      final u = const ProfileUpdate().withPhoto('https://res.cloudinary.com/p');
      expect(u.isEmpty, isFalse);
      expect(u.toMap(), {'photoUrl': 'https://res.cloudinary.com/p'});
    });
  });

  group('ProfileLogic', () {
    test('cleanName / phoneForField', () {
      expect(ProfileLogic.cleanName('  a   b  c '), 'a b c');
      expect(ProfileLogic.phoneForField('+923001234567'), '3001234567');
      expect(ProfileLogic.phoneForField(''), '');
    });

    test('student stuff only for student & volunteer', () {
      expect(ProfileLogic.showsStudentStuff(UserRole.student), isTrue);
      expect(ProfileLogic.showsStudentStuff(UserRole.volunteer), isTrue);
      expect(ProfileLogic.showsStudentStuff(UserRole.organizer), isFalse);
      expect(ProfileLogic.showsStudentStuff(UserRole.admin), isFalse);
      expect(ProfileLogic.showsStudentStuff(UserRole.superAdmin), isFalse);
    });

    test('normalizeTags drops unknown + duplicates, keeps catalogue order', () {
      expect(
        ProfileLogic.normalizeTags(['music', 'xyz', 'technology', 'music']),
        ['technology', 'music'],
      );
    });

    test('sameTags ignores order', () {
      expect(
        ProfileLogic.sameTags(['music', 'sports'], ['sports', 'music']),
        isTrue,
      );
      expect(ProfileLogic.sameTags(['music'], ['music', 'arts']), isFalse);
    });

    test('filterTags is case-insensitive', () {
      expect(ProfileLogic.filterTags('').length, greaterThan(10));
      final r = ProfileLogic.filterTags('COD');
      expect(r.map((t) => t.id), contains('coding'));
      expect(ProfileLogic.filterTags('zzzz'), isEmpty);
    });

    test('memberSince', () {
      expect(ProfileLogic.memberSince(null), 'New member');
      expect(
        ProfileLogic.memberSince(DateTime(2026, 10, 5)),
        'Member since Oct 2026',
      );
    });
  });
}

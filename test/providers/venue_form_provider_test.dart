import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/venue_model.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/providers/venue_form_provider.dart';

import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';
import '../helpers/venue_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final admin = testUser('ad', UserRole.admin, name: 'Sara Admin');
  late FakeFirebaseFirestore db;
  late FakeCloudinary cloud;

  setUp(() async {
    db = FakeFirebaseFirestore();
    cloud = FakeCloudinary();
    await seedVenues(db, venueWorld);
  });

  VenueFormProvider make({VenueModel? initial, FakeCloudinary? c}) =>
      VenueFormProvider(
        auth: FakeAuth()..signIn(admin),
        repository: VenueRepository(firestore: db),
        cloudinary: c ?? cloud,
        initial: initial,
      );

  const text = (
    name: '  Green   Lawn ',
    description: 'Open lawn',
    capacity: '800',
    address: 'IUB',
    phone: '0300 1234567',
  );

  void fill(VenueFormProvider f) => f
    ..setCampus('Baghdad-ul-Jadeed Campus')
    ..setType('Open Air')
    ..setLocation(const LatLng(29.38, 71.76));

  test('new form: empty, not changed; choices mark it changed', () {
    final f = make();
    expect(f.isEdit, isFalse);
    expect(f.changed, isFalse);
    expect(f.active, isTrue);
    f.toggleFacility('Stage');
    f.toggleFacility('Wi-Fi');
    expect(f.facilities, ['Wi-Fi', 'Stage']); // catalogue order
    expect(f.changed, isTrue);
  });

  test('photos: limit, remove, make cover', () {
    final f = make();
    final dropped = f.addPhotos([for (var i = 0; i < 7; i++) XFile('p$i')]);
    expect(dropped, 2);
    expect(f.canAddPhoto, isFalse);
    f.makeCover(3);
    expect(f.photos.first.source, 'p3');
    f.removePhoto(0);
    expect(f.photos.map((p) => p.source), ['p0', 'p1', 'p2', 'p4']);
  });

  test('save new: uploads, writes clean data, audit', () async {
    final f = make();
    fill(f);
    f.addPhotos([XFile('a.jpg'), XFile('b.jpg')]);
    final v = await f.save(text);
    expect(cloud.uploaded, ['a.jpg', 'b.jpg']);
    expect(f.busy, isFalse);
    final d = (await db.doc(FirestorePaths.venue(v.id)).get()).data()!;
    expect(d['name'], 'Green Lawn');
    expect(d['searchName'], 'green lawn');
    expect(d['capacity'], 800);
    expect(d['phone'], '+923001234567');
    expect(d['createdBy'], 'ad');
    expect((d['photoUrls'] as List).length, 2);
  });

  test('duplicate name in the same campus is blocked', () async {
    final f = make();
    fill(f);
    f.setType('Auditorium');
    await expectLater(
      f.save((
        name: 'main auditorium',
        description: '',
        capacity: '100',
        address: '',
        phone: '',
      )),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'A venue with this name already exists in this campus.',
        ),
      ),
    );
    expect(f.busy, isFalse);
  });

  test('retry after a failed upload never re-uploads a photo', () async {
    final flaky = FakeCloudinary(failAfter: 1);
    final f = make(c: flaky);
    fill(f);
    f.addPhotos([XFile('a.jpg'), XFile('b.jpg')]);
    await expectLater(f.save(text), throwsA(isA<AppException>()));
    expect(flaky.uploaded, ['a.jpg']);
    expect(f.busy, isFalse);

    flaky.failAfter = null; // network back
    final v = await f.save(text);
    expect(flaky.uploaded, ['a.jpg', 'b.jpg']);
    expect(v.photoUrls, hasLength(2));
  });

  test('edit: writes only changes; losesBooking when hiding', () async {
    final hall = venueWorld.first;
    final f = make(initial: hall);
    expect(f.isEdit, isTrue);
    expect(f.changed, isFalse);
    expect(f.location, const LatLng(29.379, 71.7647));
    f.setMaintenance(true);
    expect(f.losesBooking, isTrue);
    final v = await f.save((
      name: hall.name,
      description: '',
      capacity: '450',
      address: hall.address,
      phone: '',
    ));
    expect(v.id, 'v1');
    final d = (await db.doc(FirestorePaths.venue('v1')).get()).data()!;
    expect(d['capacity'], 450);
    expect(d['isUnderMaintenance'], isTrue);
  });

  test('missing location / campus → validation error', () async {
    final f = make()..setCampus('Abbasia Campus');
    expect(() => f.save(text), throwsA(isA<AppException>()));
  });
}

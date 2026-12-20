import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/core/errors/app_exception.dart';
import 'package:unievent_360/data/models/event_model.dart';
import 'package:unievent_360/data/models/user_model.dart';
import 'package:unievent_360/data/models/venue_slot.dart';
import 'package:unievent_360/data/repositories/event_repository.dart';
import 'package:unievent_360/data/repositories/venue_repository.dart';
import 'package:unievent_360/features/events/logic/event_form_logic.dart';
import 'package:unievent_360/features/users/logic/scope_logic.dart';
import 'package:unievent_360/providers/event_form_provider.dart';
import 'package:unievent_360/providers/map_picker_provider.dart';

import '../helpers/approval_fakes.dart';
import '../helpers/event_fakes.dart';
import '../helpers/notification_fakes.dart';
import '../helpers/user_admin_fakes.dart';
import '../helpers/venue_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  final org = testUser('org', UserRole.organizer, name: 'Ali Organizer');
  late FakeFirebaseFirestore db;
  late FakeCloudinary cloud;

  setUp(() async {
    db = FakeFirebaseFirestore();
    cloud = FakeCloudinary();
    await seedVenues(db, venueWorld);
    await seedUsers(db, [org, testUser('ad', UserRole.admin)]);
  });

  EventFormProvider make({EventModel? initial, UserModel? user}) {
    final f = EventFormProvider(
      auth: FakeAuth()..signIn(user ?? org),
      repository: EventRepository(firestore: db),
      venues: VenueRepository(firestore: db),
      cloudinary: cloud,
      initial: initial,
      clock: () => eventNow,
      clashDelay: Duration.zero,
    );
    addTearDown(f.dispose);
    return f;
  }

  Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 20));

  /// Step 1 filled at v1, 5 Nov 10 AM – 1 PM.
  Future<EventFormProvider> step1({UserModel? user}) async {
    final f = make(user: user);
    await f.loadVenues();
    f
      ..setTitle('AI Innovation Summit')
      ..setDescription('A day of talks on AI.')
      ..setCategory('technology')
      ..setStart(nov5(10))
      ..setVenue('v1');
    await idle();
    return f;
  }

  Future<Map<String, dynamic>?> eventDoc(String id) async =>
      (await db.doc(FirestorePaths.event(id)).get()).data();

  test('new form defaults; only bookable venues', () async {
    final f = make();
    expect(f.step, 0);
    expect(f.dirty, isFalse);
    expect(f.canSaveDraft, isTrue);
    expect(f.mode, TicketMode.simple);
    final (s, e) = EventFormLogic.defaultSchedule(eventNow);
    expect((f.start, f.end), (s, e));
    await f.loadVenues();
    expect(f.venues.map((v) => v.id), ['v1']);
  });

  test('venue keeps seats empty; moving start keeps length; tags', () async {
    final f = await step1();
    expect(f.tiers['general']!.capacity, 0);
    expect(f.end, nov5(13));
    for (final t in ['ai', 'ml', 'web', 'iot', 'cloud']) {
      expect(f.toggleTag(t), isTrue);
    }
    expect(f.toggleTag('art'), isFalse);
    expect(f.toggleTag('ai'), isTrue);
    expect(f.tags.length, 4);
  });

  test('Next shows errors, then moves on and auto-saves the draft', () async {
    final f = make();
    await f.loadVenues();
    expect(await f.next(), 'Event title is required');
    expect(f.tried(0), isTrue);

    final ok = await step1();
    expect(await ok.next(), isNull);
    expect(ok.step, 1);
    await idle();
    expect(ok.draftState, DraftSaveState.saved);
    final d = await eventDoc(ok.eventId);
    expect(d!['status'], 'draft');
    expect(d['draftStep'], 1);
    expect(await ok.next(), 'Add at least a cover image');
    ok.back();
    expect(ok.step, 0);
    expect(ok.canOpen(1), isTrue);
    expect(ok.canOpen(2), isFalse);
  });

  test('live clash check blocks step 1', () async {
    await seedSlot(
      db,
      VenueSlot(
        eventId: 'other',
        title: 'Tech Talk',
        startAt: nov5(12),
        endAt: nov5(15),
      ),
    );
    final f = await step1();
    expect(f.clash, ClashStatus.clash);
    expect(await f.next(), startsWith('Clash with "Tech Talk"'));
    f.setStart(nov5(15));
    await idle();
    expect(f.clash, ClashStatus.free);
  });

  test('other place: name + map pin, no clash check, no venue cap', () async {
    await seedSlot(
      db,
      VenueSlot(
        eventId: 'other',
        title: 'Tech Talk',
        startAt: nov5(9),
        endAt: nov5(15),
      ),
    );
    final f = await step1();
    expect(f.clash, ClashStatus.clash);
    f.setCustomVenue(true);
    expect(f.clash, ClashStatus.idle);
    expect(f.venue, isNull);
    expect(f.venueError, 'Enter the venue name');
    f.setPlaceName('Annual Dinner Hall');
    expect(f.venueError, isNull);

    const hotel = LatLng(29.3956, 71.6836);
    f.setPlace(
      const PickedLocation(
        point: hotel,
        address: 'Circular Road, Bahawalpur',
        name: 'Hotel One',
      ),
    );
    expect(f.placeName, 'Annual Dinner Hall');
    expect(f.venueError, isNull);
    expect(await f.next(), isNull);

    f.updateTier('general', studentPrice: 2000, capacity: 900);
    expect(f.tierCheck.errors, isEmpty);
    final e = f.compose();
    expect(e.venueId, '');
    expect(e.venueName, 'Annual Dinner Hall');
    expect(e.venueAddress, 'Circular Road, Bahawalpur');
    expect((e.venueLat, e.venueLng), (hotel.latitude, hotel.longitude));

    final again = make(initial: e);
    expect(again.customVenue, isTrue);
    expect(again.placePoint, hotel);
    expect(again.dirty, isFalse);
  });

  test('other place: a searched name fills an empty or auto name', () {
    final f = make()..setCustomVenue(true);
    f.setPlace(const PickedLocation(point: LatLng(29.37, 71.76), name: 'A'));
    expect(f.placeName, 'A');
    f.setPlace(
      const PickedLocation(point: LatLng(29.38, 71.76), name: 'Sports Complex'),
    );
    expect(f.placeName, 'Sports Complex');
    f
      ..setPlaceName('Cricket Ground')
      ..setPlace(const PickedLocation(point: LatLng(29.4, 71.7), name: 'B'));
    expect(f.placeName, 'Cricket Ground');
  });

  test('images: upload, failure + retry, reorder, limit', () async {
    final f = make();
    cloud.failAfter = 1;
    expect(f.addImages([XFile('a.jpg'), XFile('b.jpg')]), 0);
    expect(f.uploading, isTrue);
    await idle();
    expect(f.images.first.state, EventImageState.done);
    expect(f.uploadFailed, isTrue);
    expect(f.imagesError, contains('failed'));

    cloud.failAfter = null;
    f.retryImage(f.images.last.id);
    await idle();
    expect(f.imagesError, isNull);
    f.moveImage(1, 0);
    expect(f.compose().coverUrl, endsWith('/2.jpg'));
    expect(f.addImages([for (var i = 0; i < 6; i++) XFile('x$i')]), 2);
    expect(f.canAddImage, isFalse);
  });

  test('speakers: add, edit, reorder, remove', () {
    final f = make();
    const a = SpeakerModel(id: 'a', name: 'Dr. Sara');
    const b = SpeakerModel(id: 'b', name: 'Mr. Bilal');
    f
      ..saveSpeaker(a)
      ..saveSpeaker(b)
      ..saveSpeaker(a.copyWith(topic: 'AI'))
      ..moveSpeaker(1, 0);
    expect(f.speakers.map((s) => s.id), ['b', 'a']);
    expect(f.speakers.last.topic, 'AI');
    f.removeSpeaker('b');
    expect(f.speakers.single.id, 'a');
  });

  test('tickets: tiers mode, free, capacity check', () async {
    final f = await step1();
    f
      ..setMode(TicketMode.tiers)
      ..updateTier('vip', studentPrice: 1000, outsiderPrice: 1500)
      ..updateTier('general', studentPrice: 200, outsiderPrice: 300);
    expect(f.stepError(2), contains('Fix the ticket tiers'));
    f.updateTier('vip', capacity: 50);
    f
      ..setTierEnabled('front_row', false)
      ..updateTier('general', capacity: 480);
    expect(f.stepError(2), contains('more than the venue capacity'));
    f.updateTier('general', capacity: 400);
    expect(f.stepError(2), isNull);
    expect(f.finalTiers.keys, ['vip', 'general']);
    f.setFree(true);
    expect(f.finalTiers.values.every((t) => t.isFree), isTrue);
    expect(f.refundAllowed, isFalse);
  });

  test('outsiders: only faculty / department events', () async {
    final f = await step1();
    f.updateTier('general', studentPrice: 300, outsiderPrice: 500);
    expect(f.hasOutsiders, isFalse);
    expect(f.finalTiers['general']!.outsiderPrice, 300);

    final d = await step1(user: approvalOrganizer);
    d.updateTier('general', studentPrice: 300, outsiderPrice: 500);
    expect(d.outsidersOn, isTrue);
    expect(d.finalTiers['general']!.outsiderPrice, 500);
    d.setAllowOutsiders(false);
    expect(d.finalTiers['general']!.outsiderPrice, 300);
  });

  test('audience: own scope by default; approved keeps its own', () {
    final faculty = testEvent(
      'd',
      draftStep: 1,
    ).copyWith(level: EventLevel.faculty, facultyCode: 'FOS');
    final f = make(initial: faculty, user: approvalOrganizer);
    expect(f.audience, const StaffScope(EventLevel.department, 'IT'));
    expect(f.approverName, 'Sara Admin');
    final e = f.compose();
    expect(
      (e.level, e.departmentCode, e.facultyCode),
      (EventLevel.department, 'IT', 'FOC'),
    );

    final own = make();
    expect(own.audience, StaffScope.university);
    expect(own.approverName, 'Super Admin');

    final approved = make(
      initial: testEvent(
        'a',
        status: EventStatus.approved,
      ).copyWith(level: EventLevel.faculty, facultyCode: 'FOS'),
      user: approvalOrganizer,
    );
    expect(approved.audience, const StaffScope(EventLevel.faculty, 'FOS'));
    expect(approved.approverName, isNull);
  });

  test('audience: organizer picks the level, approver stays (#13)', () {
    final f = make(user: approvalOrganizer);
    expect(f.audienceOptions, const [
      StaffScope(EventLevel.department, 'IT'),
      StaffScope(EventLevel.faculty, 'FOC'),
      StaffScope.university,
    ]);
    f.setAudience(const StaffScope(EventLevel.faculty, 'FOS'));
    expect(f.audience, const StaffScope(EventLevel.department, 'IT'));
    f.setAudience(StaffScope.university);
    expect(f.audience, StaffScope.university);
    expect(f.approverName, 'Sara Admin');
    final e = f.compose();
    expect(
      (e.level, e.departmentCode, e.facultyCode),
      (EventLevel.university, null, null),
    );
    expect(make().audienceOptions, [StaffScope.university]);
  });

  test('submit: jumps to the bad step, then submits', () async {
    final f = await step1();
    await expectLater(f.submit(), throwsA(isA<AppException>()));
    expect(f.step, 1);

    f
      ..addImages([XFile('cover.jpg')])
      ..updateTier(
        'general',
        studentPrice: 300,
        outsiderPrice: 500,
        capacity: 200,
      );
    await idle();
    final e = await f.submit();
    expect(e.status, EventStatus.pending);
    expect(f.canSaveDraft, isFalse);
    expect(f.dirty, isFalse);
    expect((await eventDoc(f.eventId))!['status'], 'pending');
  });

  test('Save Draft needs a title; pending event cannot save a draft', () async {
    final f = make();
    await expectLater(
      f.saveDraft(),
      throwsA(
        isA<AppException>().having((e) => e.message, 'm', contains('title')),
      ),
    );
    f.setTitle('Quick draft');
    expect(f.dirty, isTrue);
    await f.saveDraft();
    expect(f.dirty, isFalse);
    expect((await eventDoc(f.eventId))!['title'], 'Quick draft');

    final p = make(initial: testEvent('p', status: EventStatus.pending));
    expect(p.isResubmit, isTrue);
    expect(p.canSaveDraft, isFalse);
  });

  test('resumes a draft at its next step', () {
    final f = make(initial: testEvent('d', draftStep: 2));
    expect(f.step, 2);
    expect(f.images.single.url, 'https://cdn.test/cover.jpg');
    expect(f.dirty, isFalse);
  });

  test('approved event: minor mode saves only minor fields', () async {
    final e = testEvent('ok', status: EventStatus.approved);
    await seedEvents(db, [e]);
    final f = make(initial: e);
    expect(f.minorOnly, isTrue);
    expect(f.canSaveDraft, isFalse);
    f.setDescription('Updated agenda');
    expect(f.stepError(0), isNull);
    await f.saveMinor();
    final d = await eventDoc('ok');
    expect(d!['description'], 'Updated agenda');
    expect(d['status'], 'approved');
  });
}

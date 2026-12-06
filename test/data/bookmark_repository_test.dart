import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/repositories/bookmark_repository.dart';

import '../helpers/discovery_fakes.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  late FakeFirebaseFirestore db;
  late BookmarkRepository repo;
  final e1 = disco('e1', title: 'AI Summit', bookmarks: 4);
  final e2 = disco('e2', title: 'Code Fest', start: nov(9));

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = BookmarkRepository(firestore: db);
    for (final e in [e1, e2]) {
      await db.doc(FirestorePaths.event(e.id)).set(e.toMap());
    }
  });

  Future<int> counter(String id) async =>
      ((await db.doc(FirestorePaths.event(id)).get()).data()!['counters']
              as Map)['bookmarks']
          as int;

  test('add = bookmark doc + counter +1 in one batch', () async {
    await repo.add('stu', e1);
    final b = await db.doc(FirestorePaths.bookmark('stu', 'e1')).get();
    expect(b.data()!['title'], 'AI Summit');
    expect(b.data()!['eventId'], 'e1');
    expect(b.data()!['venueName'], 'Main Auditorium');
    expect(await counter('e1'), 5);
  });

  test('remove = doc deleted + counter −1', () async {
    await repo.add('stu', e1);
    await repo.remove('stu', 'e1');
    final b = await db.doc(FirestorePaths.bookmark('stu', 'e1')).get();
    expect(b.exists, isFalse);
    expect(await counter('e1'), 4);
  });

  test('watch lists my bookmarks, newest first', () async {
    await repo.add('stu', e1);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await repo.add('stu', e2);
    await repo.add('other', e2);
    final list = await repo.watch('stu').first;
    expect(list.map((b) => b.eventId), ['e2', 'e1']);
  });

  test('removeAll clears the list and un-counts every event', () async {
    await repo.add('stu', e1);
    await repo.add('stu', e2);
    await repo.removeAll('stu');
    expect(
      (await db.collection(FirestorePaths.userBookmarks('stu')).get()).docs,
      isEmpty,
    );
    expect(await counter('e1'), 4);
    expect(await counter('e2'), 0);
  });

  test('fetchEvent / fetchBooking', () async {
    expect((await repo.fetchEvent('e2'))!.title, 'Code Fest');
    expect(await repo.fetchEvent('nope'), isNull);
    expect(await repo.fetchBooking('stu', 'e1'), isNull);
    await db.doc(FirestorePaths.booking('e1_stu')).set({
      'userId': 'stu',
      'eventId': 'e1',
      'eventTitle': 'AI Summit',
      'status': 'confirmed',
      'quantity': 1,
    });
    final b = await repo.fetchBooking('stu', 'e1');
    expect(b!.isConfirmed, isTrue);
  });
}

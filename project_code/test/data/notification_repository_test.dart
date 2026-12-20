import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/repositories/notification_repository.dart';

void main() {
  setUpAll(FakeFirebaseFirestore.new);

  late FakeFirebaseFirestore db;
  late NotificationRepository repo;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = NotificationRepository(firestore: db);
  });

  CollectionReference<Map<String, dynamic>> col() =>
      db.collection(FirestorePaths.notifications);

  Future<void> seed(String uid, int count, {bool read = false}) async {
    for (var i = 0; i < count; i++) {
      await col().add({
        'userId': uid,
        'title': 'N$i',
        'body': 'B',
        'type': 'general',
        'category': 'system',
        'route': null,
        'data': <String, dynamic>{},
        'isRead': read,
        'createdAt': Timestamp.fromDate(DateTime(2026, 10, 1, 0, i)),
        'createdBy': 'x',
      });
    }
  }

  test('create writes the exact rule fields (unread, server time)', () async {
    await repo.create(
      userId: 'u1',
      title: 'Booking Confirmed',
      body: 'Ready',
      type: 'bookingConfirmed',
      category: NotificationCategory.bookings,
      createdBy: 'u1',
      route: '/ticket/t1',
    );
    final d = (await col().get()).docs.single.data();
    expect(d.keys.toSet(), {
      'userId',
      'title',
      'body',
      'type',
      'category',
      'route',
      'data',
      'isRead',
      'createdAt',
      'createdBy',
    });
    expect(d['category'], 'bookings');
    expect(d['isRead'], false);
    expect(d['createdAt'], isA<Timestamp>());
  });

  test('createForUsers removes duplicates and splits batches', () async {
    final uids = [for (var i = 0; i < 460; i++) 'u$i', 'u0', 'u1'];
    await repo.createForUsers(
      uids,
      title: 'Event Cancelled',
      body: 'Sorry',
      type: 'eventCancelled',
      category: NotificationCategory.events,
      createdBy: 'org',
    );
    final docs = (await col().get()).docs;
    expect(docs, hasLength(460));
    expect(docs.map((d) => d['userId']).toSet(), hasLength(460));
  });

  test('addToBatch adds one doc to the caller batch', () async {
    final batch = db.batch();
    repo.addToBatch(
      batch,
      userId: 'u1',
      title: 'Hi',
      body: 'B',
      type: 'general',
      category: NotificationCategory.system,
      createdBy: 'a',
    );
    expect((await col().get()).docs, isEmpty);
    await batch.commit();
    expect((await col().get()).docs, hasLength(1));
  });

  test('watchLatest: own items, newest first, limited', () async {
    await seed('u1', 5);
    await seed('u2', 3);
    final list = await repo.watchLatest('u1', limit: 3).first;
    expect(list.map((n) => n.title), ['N4', 'N3', 'N2']);
  });

  test('fetchOlder pages after a time', () async {
    await seed('u1', 5);
    final first = await repo.fetchOlder('u1', limit: 2);
    expect(first.map((n) => n.title), ['N4', 'N3']);
    final next = await repo.fetchOlder(
      'u1',
      limit: 10,
      before: first.last.createdAt,
    );
    expect(next.map((n) => n.title), ['N2', 'N1', 'N0']);
  });

  test('markRead / markAllRead touch only the owner', () async {
    await seed('u1', 3);
    await seed('u2', 2);
    final one = (await repo.fetchOlder('u1', limit: 1)).single;
    await repo.markRead(one.id);
    expect((await col().doc(one.id).get())['isRead'], true);

    await repo.markAllRead('u1');
    final all = (await col().get()).docs;
    expect(
      all.where((d) => d['userId'] == 'u1').every((d) => d['isRead'] == true),
      isTrue,
    );
    expect(
      all.where((d) => d['userId'] == 'u2').every((d) => d['isRead'] == false),
      isTrue,
    );
  });

  test('delete / deleteAll remove only the owner items', () async {
    await seed('u1', 3);
    await seed('u2', 2);
    final one = (await repo.fetchOlder('u1', limit: 1)).single;
    await repo.delete(one.id);
    expect((await col().where('userId', isEqualTo: 'u1').get()).docs.length, 2);

    await repo.deleteAll('u1');
    final left = (await col().get()).docs;
    expect(left, hasLength(2));
    expect(left.every((d) => d['userId'] == 'u2'), isTrue);
  });
}

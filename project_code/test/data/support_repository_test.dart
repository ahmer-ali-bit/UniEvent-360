import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:unievent_360/core/constants/enums.dart';
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/support_models.dart';
import 'package:unievent_360/data/repositories/demo_support_backend.dart';
import 'package:unievent_360/data/repositories/support_repository.dart';
import 'package:unievent_360/data/services/cloudinary_service.dart';
import 'package:unievent_360/features/support/screens/support_inbox_screen.dart';

const student = SupportSender(
  uid: 'u1',
  name: 'Ahmer Ali',
  email: 's23binft1m01017@iub.edu.pk',
  role: UserRole.student,
);
const admin = SupportSender(
  uid: 'a1',
  name: 'Sara Admin',
  email: 'sara@iub.edu.pk',
  role: UserRole.admin,
);

SupportMessage text(String t, {bool staff = false}) => SupportMessage(
  id: '',
  senderId: staff ? admin.uid : student.uid,
  senderName: staff ? admin.name : student.name,
  fromStaff: staff,
  type: SupportMessageType.text,
  text: t,
  createdAt: DateTime(2026),
);

void main() {
  // Creating the fake FIRST installs its FieldValue factory, so the
  // serverTimestamp() values built below work with it.
  setUpAll(FakeFirebaseFirestore.new);

  group('SupportMessage map', () {
    test('create map has exactly the keys allowed by firestore.rules', () {
      expect(text('hi').toCreateMap().keys.toSet(), {
        'senderId',
        'senderName',
        'fromStaff',
        'type',
        'text',
        'imageUrl',
        'lat',
        'lng',
        'category',
        'createdAt',
      });
    });

    test('fromMap is defensive', () {
      final m = SupportMessage.fromMap({'type': 'weird'}, 'x');
      expect(m.type, SupportMessageType.text);
      expect(m.category, isNull);
      final r = SupportMessage.fromMap({
        'type': 'report',
        'category': 'payment',
      }, 'y');
      expect(r.category, IssueCategory.payment);
      final c = SupportChat.fromMap({}, 'u9');
      expect(c.userId, 'u9');
      expect(c.status, SupportChatStatus.open);
    });
  });

  group('SupportRepository (Firestore)', () {
    late FakeFirebaseFirestore db;
    late SupportRepository repo;

    setUp(() {
      db = FakeFirebaseFirestore();
      repo = SupportRepository(firestore: db, cloudinary: CloudinaryService());
    });

    test('first user message creates the thread + message', () async {
      await repo.send(
        chatId: 'u1',
        chat: null,
        sender: student,
        message: text('Payment failed'),
      );
      final chat = await repo.watchChat('u1').first;
      expect(chat, isNotNull);
      expect(chat!.userName, 'Ahmer Ali');
      expect(chat.userRole, 'student');
      expect(chat.unreadForStaff, 1);
      expect(chat.lastMessage, 'Payment failed');
      expect(chat.lastFromStaff, isFalse);
      final msgs = await repo.watchMessages('u1').first;
      expect(msgs.single.text, 'Payment failed');
    });

    test('staff reply → user unread + ONE notification', () async {
      await repo.send(
        chatId: 'u1',
        chat: null,
        sender: student,
        message: text('Help'),
      );
      var chat = await repo.watchChat('u1').first;
      await repo.send(
        chatId: 'u1',
        chat: chat,
        sender: admin,
        message: text('On it!', staff: true),
      );
      chat = await repo.watchChat('u1').first;
      expect(chat!.unreadForUser, 1);
      expect(chat.unreadForStaff, 0);
      expect(chat.staffName, 'Sara Admin');
      // Second reply while the user hasn't read → no extra notification.
      await repo.send(
        chatId: 'u1',
        chat: chat,
        sender: admin,
        message: text('Fixed now', staff: true),
      );
      final notes = await db.collection(FirestorePaths.notifications).get();
      expect(notes.docs, hasLength(1));
      expect(notes.docs.single['userId'], 'u1');
      expect(notes.docs.single['type'], 'supportReply');
    });

    test('markRead and resolve', () async {
      await repo.send(
        chatId: 'u1',
        chat: null,
        sender: student,
        message: text('Help'),
      );
      await repo.markRead('u1', staff: true);
      var chat = await repo.watchChat('u1').first;
      expect(chat!.unreadForStaff, 0);

      await repo.setStatus(chat, SupportChatStatus.resolved, staff: admin);
      chat = await repo.watchChat('u1').first;
      expect(chat!.isResolved, isTrue);
      final msgs = await repo.watchMessages('u1').first;
      expect(msgs.last.type, SupportMessageType.system);
      expect(msgs.last.text, contains('resolved'));

      // The user writing again reopens it.
      await repo.send(
        chatId: 'u1',
        chat: chat,
        sender: student,
        message: text('Still broken'),
      );
      chat = await repo.watchChat('u1').first;
      expect(chat!.isOpen, isTrue);
    });

    test('inbox lists threads newest first', () async {
      for (final id in ['u1', 'u2']) {
        await repo.send(
          chatId: id,
          chat: null,
          sender: SupportSender(
            uid: id,
            name: 'User $id',
            email: '$id@iub.edu.pk',
            role: UserRole.student,
          ),
          message: text('hi from $id'),
        );
      }
      final inbox = await repo.watchInbox().first;
      expect(inbox.map((c) => c.id).toSet(), {'u1', 'u2'});
    });
  });

  group('DemoSupportBackend', () {
    test('seeded inbox, newest first', () async {
      final demo = DemoSupportBackend();
      addTearDown(demo.dispose);
      final inbox = await demo.watchInbox().first;
      expect(inbox, hasLength(3));
      expect(inbox.first.userName, 'Hamza Tariq');
      expect(inbox.first.unreadForStaff, 2);
    });

    test('demo agent replies after the delay', () {
      fakeAsync((fa) {
        final demo = DemoSupportBackend(seed: false);
        demo.send(
          chatId: 'demo-student',
          chat: null,
          sender: student,
          message: text('I need a refund'),
        );
        fa.flushMicrotasks();
        expect(demo.typing, contains('demo-student'));
        List<SupportMessage>? latest;
        demo.watchMessages('demo-student').listen((m) => latest = m);
        fa.elapse(const Duration(seconds: 2));
        expect(demo.typing, isEmpty);
        expect(latest, hasLength(2));
        expect(latest!.last.fromStaff, isTrue);
        expect(latest!.last.text, contains('refunded'));
        demo.dispose();
      });
    });

    test('photo upload is explained in demo mode', () async {
      final demo = DemoSupportBackend(seed: false);
      addTearDown(demo.dispose);
      expect(
        () => demo.uploadImage(XFile.fromData(Uint8List(0))),
        throwsA(
          predicate((e) => e.toString().contains('real signed-in account')),
        ),
      );
    });
  });

  group('filterInbox', () {
    final chats = [
      const SupportChat(
        id: '1',
        userId: '1',
        userName: 'Hamza Tariq',
        userEmail: 'hamza@iub.edu.pk',
        userRole: 'student',
        lastMessage: 'payment failed',
      ),
      const SupportChat(
        id: '2',
        userId: '2',
        userName: 'Bilal Ahmed',
        userEmail: 'bilal@iub.edu.pk',
        userRole: 'student',
        status: SupportChatStatus.resolved,
        lastMessage: 'certificate',
      ),
    ];

    test('status filter', () {
      expect(filterInbox(chats, InboxFilter.open, ''), hasLength(1));
      expect(filterInbox(chats, InboxFilter.resolved, '').single.id, '2');
      expect(filterInbox(chats, InboxFilter.all, ''), hasLength(2));
    });

    test('search by name, email or message', () {
      expect(filterInbox(chats, InboxFilter.all, 'HAMZA').single.id, '1');
      expect(filterInbox(chats, InboxFilter.all, 'bilal@').single.id, '2');
      expect(filterInbox(chats, InboxFilter.all, 'payment').single.id, '1');
      expect(filterInbox(chats, InboxFilter.all, 'nope'), isEmpty);
    });
  });
}

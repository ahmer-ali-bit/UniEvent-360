import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;

import '../../core/constants/enums.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/router/route_names.dart';
import '../../features/support/logic/support_logic.dart';
import '../models/support_models.dart';
import '../models/user_model.dart';
import '../services/cloudinary_service.dart';
import 'base_repository.dart';

/// Who is sending (taken from the signed-in profile).
class SupportSender {
  const SupportSender({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.photoUrl,
  });

  factory SupportSender.fromUser(UserModel u) => SupportSender(
    uid: u.uid,
    name: u.name,
    email: u.email,
    role: u.role,
    photoUrl: u.photoUrl,
  );

  final String uid;
  final String name;
  final String email;
  final UserRole role;
  final String? photoUrl;

  /// Admin + Super Admin answer support chats.
  bool get isStaff => role == UserRole.admin || role == UserRole.superAdmin;
}

/// Everything the Help & Support screens need. Two implementations:
/// * [SupportRepository] — real Firestore (signed-in accounts).
/// * `DemoSupportBackend` — in memory (debug role preview & widget tests).
abstract class SupportBackend {
  /// The chat summary doc (null = the user never wrote yet).
  Stream<SupportChat?> watchChat(String chatId);

  /// Newest [limit] messages, returned OLDEST → NEWEST.
  Stream<List<SupportMessage>> watchMessages(String chatId, {int limit});

  /// Admin inbox: latest conversations first.
  Stream<List<SupportChat>> watchInbox({int limit});

  /// Sends [message] and updates the chat summary in ONE batch.
  /// [chat] = current summary (null → this creates the thread).
  Future<void> send({
    required String chatId,
    required SupportChat? chat,
    required SupportSender sender,
    required SupportMessage message,
  });

  /// Clears my unread counter.
  Future<void> markRead(String chatId, {required bool staff});

  /// Staff: resolve / reopen (+ a grey system line in the chat).
  Future<void> setStatus(
    SupportChat chat,
    SupportChatStatus status, {
    required SupportSender staff,
  });

  /// Uploads a chat photo → https URL.
  Future<String> uploadImage(XFile file);

  void dispose() {}
}

/// Module M02 — Live Chat + Support Inbox on Firestore (free Spark plan).
///
/// Data model (see `firestore.rules`):
/// ```
/// supportChats/{uid}                ← summary: last message, unread, status
/// supportChats/{uid}/messages/{id}  ← bubbles (append-only)
/// ```
/// Cost control: the inbox reads ONLY summary docs; a chat loads the last
/// 30 messages; reply notifications are written only for the FIRST unseen
/// staff reply (not for every message).
class SupportRepository extends BaseRepository implements SupportBackend {
  SupportRepository({super.firestore, required this._cloudinary});

  final CloudinaryService _cloudinary;

  DocumentReference<Map<String, dynamic>> _chat(String id) =>
      db.doc(FirestorePaths.supportChat(id));
  CollectionReference<Map<String, dynamic>> _messages(String id) =>
      db.collection(FirestorePaths.supportMessages(id));

  @override
  Stream<SupportChat?> watchChat(String chatId) => safeStream(
    _chat(
      chatId,
    ).snapshots().map((s) => s.exists ? SupportChat.fromSnap(s) : null),
  );

  @override
  Stream<List<SupportMessage>> watchMessages(
    String chatId, {
    int limit = SupportLogic.pageSize,
  }) => safeStream(
    _messages(chatId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots(includeMetadataChanges: true)
        .map(
          (q) => q.docs.reversed
              .map(SupportMessage.fromSnap)
              .toList(growable: false),
        ),
  );

  @override
  Stream<List<SupportChat>> watchInbox({int limit = SupportLogic.inboxLimit}) =>
      safeStream(
        db
            .collection(FirestorePaths.supportChats)
            .orderBy('lastMessageAt', descending: true)
            .limit(limit)
            .snapshots()
            .map(
              (q) => q.docs.map(SupportChat.fromSnap).toList(growable: false),
            ),
      );

  @override
  Future<void> send({
    required String chatId,
    required SupportChat? chat,
    required SupportSender sender,
    required SupportMessage message,
  }) => safeCall(() async {
    final batch = db.batch();
    final msgRef = _messages(chatId).doc();
    batch.set(msgRef, message.toCreateMap());

    final preview = SupportLogic.previewOf(
      message.type,
      message.text,
      category: message.category,
    );
    final now = FieldValue.serverTimestamp();
    final chatRef = _chat(chatId);

    if (message.fromStaff) {
      batch.update(chatRef, {
        'lastMessage': preview,
        'lastType': message.type.value,
        'lastFromStaff': true,
        'lastMessageAt': now,
        'unreadForUser': FieldValue.increment(1),
        'unreadForStaff': 0,
        'staffName': sender.name,
        'updatedAt': now,
      });
      // In-app notification (M03 inbox) — only for the first reply the
      // user hasn't seen yet, to save writes.
      if (chat != null && chat.unreadForUser == 0) {
        batch.set(db.collection(FirestorePaths.notifications).doc(), {
          'userId': chatId,
          'title': 'Support replied',
          'body': preview,
          'type': 'supportReply',
          'category': NotificationCategory.system.value,
          'route': RouteNames.helpChat,
          'data': const <String, dynamic>{},
          'isRead': false,
          'createdAt': now,
          'createdBy': sender.uid,
        });
      }
    } else if (chat == null) {
      // First message → create the thread.
      batch.set(chatRef, {
        'userId': sender.uid,
        'userName': sender.name,
        'userEmail': sender.email,
        'userRole': sender.role.value,
        'userPhoto': sender.photoUrl,
        'status': SupportChatStatus.open.value,
        'lastMessage': preview,
        'lastType': message.type.value,
        'lastFromStaff': false,
        'lastMessageAt': now,
        'unreadForUser': 0,
        'unreadForStaff': 1,
        'staffName': null,
        'createdAt': now,
        'updatedAt': now,
      });
    } else {
      batch.update(chatRef, {
        'userName': sender.name,
        'userPhoto': sender.photoUrl,
        'status': SupportChatStatus.open.value, // writing again reopens
        'lastMessage': preview,
        'lastType': message.type.value,
        'lastFromStaff': false,
        'lastMessageAt': now,
        'unreadForUser': 0,
        'unreadForStaff': FieldValue.increment(1),
        'updatedAt': now,
      });
    }
    await batch.commit();
  });

  @override
  Future<void> markRead(String chatId, {required bool staff}) => safeCall(
    () => _chat(chatId).update({staff ? 'unreadForStaff' : 'unreadForUser': 0}),
  );

  @override
  Future<void> setStatus(
    SupportChat chat,
    SupportChatStatus status, {
    required SupportSender staff,
  }) => safeCall(() async {
    if (chat.status == status) return;
    final now = FieldValue.serverTimestamp();
    final resolved = status == SupportChatStatus.resolved;
    final batch = db.batch()
      ..update(_chat(chat.id), {
        'status': status.value,
        'unreadForStaff': 0,
        'updatedAt': now,
      })
      ..set(_messages(chat.id).doc(), {
        'senderId': staff.uid,
        'senderName': staff.name,
        'fromStaff': true,
        'type': SupportMessageType.system.value,
        'text': resolved
            ? 'Marked as resolved by ${staff.name}'
            : 'Conversation reopened by ${staff.name}',
        'imageUrl': null,
        'lat': null,
        'lng': null,
        'category': null,
        'createdAt': now,
      });
    if (resolved) {
      batch.set(db.collection(FirestorePaths.notifications).doc(), {
        'userId': chat.userId,
        'title': 'Support request resolved',
        'body': 'Still need help? Just send another message.',
        'type': 'supportResolved',
        'category': NotificationCategory.system.value,
        'route': RouteNames.helpChat,
        'data': const <String, dynamic>{},
        'isRead': false,
        'createdAt': now,
        'createdBy': staff.uid,
      });
    }
    await batch.commit();
  });

  /// Compressed upload to Cloudinary `unievent360/support`.
  @override
  Future<String> uploadImage(XFile file) =>
      _cloudinary.uploadImage(file, folder: 'support');

  @override
  void dispose() {}
}

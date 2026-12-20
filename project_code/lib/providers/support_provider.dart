import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;

import '../core/errors/app_exception.dart';
import '../data/models/support_models.dart';
import '../data/repositories/demo_support_backend.dart';
import '../data/repositories/support_repository.dart';
import '../features/support/logic/support_logic.dart';
import 'auth_provider.dart';

/// Module M02 — Help & Support state (Live Chat, Report an Issue, Inbox).
///
/// * Real account → [SupportRepository] (Firestore).
/// * Debug role preview / tests (uid `demo-…`, no Firebase) → an
///   in-memory [DemoSupportBackend] with a friendly demo agent.
/// Screens listen to the streams; this class sends and tracks "uploading".
class SupportProvider extends ChangeNotifier {
  SupportProvider({
    required this._auth,
    SupportRepository? repository,
    DemoSupportBackend? demo,
  }) : _repo = repository,
       _demoOverride = demo;

  final AuthProvider _auth;
  final SupportRepository? _repo;
  final DemoSupportBackend? _demoOverride;
  DemoSupportBackend? _demo;

  bool _uploading = false;

  /// A photo is being uploaded (composer shows progress).
  bool get uploading => _uploading;

  /// True when the in-memory demo desk is used.
  bool get isDemo {
    final uid = _auth.user?.uid;
    return _repo == null || uid == null || uid.startsWith('demo-');
  }

  SupportBackend get _backend =>
      isDemo ? (_demo ??= _demoOverride ?? DemoSupportBackend()) : _repo!;

  SupportSender? get me {
    final u = _auth.user;
    return u == null ? null : SupportSender.fromUser(u);
  }

  /// The signed-in user's own thread id (= uid).
  String? get myChatId => _auth.user?.uid;

  /// Staff reading SOMEONE ELSE's chat (replies count as support).
  bool isStaffView(String chatId) {
    final s = me;
    return s != null && s.isStaff && chatId != s.uid;
  }

  // ───────────────────────── Streams ─────────────────────────

  Stream<SupportChat?> watchChat(String chatId) => _backend.watchChat(chatId);

  Stream<List<SupportMessage>> watchMessages(
    String chatId, {
    int limit = SupportLogic.pageSize,
  }) => _backend.watchMessages(chatId, limit: limit);

  Stream<List<SupportChat>> watchInbox() => _backend.watchInbox();

  /// Demo agent "typing…" (always false for real chats — saves writes).
  Stream<bool> watchTyping(String chatId) {
    final b = _backend;
    return b is DemoSupportBackend
        ? b.watchTyping(chatId)
        : Stream<bool>.value(false);
  }

  // ───────────────────────── Sending ─────────────────────────

  SupportSender _sender() {
    final s = me;
    if (s == null) {
      throw const AppException('not-signed-in', 'Please sign in again.');
    }
    return s;
  }

  Future<void> _send(
    String chatId,
    SupportChat? chat,
    SupportMessageType type, {
    String text = '',
    String? imageUrl,
    double? lat,
    double? lng,
    IssueCategory? category,
  }) {
    final sender = _sender();
    final staff = isStaffView(chatId);
    if (staff && chat == null) {
      throw const AppException('not-found', 'This conversation is gone.');
    }
    return _backend.send(
      chatId: chatId,
      chat: chat,
      sender: sender,
      message: SupportMessage(
        id: '',
        senderId: sender.uid,
        senderName: sender.name,
        fromStaff: staff,
        type: type,
        text: SupportLogic.clean(text),
        imageUrl: imageUrl,
        lat: lat,
        lng: lng,
        category: category,
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> sendText(String chatId, SupportChat? chat, String text) {
    final error = SupportLogic.validateMessage(text);
    if (error != null) throw AppException.validation(error);
    return _send(chatId, chat, SupportMessageType.text, text: text);
  }

  /// Uploads to Cloudinary first, then sends the photo bubble.
  Future<void> sendImage(
    String chatId,
    SupportChat? chat,
    XFile file, {
    String caption = '',
  }) async {
    if (_uploading) return;
    _uploading = true;
    notifyListeners();
    try {
      final url = await _backend.uploadImage(file);
      await _send(
        chatId,
        chat,
        SupportMessageType.image,
        text: caption,
        imageUrl: url,
      );
    } finally {
      _uploading = false;
      notifyListeners();
    }
  }

  Future<void> sendLocation(
    String chatId,
    SupportChat? chat,
    double lat,
    double lng,
  ) => _send(chatId, chat, SupportMessageType.location, lat: lat, lng: lng);

  /// "Report an Issue" → a structured message in the user's own thread.
  Future<void> sendReport(
    SupportChat? chat,
    IssueCategory category,
    String description, {
    XFile? screenshot,
  }) async {
    final error = SupportLogic.validateReport(description);
    if (error != null) throw AppException.validation(error);
    final chatId = myChatId;
    if (chatId == null) _sender();
    await _send(
      chatId!,
      chat,
      SupportMessageType.report,
      text: description,
      category: category,
    );
    if (screenshot != null) {
      // The thread now exists → the photo follows the report.
      final latest = await watchChat(chatId).first;
      await sendImage(chatId, latest, screenshot, caption: 'Screenshot');
    }
  }

  // ───────────────────────── Housekeeping ─────────────────────────

  /// Clears MY unread counter (only writes when there is something unread).
  Future<void> markRead(SupportChat? chat) async {
    if (chat == null) return;
    final staff = isStaffView(chat.id);
    final unread = staff ? chat.unreadForStaff : chat.unreadForUser;
    if (unread == 0) return;
    try {
      await _backend.markRead(chat.id, staff: staff);
    } catch (_) {
      // Not important enough to bother the user (retried next time).
    }
  }

  /// Staff: resolve / reopen a conversation.
  Future<void> setStatus(SupportChat chat, SupportChatStatus status) =>
      _backend.setStatus(chat, status, staff: _sender());

  @override
  void dispose() {
    _demo?.dispose();
    super.dispose();
  }
}

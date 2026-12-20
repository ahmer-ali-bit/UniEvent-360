import 'dart:async';

import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;

import '../../core/constants/enums.dart';
import '../../core/errors/app_exception.dart';
import '../../features/support/logic/support_logic.dart';
import '../models/support_models.dart';
import 'support_repository.dart';

/// In-memory support desk for the DEBUG role preview and widget tests
/// (no Firebase account there). Behaves like the real one, and a friendly
/// demo agent answers from the FAQ ~1.5 s after the user writes.
class DemoSupportBackend implements SupportBackend {
  DemoSupportBackend({
    this.replyDelay = const Duration(milliseconds: 1500),
    bool seed = true,
  }) {
    if (seed) _seed();
  }

  final Duration replyDelay;

  final Map<String, SupportChat> _chats = {};
  final Map<String, List<SupportMessage>> _messages = {};
  final _changes = StreamController<void>.broadcast();
  final List<Timer> _timers = [];
  int _ids = 0;
  bool _disposed = false;

  /// Chat ids the demo agent is "typing" in (shown as ••• in the chat).
  final Set<String> typing = {};

  String _id() => 'demo-msg-${_ids++}';

  void _notify() {
    if (!_disposed) _changes.add(null);
  }

  /// Emits the current value now, then after every change.
  Stream<T> _live<T>(T Function() read) => Stream<T>.multi((c) {
    c.add(read());
    final sub = _changes.stream.listen((_) => c.add(read()));
    c.onCancel = sub.cancel;
  });

  /// True while the demo agent is "typing" a reply in [chatId].
  Stream<bool> watchTyping(String chatId) =>
      _live(() => typing.contains(chatId));

  @override
  Stream<SupportChat?> watchChat(String chatId) => _live(() => _chats[chatId]);

  @override
  Stream<List<SupportMessage>> watchMessages(
    String chatId, {
    int limit = SupportLogic.pageSize,
  }) => _live(() {
    final all = _messages[chatId] ?? const <SupportMessage>[];
    return List.unmodifiable(
      all.length <= limit ? all : all.sublist(all.length - limit),
    );
  });

  @override
  Stream<List<SupportChat>> watchInbox({int limit = SupportLogic.inboxLimit}) =>
      _live(() {
        final list = _chats.values.toList()
          ..sort(
            (a, b) => (b.lastMessageAt ?? DateTime(0)).compareTo(
              a.lastMessageAt ?? DateTime(0),
            ),
          );
        return List.unmodifiable(list.take(limit));
      });

  @override
  Future<void> send({
    required String chatId,
    required SupportChat? chat,
    required SupportSender sender,
    required SupportMessage message,
  }) async {
    final now = DateTime.now();
    final msg = message.copyWith(id: _id(), createdAt: now, pending: false);
    (_messages[chatId] ??= []).add(msg);
    final preview = SupportLogic.previewOf(
      msg.type,
      msg.text,
      category: msg.category,
    );
    final current = _chats[chatId];
    if (msg.fromStaff) {
      if (current != null) {
        _chats[chatId] = current.copyWith(
          lastMessage: preview,
          lastType: msg.type,
          lastFromStaff: true,
          lastMessageAt: now,
          unreadForUser: current.unreadForUser + 1,
          unreadForStaff: 0,
          staffName: sender.name,
        );
      }
    } else {
      _chats[chatId] =
          (current ??
                  SupportChat(
                    id: chatId,
                    userId: sender.uid,
                    userName: sender.name,
                    userEmail: sender.email,
                    userRole: sender.role.value,
                    userPhoto: sender.photoUrl,
                    createdAt: now,
                  ))
              .copyWith(
                userName: sender.name,
                status: SupportChatStatus.open,
                lastMessage: preview,
                lastType: msg.type,
                lastFromStaff: false,
                lastMessageAt: now,
                unreadForUser: 0,
                unreadForStaff: (current?.unreadForStaff ?? 0) + 1,
              );
      _scheduleAgentReply(chatId, msg, sender.role);
    }
    _notify();
  }

  void _scheduleAgentReply(String chatId, SupportMessage msg, UserRole role) {
    typing.add(chatId);
    _timers.add(
      Timer(replyDelay, () {
        if (_disposed) return;
        typing.remove(chatId);
        final reply = switch (msg.type) {
          SupportMessageType.image =>
            'Thanks for the photo — that really helps. Looking into it now.',
          SupportMessageType.location =>
            'Got your location, thanks! Is this the venue you mean?',
          SupportMessageType.report =>
            'Thanks for the report! We have logged it and will update you '
                'here.',
          _ => SupportLogic.autoReplyFor(msg.text, role: role),
        };
        final now = DateTime.now();
        (_messages[chatId] ??= []).add(
          SupportMessage(
            id: _id(),
            senderId: 'demo-agent',
            senderName: 'Sara (Support)',
            fromStaff: true,
            type: SupportMessageType.text,
            text: reply,
            createdAt: now,
          ),
        );
        final c = _chats[chatId];
        if (c != null) {
          _chats[chatId] = c.copyWith(
            lastMessage: SupportLogic.previewOf(SupportMessageType.text, reply),
            lastType: SupportMessageType.text,
            lastFromStaff: true,
            lastMessageAt: now,
            unreadForUser: c.unreadForUser + 1,
            unreadForStaff: 0,
            staffName: 'Sara (Support)',
          );
        }
        _notify();
      }),
    );
  }

  @override
  Future<void> markRead(String chatId, {required bool staff}) async {
    final c = _chats[chatId];
    if (c == null) return;
    final unread = staff ? c.unreadForStaff : c.unreadForUser;
    if (unread == 0) return;
    _chats[chatId] = staff
        ? c.copyWith(unreadForStaff: 0)
        : c.copyWith(unreadForUser: 0);
    _notify();
  }

  @override
  Future<void> setStatus(
    SupportChat chat,
    SupportChatStatus status, {
    required SupportSender staff,
  }) async {
    final c = _chats[chat.id];
    if (c == null || c.status == status) return;
    _chats[chat.id] = c.copyWith(status: status, unreadForStaff: 0);
    (_messages[chat.id] ??= []).add(
      SupportMessage(
        id: _id(),
        senderId: staff.uid,
        senderName: staff.name,
        fromStaff: true,
        type: SupportMessageType.system,
        text: status == SupportChatStatus.resolved
            ? 'Marked as resolved by ${staff.name}'
            : 'Conversation reopened by ${staff.name}',
        createdAt: DateTime.now(),
      ),
    );
    _notify();
  }

  @override
  Future<String> uploadImage(XFile file) async {
    throw const AppException(
      'demo',
      'Photo sharing needs a real signed-in account.',
    );
  }

  @override
  void dispose() {
    _disposed = true;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    _changes.close();
  }

  /// Three sample conversations so the admin inbox isn't empty in preview.
  void _seed() {
    final now = DateTime.now();
    void add(
      String id,
      String name,
      String role,
      List<(bool staff, String text, int minutesAgo)> lines, {
      SupportChatStatus status = SupportChatStatus.open,
      int unreadForStaff = 0,
    }) {
      final msgs = <SupportMessage>[
        for (final (staff, text, ago) in lines)
          SupportMessage(
            id: _id(),
            senderId: staff ? 'demo-agent' : id,
            senderName: staff ? 'Sara (Support)' : name,
            fromStaff: staff,
            type: SupportMessageType.text,
            text: text,
            createdAt: now.subtract(Duration(minutes: ago)),
          ),
      ];
      _messages[id] = msgs;
      final last = msgs.last;
      _chats[id] = SupportChat(
        id: id,
        userId: id,
        userName: name,
        userEmail: '${name.split(' ').first.toLowerCase()}@iub.edu.pk',
        userRole: role,
        status: status,
        lastMessage: SupportLogic.previewOf(last.type, last.text),
        lastFromStaff: last.fromStaff,
        lastMessageAt: last.createdAt,
        unreadForStaff: unreadForStaff,
        staffName: 'Sara (Support)',
        createdAt: msgs.first.createdAt,
      );
    }

    add('demo-chat-1', 'Hamza Tariq', 'student', [
      (false, 'Hi! I tried to book the AI Seminar but payment failed.', 14),
      (false, 'The money was deducted from my account though.', 13),
    ], unreadForStaff: 2);
    add('demo-chat-2', 'Ayesha Khan', 'organizer', [
      (false, 'How long does event approval usually take?', 180),
      (true, 'Usually within one working day.', 170),
      (false, 'Great, thank you!', 165),
    ]);
    add('demo-chat-3', 'Bilal Ahmed', 'student', [
      (false, 'I cannot find my certificate for the Web Workshop.', 2900),
      (true, 'It is issued now — check Profile → Certificates.', 2880),
    ], status: SupportChatStatus.resolved);
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/support_models.dart';
import '../../../data/services/location_service.dart';
import '../../../providers/support_provider.dart';
import '../../auth/logic/auth_error_text.dart';
import '../logic/support_logic.dart';
import 'chat_composer.dart';
import 'support_widgets.dart';

/// The whole conversation: live messages + composer + 📎 menu.
///
/// Used by the user's Live Chat AND the admin Support Inbox — the
/// provider decides who is "me" ([SupportProvider.isStaffView]).
///
/// * Newest 30 messages; scrolling to the top loads 30 more.
/// * Opening the chat clears MY unread badge (one tiny write, only when
///   something was unread).
/// * Messages appear instantly (Firestore local write) with a 🕒 until the
///   server confirms (✓), then ✓✓ once the other side has read them.
/// ✨ New bubbles fly in, typing dots, attach menu grows from 📎,
///   "jump to latest" button springs in when scrolled up.
class SupportChatView extends StatefulWidget {
  const SupportChatView({
    super.key,
    required this.chatId,
    this.onChat,
    this.greetingName,
  });

  final String chatId;

  /// Latest summary (screens use it for headers / resolve buttons).
  final ValueChanged<SupportChat?>? onChat;

  /// User view: first name for the local "Hi Ahmer! 👋" welcome bubble.
  final String? greetingName;

  @override
  State<SupportChatView> createState() => _SupportChatViewState();
}

class _SupportChatViewState extends State<SupportChatView> {
  late final SupportProvider _support = context.read<SupportProvider>();
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  StreamSubscription<SupportChat?>? _chatSub;
  StreamSubscription<List<SupportMessage>>? _msgSub;
  StreamSubscription<bool>? _typingSub;

  SupportChat? _chat;
  bool _chatLoaded = false;
  List<SupportMessage> _messages = const [];
  bool _messagesLoaded = false;
  bool _typing = false;
  Object? _error;
  int _limit = SupportLogic.pageSize;
  bool _loadingMore = false;

  /// Ids present at first load → only NEWER bubbles animate in.
  Set<String>? _initialIds;
  bool _attachOpen = false;
  bool _showJump = false;
  DateTime _welcomeAt = DateTime.now();

  bool get _staff => _support.isStaffView(widget.chatId);

  @override
  void initState() {
    super.initState();
    _subscribe();
    _scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(SupportChatView old) {
    super.didUpdateWidget(old);
    if (old.chatId != widget.chatId) {
      _text.clear();
      _limit = SupportLogic.pageSize;
      _initialIds = null;
      _attachOpen = false;
      _subscribe();
    }
  }

  void _subscribe() {
    _chatSub?.cancel();
    _msgSub?.cancel();
    _typingSub?.cancel();
    _chat = null;
    _chatLoaded = false;
    _messages = const [];
    _messagesLoaded = false;
    _error = null;
    _chatSub = _support
        .watchChat(widget.chatId)
        .listen(
          (c) {
            if (!mounted) return;
            setState(() {
              _chat = c;
              _chatLoaded = true;
              if (c?.createdAt != null) _welcomeAt = c!.createdAt!;
            });
            widget.onChat?.call(c);
            _support.markRead(c);
          },
          onError: (Object e) {
            if (mounted) setState(() => _error = e);
          },
        );
    _listenMessages();
    _typingSub = _support
        .watchTyping(widget.chatId)
        .listen((t) => mounted ? setState(() => _typing = t) : null);
  }

  void _listenMessages() {
    _msgSub?.cancel();
    _msgSub = _support
        .watchMessages(widget.chatId, limit: _limit)
        .listen(
          (list) {
            if (!mounted) return;
            setState(() {
              _initialIds ??= {for (final m in list) m.id};
              _messages = list;
              _messagesLoaded = true;
              _loadingMore = false;
            });
          },
          onError: (Object e) {
            if (mounted) setState(() => _error = e);
          },
        );
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    final jump = pos.pixels > 400;
    if (jump != _showJump) setState(() => _showJump = jump);
    // reverse list → "top" (older) is maxScrollExtent.
    if (!_loadingMore &&
        _messages.length >= _limit &&
        pos.pixels > pos.maxScrollExtent - 120) {
      setState(() {
        _loadingMore = true;
        _limit += SupportLogic.pageSize;
      });
      _listenMessages();
    }
  }

  @override
  void dispose() {
    _chatSub?.cancel();
    _msgSub?.cancel();
    _typingSub?.cancel();
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ───────────────────────── Actions ─────────────────────────

  void _toast(Object e, [StackTrace? st]) {
    if (!mounted) return;
    context.showToast(authErrorText(e, st), type: ToastType.error);
  }

  void _jumpToLatest() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: AppMotion.of(context, AppMotion.slow),
      curve: AppMotion.emphasized,
    );
  }

  /// Sends without waiting for the server (the bubble shows at once).
  void _sendText([String? preset]) {
    final raw = preset ?? _text.text;
    final error = SupportLogic.validateMessage(raw);
    if (error != null || !_chatLoaded) return;
    HapticFeedback.lightImpact();
    if (preset == null) _text.clear();
    _jumpToLatest();
    _support.sendText(widget.chatId, _chat, raw).catchError((Object e) {
      if (preset == null && _text.text.isEmpty) _text.text = raw;
      _toast(e);
    });
  }

  Future<void> _onAttach(ChatAttachment a) async {
    setState(() => _attachOpen = false);
    switch (a) {
      case ChatAttachment.gallery:
      case ChatAttachment.camera:
        await _sendPhoto(
          a == ChatAttachment.camera ? ImageSource.camera : ImageSource.gallery,
        );
      case ChatAttachment.location:
        await _sendLocation();
      case ChatAttachment.report:
        if (mounted) unawaited(context.push(RouteNames.helpReport));
    }
  }

  Future<void> _sendPhoto(ImageSource source) async {
    XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      context.showToast(
        e.code.contains('denied')
            ? 'Please allow ${source == ImageSource.camera ? 'camera' : 'photo'} '
                  'access in Settings.'
            : 'Could not open the picker.',
        type: ToastType.error,
      );
      return;
    }
    if (file == null || !mounted) return;
    try {
      await _support.sendImage(widget.chatId, _chat, file);
      _jumpToLatest();
    } catch (e, st) {
      _toast(e, st);
    }
  }

  Future<void> _sendLocation() async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Share your location?',
      message:
          'Support will see where you are right now — useful when you '
          'are lost at a venue.',
      confirmLabel: 'Share',
      icon: Icons.location_on_rounded,
      color: AppColors.error,
    );
    if (!ok || !mounted) return;
    const service = LocationService();
    try {
      final (lat, lng) = await service.currentLatLng();
      if (!mounted) return;
      await _support.sendLocation(widget.chatId, _chat, lat, lng);
      _jumpToLatest();
    } on AppException catch (e) {
      if (!mounted) return;
      if (e.code == 'location-denied-forever' && !kIsWeb) {
        final open = await AppDialog.confirm(
          context,
          title: 'Location is blocked',
          message: e.message,
          confirmLabel: 'Open Settings',
          icon: Icons.location_off_rounded,
        );
        if (open) await service.openSettings();
      } else {
        _toast(e);
      }
    } catch (e, st) {
      _toast(e, st);
    }
  }

  Future<void> _openMap(double lat, double lng) async {
    final ok = await launchUrl(
      SupportLogic.mapUri(lat, lng),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      context.showToast('Could not open Maps.', type: ToastType.error);
    }
  }

  // ───────────────────────── UI ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final uploading = context.select<SupportProvider, bool>((s) => s.uploading);
    final p = context.palette;

    Widget body;
    if (_error != null) {
      body = Center(
        child: ErrorState(
          compact: true,
          message: authErrorText(_error!),
          onRetry: () => setState(_subscribe),
        ),
      );
    } else if (!_messagesLoaded || !_chatLoaded) {
      body = const ChatSkeleton();
    } else {
      body = _timeline(uploading);
    }

    final attachOptions = [
      ChatAttachment.gallery,
      if (!kIsWeb) ChatAttachment.camera,
      ChatAttachment.location,
      if (!_staff) ChatAttachment.report,
    ];

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.normal),
                  child: KeyedSubtree(
                    key: ValueKey(
                      '${_error != null}-$_messagesLoaded-$_chatLoaded',
                    ),
                    child: body,
                  ),
                ),
              ),
              // Tap outside closes the 📎 menu.
              if (_attachOpen)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _attachOpen = false),
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.06),
                    ),
                  ),
                ),
              Positioned(
                right: AppSpacing.md + 56,
                bottom: AppSpacing.sm,
                child: AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.normal),
                  switchInCurve: Curves.easeOutBack,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(
                      scale: a,
                      alignment: Alignment.bottomRight,
                      child: c,
                    ),
                  ),
                  child: _attachOpen
                      ? AttachMenu(
                          key: const ValueKey('attach'),
                          options: attachOptions,
                          onSelect: _onAttach,
                          onCancel: () => setState(() => _attachOpen = false),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              Positioned(
                right: AppSpacing.md,
                bottom: AppSpacing.md,
                child: AnimatedScale(
                  scale: _showJump && !_attachOpen ? 1 : 0,
                  duration: AppMotion.of(context, AppMotion.normal),
                  curve: Curves.easeOutBack,
                  child: Material(
                    color: p.surface,
                    shape: const CircleBorder(),
                    elevation: 3,
                    child: IconButton(
                      tooltip: 'Latest messages',
                      onPressed: _jumpToLatest,
                      icon: const Icon(
                        Icons.keyboard_double_arrow_down_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _resolvedStrip(),
        if (_staff) _quickReplies(),
        ChatComposer(
          controller: _text,
          focusNode: _focus,
          attachOpen: _attachOpen,
          uploading: uploading,
          hint: _staff
              ? 'Reply to ${_chat?.userName ?? 'user'}…'
              : 'Type a message...',
          onSend: _sendText,
          onAttachTap: () {
            _focus.unfocus();
            setState(() => _attachOpen = !_attachOpen);
          },
        ),
      ],
    );
  }

  Widget _timeline(bool uploading) {
    final now = DateTime.now();
    final all = <SupportMessage>[
      if (!_staff)
        SupportMessage(
          id: 'welcome',
          senderId: 'support',
          senderName: 'UniEvent Support',
          fromStaff: true,
          type: SupportMessageType.text,
          text:
              'Hi ${widget.greetingName ?? 'there'}! 👋\n'
              'How can we help you today?',
          createdAt: _welcomeAt,
        ),
      ..._messages,
    ];
    final items = SupportLogic.buildTimeline(all, now: now);
    final seen = SupportLogic.seenIds(
      _messages,
      iAmStaff: _staff,
      unreadByOther: _staff
          ? (_chat?.unreadForUser ?? 0)
          : (_chat?.unreadForStaff ?? 0),
    );
    final initial = _initialIds ?? const {};
    final topics = !_staff && _messages.isEmpty;

    // Reverse list: index 0 = newest (bottom).
    final extras = <Widget>[
      if (_typing) const TypingBubble(),
      if (uploading) const _UploadingBubble(),
    ];
    final reversed = items.reversed.toList(growable: false);
    final count = extras.length + reversed.length + (topics ? 1 : 0) + 1;

    return ListView.builder(
      controller: _scroll,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.md,
      ),
      itemCount: count,
      itemBuilder: (context, i) {
        if (topics && i == 0) return _QuickTopics(onTap: _sendText);
        var j = i - (topics ? 1 : 0);
        if (j < extras.length) return extras[extras.length - 1 - j];
        j -= extras.length;
        if (j < reversed.length) {
          final item = reversed[j];
          return switch (item) {
            ChatDayItem(:final label) => ChatDaySeparator(label: label),
            ChatMessageItem(:final message, :final firstInGroup) => ChatBubble(
              key: ValueKey(message.id),
              message: message,
              mine: message.fromStaff == _staff,
              firstInGroup: firstInGroup,
              seen: seen.contains(message.id),
              animate: message.id != 'welcome' && !initial.contains(message.id),
              showSender: _staff && message.fromStaff,
              onImageTap: (url, tag) =>
                  SupportPhotoViewer.open(context, url, tag),
              onOpenMap: _openMap,
            ),
          };
        }
        // Very top: "loading earlier" spinner or the start-of-chat note.
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Center(
            child: _loadingMore
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                : Text(
                    _staff
                        ? 'Conversation with ${_chat?.userName ?? 'user'}'
                        : '🔒 Only you and the support team can see this chat',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.micro.copyWith(
                      color: context.palette.textHint,
                    ),
                  ),
          ),
        );
      },
    );
  }

  /// User view: "resolved" note above the composer.
  Widget _resolvedStrip() {
    final show = !_staff && (_chat?.isResolved ?? false);
    final p = context.palette;
    return AnimatedSize(
      duration: AppMotion.of(context, AppMotion.normal),
      curve: AppMotion.emphasized,
      child: !show
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.page,
                vertical: AppSpacing.sm,
              ),
              color: p.successSoft,
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: AppColors.success,
                  ),
                  AppSpacing.h8,
                  Expanded(
                    child: Text(
                      'Marked as resolved. Send a message to reopen it.',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  /// Staff: one-tap canned replies (fill the box, staff can edit).
  Widget _quickReplies() {
    final p = context.palette;
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 6,
        ),
        itemCount: SupportLogic.staffQuickReplies.length,
        separatorBuilder: (_, _) => AppSpacing.h8,
        itemBuilder: (context, i) {
          final text = SupportLogic.staffQuickReplies[i];
          return ActionChip(
            label: Text(
              text,
              style: AppTextStyles.caption.copyWith(color: p.textPrimary),
            ),
            avatar: const Icon(
              Icons.bolt_rounded,
              size: 16,
              color: AppColors.accent,
            ),
            side: BorderSide(color: p.border),
            backgroundColor: p.surface,
            shape: const StadiumBorder(),
            visualDensity: VisualDensity.compact,
            onPressed: () {
              _text.text = text;
              _text.selection = TextSelection.collapsed(offset: text.length);
              _focus.requestFocus();
            },
          ).animate().fadeIn(delay: (50 * i).ms).slideX(begin: 0.2, end: 0);
        },
      ),
    );
  }
}

/// Grey bubble with a spinner while a photo uploads.
class _UploadingBubble extends StatelessWidget {
  const _UploadingBubble();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(top: AppSpacing.sm),
        width: 160,
        height: 120,
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.6),
            ),
            AppSpacing.v8,
            Text(
              'Sending photo…',
              style: AppTextStyles.caption.copyWith(color: p.textSecondary),
            ),
          ],
        ),
      ).animate().fadeIn().scale(begin: const Offset(0.9, 0.9)),
    );
  }
}

/// Empty chat: one-tap openers. ✨ Chips cascade in.
class _QuickTopics extends StatelessWidget {
  const _QuickTopics({required this.onTap});
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            'Quick start',
            style: AppTextStyles.micro.copyWith(
              color: p.textHint,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          AppSpacing.v8,
          Wrap(
            alignment: WrapAlignment.end,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (var i = 0; i < SupportLogic.quickTopics.length; i++)
                ActionChip(
                      label: Text(
                        SupportLogic.quickTopics[i],
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor: p.primarySoft,
                      side: BorderSide(
                        color: AppColors.primary.withValues(alpha: 0.25),
                      ),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.brPill,
                      ),
                      onPressed: () => onTap(SupportLogic.quickTopics[i]),
                    )
                    .animate()
                    .fadeIn(delay: (300 + 70 * i).ms)
                    .slideY(begin: 0.4, end: 0, curve: Curves.easeOutBack),
            ],
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../logic/support_logic.dart';

/// Things the 📎 menu can do.
enum ChatAttachment { gallery, camera, location, report }

/// Message box at the bottom of a chat (design: rounded field with 📎
/// inside + round indigo send button).
///
/// * Web/desktop: Enter sends, Shift+Enter = new line.
/// * A "850/1000" counter slides in near the limit (red at the limit).
/// * ✨ 📎 turns into ✕ while the menu is open; the send arrow springs in
///   when there is text; a progress ring shows while a photo uploads.
class ChatComposer extends StatefulWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.onSend,
    required this.onAttachTap,
    this.attachOpen = false,
    this.uploading = false,
    this.focusNode,
    this.hint = 'Type a message...',
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onAttachTap;
  final bool attachOpen;
  final bool uploading;
  final FocusNode? focusNode;
  final String hint;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  /// The counter appears from 80% of the limit.
  static const int _counterFrom = SupportLogic.maxMessageLength * 4 ~/ 5;

  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  bool _hasText = false;
  int _length = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
    _focus.onKeyEvent = _onKey;
    _hasText = widget.controller.text.trim().isNotEmpty;
    _length = widget.controller.text.characters.length;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  void _onText() {
    final text = widget.controller.text;
    final has = text.trim().isNotEmpty;
    final length = text.characters.length;
    final counterChanged = length >= _counterFrom || _length >= _counterFrom;
    _length = length;
    if (has != _hasText || counterChanged) setState(() => _hasText = has);
  }

  /// Enter = send (keyboard devices). Shift+Enter = new line.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final enter =
        e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!enter || HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (_hasText) widget.onSend();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = AppMotion.of(context, AppMotion.normal);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.border.withValues(alpha: 0.6))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: p.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: widget.controller,
                          focusNode: _focus,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: SupportLogic.maxMessageLength,
                          textCapitalization: TextCapitalization.sentences,
                          keyboardType: TextInputType.multiline,
                          textInputAction: kIsWeb
                              ? TextInputAction.send
                              : TextInputAction.newline,
                          style: AppTextStyles.body.copyWith(
                            color: p.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: widget.hint,
                            counterText: '',
                            isDense: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.fromLTRB(
                              18,
                              14,
                              4,
                              14,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 2, bottom: 2),
                        child: IconButton(
                          tooltip: widget.attachOpen
                              ? 'Close'
                              : 'Attach photo or location',
                          onPressed: widget.uploading
                              ? null
                              : widget.onAttachTap,
                          icon: AnimatedRotation(
                            turns: widget.attachOpen ? 0.125 : 0,
                            duration: d,
                            curve: AppMotion.emphasized,
                            child: Icon(
                              widget.attachOpen
                                  ? Icons.add_rounded
                                  : Icons.attach_file_rounded,
                              color: widget.attachOpen
                                  ? AppColors.primary
                                  : p.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  AnimatedSize(
                    duration: d,
                    curve: AppMotion.emphasized,
                    alignment: Alignment.topCenter,
                    child: _length >= _counterFrom
                        ? _Counter(length: _length)
                        : const SizedBox(width: double.infinity),
                  ),
                ],
              ),
            ),
          ),
          AppSpacing.h8,
          _SendButton(
            enabled: _hasText && !widget.uploading,
            uploading: widget.uploading,
            onTap: widget.onSend,
          ),
        ],
      ),
    );
  }
}

/// "850/1000" under the text; turns red with a note at the limit.
class _Counter extends StatelessWidget {
  const _Counter({required this.length});
  final int length;

  @override
  Widget build(BuildContext context) {
    const max = SupportLogic.maxMessageLength;
    final full = length >= max;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 16, 8),
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          full ? 'Limit reached · $length/$max' : '$length/$max',
          style: AppTextStyles.caption.copyWith(
            color: full ? AppColors.error : context.palette.textSecondary,
            fontWeight: full ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.enabled,
    required this.uploading,
    required this.onTap,
  });
  final bool enabled;
  final bool uploading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = AppMotion.of(context, AppMotion.normal);
    return Semantics(
      button: true,
      label: 'Send',
      child: Tooltip(
        message: 'Send',
        child: AnimatedScale(
          scale: enabled || uploading ? 1 : 0.88,
          duration: d,
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: d,
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: enabled || uploading
                  ? AppColors.primary
                  : AppColors.primary.withValues(alpha: 0.45),
              shape: BoxShape.circle,
              boxShadow: enabled ? AppShadows.primaryGlow : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: enabled ? onTap : null,
                child: Center(
                  child: uploading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : AnimatedRotation(
                          turns: enabled ? 0 : -0.125,
                          duration: d,
                          curve: AppMotion.emphasized,
                          child: const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The 📎 menu card that floats above the composer (design: Photo
/// Library / Camera / … / Cancel).
///
/// "Document" from the design is replaced by "Report an issue": PDFs
/// would need paid storage (Firebase Storage is Blaze-only, Cloudinary's
/// free plan blocks PDF delivery), while a structured report is what
/// support actually needs.
/// ✨ Grows out of the 📎 corner; rows slide in one by one.
class AttachMenu extends StatelessWidget {
  const AttachMenu({
    super.key,
    required this.onSelect,
    required this.onCancel,
    this.options = const [
      ChatAttachment.gallery,
      ChatAttachment.camera,
      ChatAttachment.location,
      ChatAttachment.report,
    ],
  });

  final ValueChanged<ChatAttachment> onSelect;
  final VoidCallback onCancel;
  final List<ChatAttachment> options;

  static (String, IconData, Color) infoOf(ChatAttachment a) => switch (a) {
    ChatAttachment.gallery => (
      'Photo Library',
      Icons.photo_library_outlined,
      AppColors.primary,
    ),
    ChatAttachment.camera => (
      'Camera',
      Icons.photo_camera_outlined,
      const Color(0xFF0D9488),
    ),
    ChatAttachment.location => (
      'Location',
      Icons.location_on_outlined,
      AppColors.error,
    ),
    ChatAttachment.report => (
      'Report an issue',
      Icons.bug_report_outlined,
      AppColors.accent,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = AppMotion.reduced(context);
    Widget item(int i, ChatAttachment a) {
      final (label, icon, color) = infoOf(a);
      Widget row = InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onSelect(a);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: 13,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
              ),
              AppSpacing.h16,
              Icon(icon, size: 21, color: color),
            ],
          ),
        ),
      );
      if (!reduced) {
        row = row
            .animate()
            .fadeIn(delay: (40 * i).ms, duration: 180.ms)
            .slideX(begin: 0.15, end: 0, delay: (40 * i).ms, duration: 220.ms);
      }
      return row;
    }

    return Material(
      color: p.surface,
      elevation: 0,
      borderRadius: AppRadius.brLg,
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 230,
        decoration: BoxDecoration(
          borderRadius: AppRadius.brLg,
          border: Border.all(color: p.border.withValues(alpha: 0.7)),
          boxShadow: AppShadows.elevated(Theme.of(context).brightness),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < options.length; i++) ...[
              item(i, options[i]),
              Divider(height: 1, color: p.border.withValues(alpha: 0.5)),
            ],
            InkWell(
              onTap: onCancel,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Text(
                  'Cancel',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/event_model.dart';
import '../../../providers/event_form_provider.dart';
import '../logic/event_form_logic.dart';

/// Gallery picker (one or many). Shows a toast on permission errors.
Future<List<XFile>> pickEventImages(BuildContext context, int room) async {
  if (room <= 0) return const [];
  try {
    final picker = ImagePicker();
    if (room == 1) {
      final one = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      return [?one];
    }
    return await picker.pickMultiImage(
      maxWidth: 1600,
      imageQuality: 85,
      limit: room,
    );
  } on PlatformException catch (e) {
    if (context.mounted) {
      context.showToast(
        e.code.contains('denied')
            ? 'Please allow photo access in Settings.'
            : 'Could not open the photo picker.',
        type: ToastType.error,
      );
    }
    return const [];
  }
}

Widget _localOrNetwork(String src, {required bool local, int cache = 300}) {
  if (!local) return AppNetworkImage(url: src, memCacheWidth: cache);
  return kIsWeb
      ? Image.network(src, fit: BoxFit.cover, cacheWidth: cache)
      : Image.file(File(src), fit: BoxFit.cover, cacheWidth: cache);
}

/// Up to 6 images in a row. Long-press + drag to reorder; first = cover.
class EventImageStrip extends StatelessWidget {
  const EventImageStrip({
    super.key,
    required this.images,
    required this.onAdd,
    required this.onRemove,
    required this.onRetry,
    required this.onMove,
    this.tileSize = 104,
  });

  final List<EventImage> images;

  /// Null when the limit is reached.
  final VoidCallback? onAdd;
  final ValueChanged<int> onRemove;
  final ValueChanged<int> onRetry;
  final void Function(int from, int to) onMove;
  final double tileSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final add = onAdd;
    return SizedBox(
      height: tileSize,
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        itemCount: images.length,
        onReorderItem: (a, b) {
          HapticFeedback.selectionClick();
          onMove(a, b);
        },
        proxyDecorator: (child, _, anim) => AnimatedBuilder(
          animation: anim,
          builder: (context, child) => Transform.scale(
            scale: 1 + 0.06 * Curves.easeOut.transform(anim.value),
            child: Material(
              color: Colors.transparent,
              elevation: 8 * anim.value,
              borderRadius: AppRadius.brMd,
              child: child,
            ),
          ),
          child: child,
        ),
        footer: add == null
            ? null
            : Padding(
                padding: EdgeInsets.only(
                  left: images.isEmpty ? 0 : AppSpacing.sm,
                ),
                child: SizedBox.square(
                  dimension: tileSize,
                  child: Semantics(
                    button: true,
                    label: 'Add images',
                    child: AppPressable(
                      onTap: add,
                      child: DottedTile(
                        color: AppColors.primary,
                        background: p.primarySoft,
                        icon: Icons.add_photo_alternate_outlined,
                        label: images.isEmpty ? 'Add Cover' : 'Add',
                      ),
                    ),
                  ),
                ),
              ),
        itemBuilder: (context, i) {
          final img = images[i];
          return ReorderableDelayedDragStartListener(
            key: ValueKey(img.id),
            index: i,
            child:
                Padding(
                      padding: EdgeInsets.only(
                        left: i == 0 ? 0 : AppSpacing.sm,
                      ),
                      child: SizedBox.square(
                        dimension: tileSize,
                        child: _ImageTile(
                          image: img,
                          cover: i == 0,
                          index: i,
                          onRemove: () => onRemove(img.id),
                          onRetry: () => onRetry(img.id),
                        ),
                      ),
                    )
                    .animate()
                    .fadeIn(duration: AppMotion.of(context, AppMotion.normal))
                    .scale(
                      begin: const Offset(0.85, 0.85),
                      curve: Curves.easeOutBack,
                      duration: AppMotion.of(context, AppMotion.normal),
                    ),
          );
        },
      ),
    );
  }
}

class _ImageTile extends StatelessWidget {
  const _ImageTile({
    required this.image,
    required this.cover,
    required this.index,
    required this.onRemove,
    required this.onRetry,
  });

  final EventImage image;
  final bool cover;
  final int index;
  final VoidCallback onRemove;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final state = image.state;
    return Tooltip(
      message: cover ? 'Cover image' : 'Long-press and drag to reorder',
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: AppRadius.brMd,
            child: _localOrNetwork(image.source, local: image.url == null),
          ),
          if (state != EventImageState.done)
            DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                borderRadius: AppRadius.brMd,
              ),
              child: Center(
                child: state == EventImageState.uploading
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Semantics(
                        button: true,
                        label: 'Retry upload ${index + 1}',
                        child: IconButton(
                          onPressed: onRetry,
                          tooltip: 'Retry upload',
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ),
              ),
            ),
          Positioned(
            top: 4,
            right: 4,
            child: Semantics(
              button: true,
              label: 'Remove image ${index + 1}',
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          if (cover)
            Positioned(
              left: 5,
              bottom: 5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Cover',
                  style: AppTextStyles.micro.copyWith(color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One speaker row: photo, name, designation · org, edit / remove.
class SpeakerTile extends StatelessWidget {
  const SpeakerTile({
    super.key,
    required this.speaker,
    this.onEdit,
    this.onRemove,
    this.dragIndex,
  });

  final SpeakerModel speaker;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  /// Shows a drag handle (reorderable list).
  final int? dragIndex;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = speaker;
    final sub = [
      s.designation,
      s.organization,
    ].where((x) => x.trim().isNotEmpty).join(', ');
    final drag = dragIndex;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: AppRadius.brMd,
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          AppAvatar(
            imageUrl: s.photoUrl.isEmpty ? null : s.photoUrl,
            name: s.name,
            size: 44,
          ),
          AppSpacing.h12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (sub.isNotEmpty)
                  Text(
                    sub,
                    style: AppTextStyles.caption.copyWith(
                      color: p.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (onEdit != null)
            IconButton(
              tooltip: 'Edit speaker',
              onPressed: onEdit,
              icon: Icon(Icons.edit_outlined, size: 20, color: p.textSecondary),
            ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove speaker',
              onPressed: onRemove,
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: AppColors.error,
              ),
            ),
          if (drag != null)
            ReorderableDragStartListener(
              index: drag,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Icon(Icons.drag_indicator_rounded, color: p.textHint),
              ),
            ),
        ],
      ),
    );
  }
}

/// Opens the speaker form: dialog on wide screens, bottom sheet on phones.
Future<SpeakerModel?> showSpeakerEditor(
  BuildContext context, {
  required SpeakerModel speaker,
  required bool isNew,
  required Future<String> Function(XFile file) upload,
  required bool wide,
}) {
  final form = SpeakerEditor(speaker: speaker, isNew: isNew, upload: upload);
  if (!wide) {
    return AppBottomSheet.show<SpeakerModel>(
      context,
      title: isNew ? 'Add Speaker' : 'Edit Speaker',
      child: form,
    );
  }
  return showDialog<SpeakerModel>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xxl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xxl,
                AppSpacing.xl,
                AppSpacing.md,
                0,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isNew ? 'Add Speaker' : 'Edit Speaker',
                      style: AppTextStyles.h3.copyWith(
                        color: ctx.palette.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: form,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Speaker form. Photo uploads at once; Save pops the [SpeakerModel].
class SpeakerEditor extends StatefulWidget {
  const SpeakerEditor({
    super.key,
    required this.speaker,
    required this.isNew,
    required this.upload,
  });

  final SpeakerModel speaker;
  final bool isNew;
  final Future<String> Function(XFile file) upload;

  @override
  State<SpeakerEditor> createState() => _SpeakerEditorState();
}

class _SpeakerEditorState extends State<SpeakerEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.speaker.name);
  late final _designation = TextEditingController(
    text: widget.speaker.designation,
  );
  late final _organization = TextEditingController(
    text: widget.speaker.organization,
  );
  late final _topic = TextEditingController(text: widget.speaker.topic);
  late final _bio = TextEditingController(text: widget.speaker.bio);
  late final _linkedin = TextEditingController(text: widget.speaker.linkedin);
  late final _twitter = TextEditingController(text: widget.speaker.twitter);
  late final _website = TextEditingController(text: widget.speaker.website);
  late String _photoUrl = widget.speaker.photoUrl;
  XFile? _localPhoto;
  bool _uploading = false;
  bool _tried = false;

  @override
  void dispose() {
    for (final c in [
      _name,
      _designation,
      _organization,
      _topic,
      _bio,
      _linkedin,
      _twitter,
      _website,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final files = await pickEventImages(context, 1);
    if (files.isEmpty || !mounted) return;
    setState(() {
      _localPhoto = files.first;
      _uploading = true;
    });
    try {
      final url = await widget.upload(files.first);
      if (!mounted) return;
      setState(() => _photoUrl = url);
    } catch (e) {
      if (!mounted) return;
      setState(() => _localPhoto = null);
      context.showToast(e.toString(), type: ToastType.error);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _save() {
    setState(() => _tried = true);
    if (!(_form.currentState?.validate() ?? false)) {
      HapticFeedback.mediumImpact();
      return;
    }
    Navigator.of(context).pop(
      SpeakerModel(
        id: widget.speaker.id,
        name: _name.text.trim(),
        designation: _designation.text.trim(),
        organization: _organization.text.trim(),
        topic: _topic.text.trim(),
        bio: _bio.text.trim(),
        photoUrl: _photoUrl,
        linkedin: EventFormLogic.normalizeUrl(_linkedin.text),
        twitter: EventFormLogic.normalizeUrl(_twitter.text),
        website: EventFormLogic.normalizeUrl(_website.text),
      ),
    );
  }

  Widget _photo() {
    final p = context.palette;
    final local = _localPhoto;
    final Widget inner = local != null
        ? _localOrNetwork(local.path, local: true, cache: 240)
        : _photoUrl.isNotEmpty
        ? AppNetworkImage(url: _photoUrl, memCacheWidth: 240)
        : Icon(Icons.person_outline_rounded, size: 40, color: p.textHint);
    return Center(
      child: Semantics(
        button: true,
        label: 'Speaker photo',
        child: AppPressable(
          onTap: _uploading ? null : _pickPhoto,
          child: SizedBox.square(
            dimension: 92,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: p.surfaceVariant,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: inner,
                ),
                if (_uploading)
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.surface, width: 2),
                    ),
                    child: const Icon(
                      Icons.photo_camera_outlined,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String? url(String? v) => EventFormLogic.urlError(v ?? '');
    return Form(
      key: _form,
      autovalidateMode: _tried
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _photo(),
          AppSpacing.v16,
          AppTextField(
            label: 'Full Name',
            hint: 'e.g. Dr. Arjun Mehta',
            controller: _name,
            isRequired: true,
            maxLength: EventFormLogic.speakerNameMax,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            validator: (v) => EventFormLogic.speakerNameError(v ?? ''),
          ),
          AppSpacing.v12,
          LayoutBuilder(
            builder: (context, c) {
              final a = AppTextField(
                label: 'Designation',
                hint: 'AI Researcher',
                controller: _designation,
                maxLength: EventFormLogic.speakerTextMax,
                textInputAction: TextInputAction.next,
              );
              final b = AppTextField(
                label: 'Organization',
                hint: 'DeepMind',
                controller: _organization,
                maxLength: EventFormLogic.speakerTextMax,
                textInputAction: TextInputAction.next,
              );
              if (c.maxWidth < 440) {
                return Column(children: [a, AppSpacing.v12, b]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: a),
                  AppSpacing.h12,
                  Expanded(child: b),
                ],
              );
            },
          ),
          AppSpacing.v12,
          AppTextField(
            label: 'Talk Topic',
            hint: 'What will they speak about?',
            controller: _topic,
            maxLength: EventFormLogic.speakerTextMax,
            textInputAction: TextInputAction.next,
          ),
          AppSpacing.v12,
          AppTextField(
            label: 'Short Bio',
            controller: _bio,
            maxLength: EventFormLogic.bioMax,
            showCounter: true,
            maxLines: 4,
            minLines: 3,
          ),
          AppSpacing.v12,
          AppTextField(
            label: 'LinkedIn',
            hint: 'linkedin.com/in/…',
            controller: _linkedin,
            prefixIcon: Icons.work_outline_rounded,
            keyboardType: TextInputType.url,
            validator: url,
          ),
          AppSpacing.v12,
          AppTextField(
            label: 'X / Twitter',
            hint: 'x.com/…',
            controller: _twitter,
            prefixIcon: Icons.alternate_email_rounded,
            keyboardType: TextInputType.url,
            validator: url,
          ),
          AppSpacing.v12,
          AppTextField(
            label: 'Website',
            hint: 'example.com',
            controller: _website,
            prefixIcon: Icons.language_rounded,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            validator: url,
          ),
          AppSpacing.v20,
          AppButton(
            label: widget.isNew ? 'Add Speaker' : 'Save Speaker',
            icon: Icons.check_rounded,
            onPressed: _uploading ? null : _save,
          ),
        ],
      ),
    );
  }
}

/// Speakers list + "Add Speaker" (max 10). Reorder with the handle.
class SpeakerListEditor extends StatelessWidget {
  const SpeakerListEditor({
    super.key,
    required this.speakers,
    required this.onAdd,
    required this.onEdit,
    required this.onRemove,
    required this.onMove,
  });

  final List<SpeakerModel> speakers;
  final VoidCallback onAdd;
  final ValueChanged<SpeakerModel> onEdit;
  final ValueChanged<SpeakerModel> onRemove;
  final void Function(int from, int to) onMove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final full = speakers.length >= AppConstants.maxSpeakers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (speakers.isNotEmpty)
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: speakers.length,
            onReorderItem: onMove,
            proxyDecorator: (child, _, anim) => Material(
              color: Colors.transparent,
              elevation: 6 * anim.value,
              borderRadius: AppRadius.brMd,
              child: child,
            ),
            itemBuilder: (context, i) {
              final s = speakers[i];
              return SpeakerTile(
                key: ValueKey(s.id),
                speaker: s,
                dragIndex: speakers.length > 1 ? i : null,
                onEdit: () => onEdit(s),
                onRemove: () => onRemove(s),
              );
            },
          ),
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppMotion.fast),
          child: full
              ? Padding(
                  key: const ValueKey('full'),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Text(
                    'Maximum ${AppConstants.maxSpeakers} speakers',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.caption.copyWith(color: p.textHint),
                  ),
                )
              : OutlinedButton.icon(
                  key: const ValueKey('add'),
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Speaker'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    foregroundColor: AppColors.primary,
                    side: BorderSide(color: p.primarySoft, width: 1.5),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.brMd,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

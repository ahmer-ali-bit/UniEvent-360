import 'package:crop_your_image/crop_your_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/extensions.dart';
import '../../../core/widgets/widgets.dart';

/// Opens the full-screen cropper; returns the square photo (null = cancel).
Future<Uint8List?> cropAvatar(BuildContext context, Uint8List image) =>
    Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AvatarCropScreen(image: image),
      ),
    );

/// Drag / pinch the picked photo inside the circle, then "Use Photo".
class AvatarCropScreen extends StatefulWidget {
  const AvatarCropScreen({super.key, required this.image});

  final Uint8List image;

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  final _controller = CropController();
  bool _ready = false;
  bool _busy = false;

  void _crop() {
    if (!_ready || _busy) return;
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    _controller.crop();
  }

  void _onCropped(CropResult r) {
    if (!mounted) return;
    switch (r) {
      case CropSuccess(:final croppedImage):
        Navigator.of(context).pop(croppedImage);
      case CropFailure():
        setState(() => _busy = false);
        context.showToast(
          'Could not crop this photo. Try another one.',
          type: ToastType.error,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Adjust Photo'),
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Crop(
                image: widget.image,
                controller: _controller,
                aspectRatio: 1,
                withCircleUi: true,
                interactive: true,
                fixCropRect: true,
                initialRectBuilder: InitialRectBuilder.withSizeAndRatio(
                  size: 0.85,
                  aspectRatio: 1,
                ),
                baseColor: Colors.black,
                maskColor: Colors.black.withValues(alpha: 0.65),
                progressIndicator: const CircularProgressIndicator(
                  color: Colors.white,
                ),
                onStatusChanged: (s) {
                  final ready = s == CropStatus.ready;
                  if (ready != _ready && mounted) {
                    setState(() => _ready = ready);
                  }
                },
                onCropped: _onCropped,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.md,
                AppSpacing.page,
                AppSpacing.sm,
              ),
              child: Text(
                'Pinch to zoom · drag to fit your face in the circle',
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(color: Colors.white70),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.sm,
                AppSpacing.page,
                AppSpacing.lg,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white38),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  AppSpacing.h12,
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _ready && !_busy ? _crop : null,
                      icon: _busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded),
                      label: const Text('Use Photo'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

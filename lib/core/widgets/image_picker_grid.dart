import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../utils/extensions.dart';
import 'app_network_image.dart';

/// Grid of selected images (local file paths or https URLs) + an "Add" tile.
/// Picking/compressing is done by the caller (service), this widget is UI only.
class ImagePickerGrid extends StatelessWidget {
  const ImagePickerGrid({
    super.key,
    required this.images,
    required this.onAdd,
    required this.onRemove,
    this.max = 5,
    this.label,
    this.helper,
    this.uploadingIndexes = const {},
  });

  /// Each item is either an `https://…` URL or a local file path.
  final List<String> images;
  final VoidCallback? onAdd;
  final ValueChanged<int> onRemove;
  final int max;
  final String? label;
  final String? helper;

  /// Indexes currently uploading (show a spinner overlay).
  final Set<int> uploadingIndexes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final canAdd = images.length < max && onAdd != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  label!,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: p.textPrimary,
                  ),
                ),
              ),
              Text(
                '${images.length}/$max',
                style: AppTextStyles.caption.copyWith(color: p.textHint),
              ),
            ],
          ),
          AppSpacing.v8,
        ],
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 500 ? 5 : 3;
            return GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: AppSpacing.sm,
              mainAxisSpacing: AppSpacing.sm,
              children: [
                for (var i = 0; i < images.length; i++) _tile(context, i),
                if (canAdd)
                  InkWell(
                    onTap: onAdd,
                    borderRadius: AppRadius.brMd,
                    child: DottedTile(
                      color: AppColors.primary,
                      background: p.primarySoft,
                    ),
                  ),
              ],
            );
          },
        ),
        if (helper != null) ...[
          AppSpacing.v8,
          Text(
            helper!,
            style: AppTextStyles.caption.copyWith(color: p.textSecondary),
          ),
        ],
      ],
    );
  }

  Widget _tile(BuildContext context, int i) {
    final src = images[i];
    final isUrl = src.startsWith('http');
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: AppRadius.brMd,
          child: isUrl
              ? AppNetworkImage(url: src, memCacheWidth: 300)
              : kIsWeb
              // On web, picked images are blob: URLs (no file system).
              ? Image.network(
                  src,
                  fit: BoxFit.cover,
                  cacheWidth: 300,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.broken_image_outlined),
                )
              : Image.file(
                  File(src),
                  fit: BoxFit.cover,
                  cacheWidth: 300,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.broken_image_outlined),
                ),
        ),
        if (uploadingIndexes.contains(i))
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.4),
              borderRadius: AppRadius.brMd,
            ),
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        Positioned(
          top: 4,
          right: 4,
          child: Semantics(
            button: true,
            label: 'Remove image ${i + 1}',
            child: GestureDetector(
              onTap: () => onRemove(i),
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
        if (i == 0)
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'Cover',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Dashed "add photo" tile.
class DottedTile extends StatelessWidget {
  const DottedTile({
    super.key,
    required this.color,
    required this.background,
    this.icon = Icons.add_a_photo_outlined,
    this.label = 'Add',
  });
  final Color color;
  final Color background;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(color: color.withValues(alpha: 0.6)),
      child: Container(
        decoration: BoxDecoration(
          color: background,
          borderRadius: AppRadius.brMd,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 4),
            Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppRadius.md),
        ),
      );
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) => old.color != color;
}

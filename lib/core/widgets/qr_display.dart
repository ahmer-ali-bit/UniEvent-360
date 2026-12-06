import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';

/// White QR card. Always black-on-white (even in dark mode) so scanners read it.
/// Size adapts to the available width (max [maxSize]).
class QrDisplay extends StatelessWidget {
  const QrDisplay({
    super.key,
    required this.data,
    this.maxSize = 240,
    this.dimmed = false,
    this.overlayLabel,
  });
  final String data;
  final double maxSize;

  /// Used / cancelled / expired tickets: greyed with a label on top.
  final bool dimmed;
  final String? overlayLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = (c.maxWidth.isFinite ? c.maxWidth - 32 : maxSize).clamp(
          120.0,
          maxSize,
        );
        return Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: AppRadius.brLg,
              boxShadow: AppShadows.card(Theme.of(context).brightness),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: dimmed ? 0.18 : 1,
                  child: QrImageView(
                    data: data,
                    size: size,
                    version: QrVersions.auto,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Color(0xFF0F172A),
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Color(0xFF0F172A),
                    ),
                    semanticsLabel: 'Ticket QR code',
                  ),
                ),
                if (dimmed && overlayLabel != null)
                  Transform.rotate(
                    angle: -0.25,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.error, width: 2.5),
                        borderRadius: AppRadius.brSm,
                      ),
                      child: Text(
                        overlayLabel!.toUpperCase(),
                        style: const TextStyle(
                          color: AppColors.error,
                          fontWeight: FontWeight.w800,
                          fontSize: 22,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

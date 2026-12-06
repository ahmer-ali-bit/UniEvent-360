import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unievent_360/core/theme/app_colors.dart';

/// Draws the UniEvent 360 launcher icon + splash logo (same mark as
/// `BrandMark`: indigo → purple gradient + white ticket icon).
///
/// Run once from the project root:
///   flutter test tool/brand/brand_assets_test.dart
/// Then: dart run flutter_launcher_icons && dart run flutter_native_splash:create
const _size = 1024.0;

void main() {
  testWidgets('writes assets/branding PNGs', (tester) async {
    await tester.runAsync(() async {
      final font = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
      await (FontLoader('MaterialIcons')..addFont(Future.value(font))).load();

      Directory('assets/branding').createSync(recursive: true);
      // Store icon: full-bleed gradient, no transparency (iOS rule).
      await _save('assets/branding/app_icon.png', (c) {
        c.drawRect(
          const Rect.fromLTWH(0, 0, _size, _size),
          Paint()
            ..shader = AppColors.primaryGradient.createShader(
              const Rect.fromLTWH(0, 0, _size, _size),
            ),
        );
        _ticket(c, 0.56);
      });
      // Adaptive-icon foreground + splash logo: white mark on transparent,
      // small enough for the Android safe zone / Android 12 splash circle.
      await _save('assets/branding/app_logo.png', (c) => _ticket(c, 0.44));
    });

    expect(File('assets/branding/app_icon.png').existsSync(), isTrue);
    expect(File('assets/branding/app_logo.png').existsSync(), isTrue);
  });
}

void _ticket(Canvas c, double scale) {
  final icon = Icons.confirmation_number_rounded;
  final tp = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontFamily: icon.fontFamily,
        fontSize: _size * scale,
        color: Colors.white,
        height: 1,
      ),
    ),
  )..layout();
  tp.paint(c, Offset((_size - tp.width) / 2, (_size - tp.height) / 2));
}

Future<void> _save(String path, void Function(Canvas c) draw) async {
  final rec = ui.PictureRecorder();
  draw(Canvas(rec));
  final img = await rec.endRecording().toImage(_size.toInt(), _size.toInt());
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(png!.buffer.asUint8List());
}

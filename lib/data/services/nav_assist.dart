import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Hands-free help while navigating: spoken turn instructions (free,
/// on-device text-to-speech — no API) and the screen stays on.
/// Never throws (unsupported browser = silent).
class NavAssist {
  NavAssist();

  FlutterTts? _engine;
  bool _configured = false;

  FlutterTts get _tts => _engine ??= FlutterTts();

  /// Navigation started → keep the screen on + prepare the voice.
  Future<void> begin() async {
    await _safe(WakelockPlus.enable);
    if (_configured) return;
    _configured = true;
    await _safe(() async {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(kIsWeb ? 1.0 : 0.5);
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await _tts.setSharedInstance(true);
        // Music / other apps get quieter while we speak.
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
            IosTextToSpeechAudioCategoryOptions.duckOthers,
          ],
          IosTextToSpeechAudioMode.voicePrompt,
        );
      }
    });
  }

  /// Speaks [text] (cuts off the previous line).
  Future<void> say(String text) => _safe(() async {
    await _tts.stop();
    await _tts.speak(text);
  });

  Future<void> silence() => _safe(() async => _engine?.stop());

  /// Navigation ended → normal screen timeout again.
  Future<void> end() async {
    await silence();
    await _safe(WakelockPlus.disable);
  }

  static Future<void> _safe(Future<void> Function() run) async {
    try {
      await run();
    } catch (_) {
      // Voice / wakelock are extras — navigation works without them.
    }
  }
}

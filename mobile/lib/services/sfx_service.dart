import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Lightweight sound effects player for child milestones and quiz feedback.
/// Silently no-ops in widget/unit tests and gracefully ignores audio errors.
abstract final class SfxService {
  static AudioPlayer? _player;
  static bool enabled = true;

  static bool get _canPlay {
    if (!enabled) return false;
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    return !bindingName.contains('Test');
  }

  static Future<void> _play(String fileName) async {
    if (!_canPlay) return;
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.play(
        AssetSource('sfx/$fileName'),
        mode: kIsWeb ? PlayerMode.mediaPlayer : PlayerMode.lowLatency,
      );
    } catch (error) {
      debugPrint('Koini SFX ($fileName): $error');
    }
  }

  static void coin() => _play('coin.wav');
  static void correct() => _play('correct.wav');
  static void wrong() => _play('wrong.wav');
  static void celebrate() => _play('celebrate.wav');
}

import 'dart:async';
import 'dart:io' show Platform;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vibration/vibration.dart';

import '../../shared/state/settings_controller.dart';
import 'scan_notice.dart';

/// The legacy app's three feedback signals (App.xaml.cs `VibratePattern*`):
/// its own sound plus a fixed vibration rhythm, so the handheld sounds and
/// feels exactly as operators are used to.
enum FeedbackSignal {
  /// Row added or document posted (legacy `VibratePattern`).
  success('audio/success.mp3', [0, 300, 100, 80]),

  /// Row added but it still needs its bin (legacy `VibratePatternBinMissing`).
  binMissing('audio/fail.mp3', [0, 300, 50, 80, 50, 80]),

  /// Scan or posting failed (legacy `VibratePatternFailed`, with 300 ms
  /// pulses instead of 80 ms so errors are hard to miss).
  failed('audio/fail.mp3', [0, 300, 50, 300, 50, 300]);

  const FeedbackSignal(this.sound, this.pattern);

  /// Asset path, relative to `assets/`.
  final String sound;

  /// Vibration rhythm in ms: wait, on, wait, on, …
  final List<int> pattern;

  static FeedbackSignal? forTone(ScanTone tone) => switch (tone) {
        ScanTone.success => success,
        ScanTone.warning => binMissing,
        ScanTone.error => failed,
        ScanTone.info => null,
      };
}

/// Haptic and audible confirmation for scans, honouring user settings.
class ScanFeedback {
  const ScanFeedback({required this.haptics, required this.sound});

  final bool haptics;
  final bool sound;

  /// Loads the sounds so the first scan plays without delay.
  static Future<void> preload() => _Device.preload();

  Future<void> play(ScanTone tone) {
    final s = FeedbackSignal.forTone(tone);
    if (s != null) return signal(s);
    // Info scans only open a sheet: a light tick, as before.
    if (sound) SystemSound.play(SystemSoundType.click);
    return haptics ? HapticFeedback.selectionClick() : Future.value();
  }

  Future<void> signal(FeedbackSignal s) async {
    if (!_Device.supported) return _fallback(s);
    await Future.wait([
      if (sound) _Device.sound(s.sound),
      if (haptics) _Device.vibrate(s.pattern),
    ]);
  }

  /// Desktop builds and widget tests have no vibrator or audio plugin.
  Future<void> _fallback(FeedbackSignal s) async {
    final ok = s == FeedbackSignal.success;
    if (sound) SystemSound.play(ok ? SystemSoundType.click : SystemSoundType.alert);
    if (haptics) await (ok ? HapticFeedback.lightImpact() : HapticFeedback.heavyImpact());
  }
}

/// Phone audio and vibrator. Failures are logged, never thrown: feedback
/// must not break a scan.
abstract final class _Device {
  static final supported = !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static final _players = <String, Future<AudioPlayer>>{};
  static Future<bool>? _hasVibrator;

  static Future<void> preload() async {
    if (!supported) return;
    for (final s in FeedbackSignal.values.map((s) => s.sound).toSet()) {
      await _guard(() => _player(s));
    }
  }

  static Future<void> sound(String asset) => _guard(() async {
        final player = await _player(asset);
        await player.stop();
        await player.resume();
      });

  static Future<void> vibrate(List<int> pattern) => _guard(() async {
        if (!await (_hasVibrator ??= Vibration.hasVibrator())) return;
        await Vibration.vibrate(pattern: pattern);
      });

  /// One player per sound, loaded once and shared by concurrent callers.
  static Future<AudioPlayer> _player(String asset) async {
    final loading = _players[asset] ??= _load(asset);
    try {
      return await loading;
    } catch (_) {
      _players.remove(asset); // retry on the next scan
      rethrow;
    }
  }

  static Future<AudioPlayer> _load(String asset) async {
    final p = AudioPlayer();
    // Play over the user's other audio instead of pausing it.
    await p.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
    // Keep the source after it finishes so it can be replayed.
    await p.setReleaseMode(ReleaseMode.stop);
    await p.setSource(AssetSource(asset));
    return p;
  }

  static Future<void> _guard(Future<void> Function() run) async {
    try {
      await run();
    } catch (e) {
      debugPrint('Scan feedback unavailable: $e');
    }
  }
}

final scanFeedbackProvider = Provider<ScanFeedback>((ref) {
  final s = ref.watch(settingsProvider);
  return ScanFeedback(haptics: s.hapticFeedback, sound: s.audibleFeedback);
});

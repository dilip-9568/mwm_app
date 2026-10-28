import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/state/settings_controller.dart';
import 'scan_notice.dart';

/// Haptic and audible confirmation for scans, honouring user settings.
class ScanFeedback {
  const ScanFeedback({required this.haptics, required this.sound});

  final bool haptics;
  final bool sound;

  Future<void> play(ScanTone tone) async {
    if (sound) {
      SystemSound.play(
        tone == ScanTone.error || tone == ScanTone.warning ? SystemSoundType.alert : SystemSoundType.click,
      );
    }
    if (!haptics) return;
    switch (tone) {
      case ScanTone.success:
        await HapticFeedback.lightImpact();
      case ScanTone.info:
        await HapticFeedback.selectionClick();
      case ScanTone.warning:
        await HapticFeedback.mediumImpact();
      case ScanTone.error:
        await HapticFeedback.heavyImpact();
        await Future<void>.delayed(const Duration(milliseconds: 110));
        await HapticFeedback.heavyImpact();
    }
  }
}

final scanFeedbackProvider = Provider<ScanFeedback>((ref) {
  final s = ref.watch(settingsProvider);
  return ScanFeedback(haptics: s.hapticFeedback, sound: s.audibleFeedback);
});

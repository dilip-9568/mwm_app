import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/scan_feedback.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';

void main() {
  test('scan tones use the legacy app sounds and vibration rhythms', () {
    // Values from the legacy App.xaml.cs VibratePattern* methods.
    expect(FeedbackSignal.forTone(ScanTone.success), FeedbackSignal.success);
    expect(FeedbackSignal.success.sound, 'audio/success.mp3');
    expect(FeedbackSignal.success.pattern, [0, 300, 100, 80]);

    expect(FeedbackSignal.forTone(ScanTone.warning), FeedbackSignal.binMissing);
    expect(FeedbackSignal.binMissing.sound, 'audio/fail.mp3');
    expect(FeedbackSignal.binMissing.pattern, [0, 300, 50, 80, 50, 80]);

    expect(FeedbackSignal.forTone(ScanTone.error), FeedbackSignal.failed);
    expect(FeedbackSignal.failed.sound, 'audio/fail.mp3');
    // Errors use 300 ms pulses (legacy used 80 ms) so they are hard to miss.
    expect(FeedbackSignal.failed.pattern, [0, 300, 50, 300, 50, 300]);

    expect(FeedbackSignal.forTone(ScanTone.info), isNull);
  });
}

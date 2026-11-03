import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'scan_notice.dart';

/// "Next scan is info" switch behind the app-bar scanner icon, after the
/// legacy terminal's barcode-info title icon (F3). While armed, the next
/// scan on any screen only shows barcode details and books nothing; the
/// switch then falls back off by itself.
class InfoScanController extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;

  /// Disarms and reports whether the scan being handled is an info scan.
  bool consume() {
    final armed = state;
    if (armed) state = false;
    return armed;
  }
}

final infoScanProvider = NotifierProvider.autoDispose<InfoScanController, bool>(InfoScanController.new);

/// Outcome of the latest scan, so the app-bar scanner icon can flash it.
typedef ScanPulse = ({ScanTone? tone, int seq});

class ScanPulseController extends Notifier<ScanPulse> {
  @override
  ScanPulse build() => (tone: null, seq: 0);

  void record(ScanTone tone) => state = (tone: tone, seq: state.seq + 1);
}

final scanPulseProvider = NotifierProvider.autoDispose<ScanPulseController, ScanPulse>(ScanPulseController.new);

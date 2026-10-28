import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Abstraction over the barcode input source.
///
/// Phase 1 ships [SimulatedScannerService], which receives manual entry,
/// keyboard-wedge input from the focused scan field and the demo Scan
/// button. A hardware implementation (e.g. a Honeywell or Zebra
/// DataWedge intent receiver over a platform channel) can implement this
/// interface and be swapped in via [scannerServiceProvider] without
/// touching any screen.
abstract interface class ScannerService {
  /// Raw barcode strings, one event per scan.
  Stream<String> get scans;

  /// True when backed by physical scanner hardware.
  bool get isHardware;

  /// Feed a barcode into the stream (manual entry, wedge input or demo).
  void submit(String raw);

  void dispose();
}

class SimulatedScannerService implements ScannerService {
  final _controller = StreamController<String>.broadcast();

  @override
  Stream<String> get scans => _controller.stream;

  @override
  bool get isHardware => false;

  @override
  void submit(String raw) {
    final value = raw.trim();
    if (value.isEmpty || _controller.isClosed) return;
    _controller.add(raw);
  }

  @override
  void dispose() => _controller.close();
}

final scannerServiceProvider = Provider<ScannerService>((ref) {
  final service = SimulatedScannerService();
  ref.onDispose(service.dispose);
  return service;
});

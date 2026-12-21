import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/app_settings.dart';
import '../utilities/sap_trace.dart';
import '../../shared/state/settings_controller.dart';

/// Abstraction over the barcode input source.
///
/// [KeyboardScannerService] receives manual entry, keyboard-wedge input
/// from the focused scan field and camera scans.
/// [HardwareScannerService] drives the built-in scan engine of Honeywell
/// handhelds: side-key scans arrive on [scans] and F2 fires the imager
/// (no camera). [scannerServiceProvider] picks one from the settings.
abstract interface class ScannerService {
  /// Raw barcode strings, one event per scan.
  Stream<String> get scans;

  /// True when backed by physical scanner hardware that [trigger] can fire.
  bool get isHardware;

  /// Feed a barcode into the stream (manual entry, wedge input or camera).
  void submit(String raw);

  /// Soft trigger: starts a scan on the device's scan engine, like pressing
  /// the side key. Returns false when no scan engine is available.
  Future<bool> trigger();

  void dispose();
}

class KeyboardScannerService implements ScannerService {
  final _controller = StreamController<String>.broadcast();

  @override
  Stream<String> get scans => _controller.stream;

  @override
  bool get isHardware => false;

  @override
  void submit(String raw) {
    final value = raw.trim();
    if (value.isEmpty || _controller.isClosed) return;
    SapTrace.event('SCAN', '${isHardware ? 'scanner' : 'typed/camera'} "${SapTrace.oneLine(value, 120)}" screen=${SapTrace.screen}');
    _controller.add(raw);
  }

  @override
  Future<bool> trigger() async => false;

  @override
  void dispose() => _controller.close();
}

/// Honeywell scan engine over the `cit_mwm/scanner` platform channel
/// (android/app/src/main/kotlin/.../HardwareScanner.kt). Scans from the side
/// key and from [trigger] both arrive on [scans]; manual entry still works.
class HardwareScannerService extends KeyboardScannerService {
  HardwareScannerService(this.type) {
    _native = _events.receiveBroadcastStream().listen(
      (e) {
        if (e is String) submit(e);
      },
      onError: (Object _) {},
    );
    _available = _open();
  }

  final ScannerType type;

  static const _methods = MethodChannel('cit_mwm/scanner');
  static const _events = EventChannel('cit_mwm/scanner/scans');

  StreamSubscription<dynamic>? _native;
  late final Future<bool> _available;

  Future<bool> _open() async {
    try {
      return await _methods.invokeMethod<bool>('open', {'type': type.name}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  bool get isHardware => true;

  @override
  Future<bool> trigger() async {
    if (!await _available) return false;
    try {
      return await _methods.invokeMethod<bool>('trigger', {'start': true}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  void dispose() {
    _native?.cancel();
    _methods.invokeMethod<void>('close').catchError((Object _) {});
    super.dispose();
  }
}

/// The built-in scan engine found on this device (Honeywell), or
/// null on phones, emulators, tests and other platforms.
final detectedScannerProvider = FutureProvider<ScannerType?>((ref) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    final name = await HardwareScannerService._methods.invokeMethod<String>('detect');
    return ScannerType.values.asNameMap()[name];
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
});

/// Honeywell chosen in settings wins; otherwise a detected built-in scanner
/// is used automatically. Without hardware: keyboard / camera input.
final scannerServiceProvider = Provider<ScannerService>((ref) {
  final chosen = ref.watch(settingsProvider.select((s) => s.scannerType));
  final onAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final type = switch (chosen) {
    ScannerType.honeywell => onAndroid ? chosen : null,
    _ => ref.watch(detectedScannerProvider).value,
  };
  final ScannerService service = type == null ? KeyboardScannerService() : HardwareScannerService(type);
  ref.onDispose(service.dispose);
  return service;
});

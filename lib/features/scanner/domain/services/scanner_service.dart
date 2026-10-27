/// Abstract scanner service interface.
/// This is implemented separately for different Honeywell scanner models.
/// The actual implementation will be determined based on:
/// - Honeywell device model
/// - Android version
/// - Scanner integration method (Intent, Wedge, SDK)
abstract class ScannerService {
  /// Initialize scanner with device-specific configuration
  Future<void> initialize();

  /// Start listening for barcode scans
  Future<void> startListening(Function(String) onBarcodeScanned);

  /// Stop listening for barcode scans
  Future<void> stopListening();

  /// Check if scanner is available/initialized
  Future<bool> isScannerAvailable();

  /// Clean up resources
  Future<void> dispose();
}

/// Mock implementation for development
class MockScannerService implements ScannerService {
  bool _isInitialized = false;

  @override
  Future<void> initialize() async {
    await Future.delayed(const Duration(milliseconds: 500));
    _isInitialized = true;
  }

  @override
  Future<void> startListening(Function(String) onBarcodeScanned) async {
    if (!_isInitialized) throw Exception('Scanner not initialized');
  }

  @override
  Future<void> stopListening() async {
    // no-op
  }

  @override
  Future<bool> isScannerAvailable() async {
    return _isInitialized;
  }

  @override
  Future<void> dispose() async {
    await stopListening();
    _isInitialized = false;
  }
}

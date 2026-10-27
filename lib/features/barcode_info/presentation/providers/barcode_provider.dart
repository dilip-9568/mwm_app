import 'package:flutter/foundation.dart';
import '../../data/models/barcode_model.dart';
import '../../data/services/mock_barcode_service.dart';

class BarcodeProvider extends ChangeNotifier {
  final _service = MockBarcodeService();

  BarcodeInfo? _lastScannedBarcode;
  bool _isLoading = false;
  String? _error;
  String? _successMessage;

  BarcodeInfo? get lastScannedBarcode => _lastScannedBarcode;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get successMessage => _successMessage;

  Future<void> scanBarcode(String barcode) async {
    _isLoading = true;
    _error = null;
    _successMessage = null;
    notifyListeners();

    try {
      final info = await _service.scanBarcode(barcode);

      if (info != null) {
        _lastScannedBarcode = info;
        _successMessage = 'Barcode found!';
        _error = null;
      } else {
        _lastScannedBarcode = null;
        _error = 'Barcode not found in system';
      }
    } catch (e) {
      _error = 'Error scanning barcode: $e';
      _lastScannedBarcode = null;
    }

    _isLoading = false;
    notifyListeners();
  }

  void clearScan() {
    _lastScannedBarcode = null;
    _error = null;
    _successMessage = null;
    notifyListeners();
  }
}

import 'package:flutter/foundation.dart';
import '../../data/models/stock_transfer_request_model.dart';
import '../../data/services/mock_stock_transfer_request_service.dart';

class StockTransferRequestProvider extends ChangeNotifier {
  final _service = MockStockTransferRequestService();

  List<StockTransferRequest> _requests = [];
  bool _isLoading = false;
  String? _error;

  // Form state
  int _currentStep = 0; // 0=product, 1=qty, 2=from, 3=to, 4=review
  String? _selectedProductBarcode;
  String? _selectedProductName;
  int? _transferQuantity;
  String? _selectedFromBin;
  String? _selectedToBin;
  String? _notes;
  bool _requestCreated = false;

  List<StockTransferRequest> get requests => _requests;
  bool get isLoading => _isLoading;
  String? get error => _error;

  int get currentStep => _currentStep;
  String? get selectedProductBarcode => _selectedProductBarcode;
  String? get selectedProductName => _selectedProductName;
  int? get transferQuantity => _transferQuantity;
  String? get selectedFromBin => _selectedFromBin;
  String? get selectedToBin => _selectedToBin;
  String? get notes => _notes;
  bool get requestCreated => _requestCreated;

  String get stepTitle {
    const titles = [
      'Select Product',
      'Enter Quantity',
      'Select Source Bin',
      'Select Destination Bin',
      'Review Request'
    ];
    return titles[_currentStep];
  }

  bool get canProceedToNextStep {
    switch (_currentStep) {
      case 0:
        return _selectedProductBarcode != null;
      case 1:
        return _transferQuantity != null && _transferQuantity! > 0;
      case 2:
        return _selectedFromBin != null;
      case 3:
        return _selectedToBin != null && _selectedToBin != _selectedFromBin;
      case 4:
        return true;
      default:
        return false;
    }
  }

  Future<void> loadRequests() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _requests = await _service.getAllRequests();
      _error = null;
    } catch (e) {
      _error = 'Failed to load requests: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  void selectProduct(String barcode, String productName) {
    _selectedProductBarcode = barcode;
    _selectedProductName = productName;
    _error = null;
    notifyListeners();
  }

  void setQuantity(int quantity) {
    if (quantity > 0) {
      _transferQuantity = quantity;
      _error = null;
    } else {
      _error = 'Quantity must be greater than 0';
    }
    notifyListeners();
  }

  void selectFromBin(String bin) {
    _selectedFromBin = bin;
    _error = null;
    notifyListeners();
  }

  void selectToBin(String bin) {
    if (bin == _selectedFromBin) {
      _error = 'Destination must be different from source';
    } else {
      _selectedToBin = bin;
      _error = null;
    }
    notifyListeners();
  }

  void setNotes(String? notes) {
    _notes = notes;
    notifyListeners();
  }

  void nextStep() {
    if (canProceedToNextStep && _currentStep < 4) {
      _currentStep++;
      _error = null;
      notifyListeners();
    }
  }

  void previousStep() {
    if (_currentStep > 0) {
      _currentStep--;
      _error = null;
      notifyListeners();
    }
  }

  Future<bool> submitRequest() async {
    if (_selectedProductBarcode == null ||
        _selectedProductName == null ||
        _transferQuantity == null ||
        _selectedFromBin == null ||
        _selectedToBin == null) {
      _error = 'Missing required information';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success = await _service.createTransferRequest(
        productName: _selectedProductName!,
        barcode: _selectedProductBarcode!,
        quantity: _transferQuantity!,
        unit: 'pcs', // Can be made configurable
        sourceBin: _selectedFromBin!,
        destinationBin: _selectedToBin!,
        notes: _notes,
      );

      if (success) {
        _requestCreated = true;
        await loadRequests();
      } else {
        _error = 'Failed to create request';
      }

      return success;
    } catch (e) {
      _error = 'Failed to create request: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void resetForm() {
    _currentStep = 0;
    _selectedProductBarcode = null;
    _selectedProductName = null;
    _transferQuantity = null;
    _selectedFromBin = null;
    _selectedToBin = null;
    _notes = null;
    _error = null;
    _requestCreated = false;
    notifyListeners();
  }

  Future<bool> approveRequest(String requestId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success = await _service.approveRequest(requestId);
      if (success) {
        await loadRequests();
      } else {
        _error = 'Failed to approve request';
      }
      return success;
    } catch (e) {
      _error = 'Error: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> rejectRequest(String requestId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success = await _service.rejectRequest(requestId);
      if (success) {
        await loadRequests();
      } else {
        _error = 'Failed to reject request';
      }
      return success;
    } catch (e) {
      _error = 'Error: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  double get progressPercent => ((_currentStep + 1) / 5) * 100;
}

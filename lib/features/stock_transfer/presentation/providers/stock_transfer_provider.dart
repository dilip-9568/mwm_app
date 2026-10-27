import 'package:flutter/foundation.dart';
import '../../data/models/stock_transfer_model.dart';
import '../../data/services/mock_stock_transfer_service.dart';

class StockTransferProvider extends ChangeNotifier {
  final _service = MockStockTransferService();

  // Workflow state
  int _currentStep = 0; // 0=select source bin, 1=select product, 2=qty, 3=dest bin, 4=review
  String? _selectedSourceBin;
  String? _selectedProductBarcode;
  int? _transferQuantity;
  String? _selectedDestinationBin;
  String? _error;
  bool _isLoading = false;
  bool _transferComplete = false;

  // Available data
  List<BinStock> _availableStock = [];
  WarehouseStock? _productStock;
  List<StockTransferItem> _recentTransfers = [];

  // Getters
  int get currentStep => _currentStep;
  String? get selectedSourceBin => _selectedSourceBin;
  String? get selectedProductBarcode => _selectedProductBarcode;
  int? get transferQuantity => _transferQuantity;
  String? get selectedDestinationBin => _selectedDestinationBin;
  String? get error => _error;
  bool get isLoading => _isLoading;
  bool get transferComplete => _transferComplete;
  List<BinStock> get availableStock => _availableStock;
  WarehouseStock? get productStock => _productStock;
  List<StockTransferItem> get recentTransfers => _recentTransfers;

  // Computed properties
  String get stepTitle {
    const titles = [
      'Select Source Bin',
      'Select Product',
      'Enter Transfer Quantity',
      'Select Destination Bin',
      'Review & Confirm'
    ];
    return titles[_currentStep];
  }

  int? get sourceStockQuantity {
    if (_selectedProductBarcode == null || _selectedSourceBin == null) {
      return null;
    }
    final stock = _availableStock.firstWhere(
      (s) =>
          s.barcode == _selectedProductBarcode &&
          s.binLocation == _selectedSourceBin,
      orElse: () => BinStock(
        binLocation: '',
        productName: '',
        barcode: '',
        quantity: 0,
        unit: '',
      ),
    );
    return stock.quantity > 0 ? stock.quantity : null;
  }

  bool get canProceedToNextStep {
    switch (_currentStep) {
      case 0:
        return _selectedSourceBin != null;
      case 1:
        return _selectedProductBarcode != null;
      case 2:
        return _transferQuantity != null &&
            _transferQuantity! > 0 &&
            _transferQuantity! <= (sourceStockQuantity ?? 0);
      case 3:
        return _selectedDestinationBin != null &&
            _selectedDestinationBin != _selectedSourceBin;
      case 4:
        return true;
      default:
        return false;
    }
  }

  // Load initial data
  Future<void> loadAvailableStock() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _availableStock = await _service.getAvailableStock();
      _recentTransfers = await _service.getRecentTransfers();
      _error = null;
    } catch (e) {
      _error = 'Failed to load stock: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  // Step navigation
  void selectSourceBin(String bin) {
    _selectedSourceBin = bin;
    _error = null;
    notifyListeners();
  }

  Future<void> selectProduct(String barcode) async {
    _selectedProductBarcode = barcode;
    _error = null;

    try {
      _productStock = await _service.getProductStock(barcode);
    } catch (e) {
      _error = 'Failed to load product stock: $e';
    }

    notifyListeners();
  }

  void setTransferQuantity(int quantity) {
    if (quantity > 0 && quantity <= (sourceStockQuantity ?? 0)) {
      _transferQuantity = quantity;
      _error = null;
    } else {
      _error = 'Invalid quantity. Available: ${sourceStockQuantity ?? 0}';
    }
    notifyListeners();
  }

  void selectDestinationBin(String bin) {
    if (bin == _selectedSourceBin) {
      _error = 'Destination must be different from source bin';
    } else {
      _selectedDestinationBin = bin;
      _error = null;
    }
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

  Future<bool> confirmTransfer() async {
    if (_selectedProductBarcode == null ||
        _selectedSourceBin == null ||
        _transferQuantity == null ||
        _selectedDestinationBin == null) {
      _error = 'Missing required transfer information';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success = await _service.transferStock(
        barcode: _selectedProductBarcode!,
        sourceBin: _selectedSourceBin!,
        destinationBin: _selectedDestinationBin!,
        quantity: _transferQuantity!,
      );

      if (success) {
        _transferComplete = true;
        // Reload stock after transfer
        await loadAvailableStock();
      } else {
        _error = 'Transfer failed. Insufficient stock in source bin.';
      }

      return success;
    } catch (e) {
      _error = 'Failed to complete transfer: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void resetTransfer() {
    _currentStep = 0;
    _selectedSourceBin = null;
    _selectedProductBarcode = null;
    _transferQuantity = null;
    _selectedDestinationBin = null;
    _error = null;
    _transferComplete = false;
    _productStock = null;
    notifyListeners();
  }
}

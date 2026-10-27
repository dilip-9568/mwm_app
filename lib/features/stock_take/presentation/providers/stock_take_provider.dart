import 'package:flutter/foundation.dart';
import '../../data/models/stock_take_model.dart';
import '../../data/services/mock_stock_take_service.dart';

class StockTakeProvider extends ChangeNotifier {
  final _service = MockStockTakeService();

  List<StockTake> _stockTakes = [];
  bool _isLoading = false;
  String? _error;

  StockTake? _currentStockTake;
  int _currentItemIndex = 0;
  String? _scannedBarcode;
  int? _countedQuantity;
  bool _stockTakeCompleted = false;

  List<StockTake> get stockTakes => _stockTakes;
  bool get isLoading => _isLoading;
  String? get error => _error;

  StockTake? get currentStockTake => _currentStockTake;
  int get currentItemIndex => _currentItemIndex;
  StockTakeItem? get currentItem => _currentStockTake != null &&
          _currentItemIndex < _currentStockTake!.items.length
      ? _currentStockTake!.items[_currentItemIndex]
      : null;
  String? get scannedBarcode => _scannedBarcode;
  int? get countedQuantity => _countedQuantity;
  bool get stockTakeCompleted => _stockTakeCompleted;

  bool get hasNextItem => _currentStockTake != null &&
      _currentItemIndex < _currentStockTake!.items.length - 1;
  bool get hasPreviousItem => _currentItemIndex > 0;

  double get progressPercent => _currentStockTake?.progressPercent ?? 0;

  Future<void> loadStockTakes() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _stockTakes = await _service.getOpenStockTakes();
      _error = null;
    } catch (e) {
      _error = 'Failed to load stock takes: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  void selectStockTake(String takeId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _currentStockTake = await _service.getStockTakeById(takeId);
      _currentItemIndex = 0;
      _scannedBarcode = null;
      _countedQuantity = null;
      _stockTakeCompleted = false;
      _error = null;
    } catch (e) {
      _error = 'Failed to load stock take: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  void setScanBarcode(String barcode) {
    _scannedBarcode = barcode;
    _error = null;
    notifyListeners();
  }

  void setCountedQuantity(int quantity) {
    if (quantity >= 0) {
      _countedQuantity = quantity;
      _error = null;
    } else {
      _error = 'Quantity must be 0 or greater';
    }
    notifyListeners();
  }

  bool validateBarcode() {
    if (_scannedBarcode == null || _scannedBarcode!.isEmpty) {
      _error = 'Please scan a barcode';
      notifyListeners();
      return false;
    }

    if (_scannedBarcode != currentItem?.barcode) {
      _error = 'Barcode does not match expected product';
      notifyListeners();
      return false;
    }

    return true;
  }

  Future<bool> recordCount() async {
    if (!validateBarcode()) return false;
    if (_countedQuantity == null) {
      _error = 'Please enter actual quantity';
      notifyListeners();
      return false;
    }

    if (_currentStockTake == null || currentItem == null) return false;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success = await _service.recordCount(
        takeId: _currentStockTake!.takeId,
        itemId: currentItem!.itemId,
        actualQuantity: _countedQuantity!,
      );

      if (success) {
        _currentStockTake =
            await _service.getStockTakeById(_currentStockTake!.takeId);

        if (hasNextItem) {
          _currentItemIndex++;
          _scannedBarcode = null;
          _countedQuantity = null;
        } else {
          _stockTakeCompleted = true;
        }

        await loadStockTakes();
        _error = null;
      } else {
        _error = 'Failed to record count';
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

  void nextItem() {
    if (hasNextItem) {
      _currentItemIndex++;
      _scannedBarcode = null;
      _countedQuantity = null;
      _error = null;
      notifyListeners();
    }
  }

  void previousItem() {
    if (hasPreviousItem) {
      _currentItemIndex--;
      _scannedBarcode = null;
      _countedQuantity = null;
      _error = null;
      notifyListeners();
    }
  }

  Future<bool> completeStockTake() async {
    if (_currentStockTake == null) return false;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success =
          await _service.completeStockTake(_currentStockTake!.takeId);
      if (success) {
        _stockTakeCompleted = true;
        await loadStockTakes();
      } else {
        _error = 'Failed to complete stock take';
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

  void resetForm() {
    _currentStockTake = null;
    _currentItemIndex = 0;
    _scannedBarcode = null;
    _countedQuantity = null;
    _stockTakeCompleted = false;
    _error = null;
    notifyListeners();
  }
}

import 'package:flutter/foundation.dart';
import '../../data/models/transfer_picklist_model.dart';
import '../../data/services/mock_transfer_picklist_service.dart';

class TransferPicklistProvider extends ChangeNotifier {
  final _service = MockTransferPicklistService();

  List<TransferPicklist> _picklists = [];
  bool _isLoading = false;
  String? _error;

  TransferPicklist? _currentPicklist;
  int _currentItemIndex = 0;
  int? _scannedQuantity;
  String? _scannedBarcode;
  bool _picklistCompleted = false;

  List<TransferPicklist> get picklists => _picklists;
  bool get isLoading => _isLoading;
  String? get error => _error;

  TransferPicklist? get currentPicklist => _currentPicklist;
  int get currentItemIndex => _currentItemIndex;
  TransferPicklistItem? get currentItem =>
      _currentPicklist != null && _currentItemIndex < _currentPicklist!.items.length
          ? _currentPicklist!.items[_currentItemIndex]
          : null;
  int? get scannedQuantity => _scannedQuantity;
  String? get scannedBarcode => _scannedBarcode;
  bool get picklistCompleted => _picklistCompleted;

  bool get hasNextItem => _currentPicklist != null &&
      _currentItemIndex < _currentPicklist!.items.length - 1;
  bool get hasPreviousItem => _currentItemIndex > 0;

  double get progressPercent =>
      _currentPicklist?.progressPercent ?? 0;

  Future<void> loadPicklists() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _picklists = await _service.getActivePicklists();
      _error = null;
    } catch (e) {
      _error = 'Failed to load picklists: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  void selectPicklist(String picklistId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _currentPicklist = await _service.getPicklistById(picklistId);
      _currentItemIndex = 0;
      _scannedQuantity = null;
      _scannedBarcode = null;
      _picklistCompleted = false;
      _error = null;
    } catch (e) {
      _error = 'Failed to load picklist: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  void setScanBarcode(String barcode) {
    _scannedBarcode = barcode;
    _error = null;
    notifyListeners();
  }

  void setScannedQuantity(int quantity) {
    if (quantity > 0) {
      _scannedQuantity = quantity;
      _error = null;
    } else {
      _error = 'Quantity must be greater than 0';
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

  Future<bool> confirmItemTransfer() async {
    if (!validateBarcode()) return false;
    if (_scannedQuantity == null) {
      _error = 'Please enter quantity';
      notifyListeners();
      return false;
    }

    if (_currentPicklist == null || currentItem == null) return false;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success = await _service.confirmItemTransfer(
        picklistId: _currentPicklist!.picklistId,
        itemId: currentItem!.itemId,
        actualQuantity: _scannedQuantity!,
      );

      if (success) {
        // Reload picklist to get updated status
        _currentPicklist = await _service.getPicklistById(_currentPicklist!.picklistId);

        // Move to next item if available
        if (hasNextItem) {
          _currentItemIndex++;
          _scannedQuantity = null;
          _scannedBarcode = null;
        } else {
          _picklistCompleted = true;
        }

        await loadPicklists();
        _error = null;
      } else {
        _error = 'Failed to confirm transfer';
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
      _scannedQuantity = null;
      _scannedBarcode = null;
      _error = null;
      notifyListeners();
    }
  }

  void previousItem() {
    if (hasPreviousItem) {
      _currentItemIndex--;
      _scannedQuantity = null;
      _scannedBarcode = null;
      _error = null;
      notifyListeners();
    }
  }

  Future<bool> completePicklist() async {
    if (_currentPicklist == null) return false;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success = await _service.completePicklist(_currentPicklist!.picklistId);
      if (success) {
        _picklistCompleted = true;
        await loadPicklists();
      } else {
        _error = 'Failed to complete picklist';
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
    _currentPicklist = null;
    _currentItemIndex = 0;
    _scannedQuantity = null;
    _scannedBarcode = null;
    _picklistCompleted = false;
    _error = null;
    notifyListeners();
  }
}

import 'package:flutter/foundation.dart';
import '../../data/models/picking_model.dart';
import '../../data/services/mock_picking_service.dart';

class PickingProvider extends ChangeNotifier {
  final _service = MockPickingService();

  List<Picklist> _picklists = [];
  bool _isLoading = false;
  String? _error;
  int _currentItemIndex = 0;
  late Picklist _activePicklist;
  final Map<String, int> _scannedBarcodes = {};
  final Map<String, int> _pickedQuantities = {};

  List<Picklist> get picklists => _picklists;
  bool get isLoading => _isLoading;
  String? get error => _error;
  int get currentItemIndex => _currentItemIndex;
  Picklist get activePicklist => _activePicklist;
  PicklistItem get currentItem => _activePicklist.items[_currentItemIndex];
  Map<String, int> get scannedBarcodes => _scannedBarcodes;
  Map<String, int> get pickedQuantities => _pickedQuantities;

  double get progressPercent =>
      (_currentItemIndex / _activePicklist.items.length) * 100;

  Future<void> loadPicklists() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _picklists = await _service.getActivePicking();
      _error = null;
    } catch (e) {
      _error = 'Failed to load picklists: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  void selectPicklist(Picklist picklist) {
    _activePicklist = picklist;
    _currentItemIndex = 0;
    _scannedBarcodes.clear();
    _pickedQuantities.clear();
    notifyListeners();
  }

  bool validateProductBarcode(String scannedBarcode) {
    return currentItem.barcode == scannedBarcode;
  }

  void recordScannedBarcode(String barcode) {
    _scannedBarcodes[currentItem.itemId] = 1;
    notifyListeners();
  }

  void setPickedQuantity(int quantity) {
    _pickedQuantities[currentItem.itemId] = quantity;
    notifyListeners();
  }

  bool get isCurrentItemComplete {
    return _scannedBarcodes.containsKey(currentItem.itemId) &&
        _pickedQuantities.containsKey(currentItem.itemId);
  }

  void nextItem() {
    if (_currentItemIndex < _activePicklist.items.length - 1) {
      _currentItemIndex++;
      notifyListeners();
    }
  }

  void previousItem() {
    if (_currentItemIndex > 0) {
      _currentItemIndex--;
      notifyListeners();
    }
  }

  Future<bool> confirmPicklist() async {
    try {
      final result = await _service.confirmPicking(_activePicklist.picklistId);
      if (result) {
        _scannedBarcodes.clear();
        _pickedQuantities.clear();
      }
      return result;
    } catch (e) {
      _error = 'Failed to confirm picklist: $e';
      notifyListeners();
      return false;
    }
  }
}

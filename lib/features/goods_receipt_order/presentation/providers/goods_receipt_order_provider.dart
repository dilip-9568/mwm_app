import 'package:flutter/foundation.dart';
import '../../data/models/goods_receipt_order_model.dart';
import '../../data/services/mock_goods_receipt_order_service.dart';

class GoodsReceiptOrderProvider extends ChangeNotifier {
  final _service = MockGoodsReceiptOrderService();

  List<GoodsReceiptOrder> _orders = [];
  bool _isLoading = false;
  String? _error;
  int _currentItemIndex = 0;
  late GoodsReceiptOrder _activeOrder;
  final Map<String, int> _scannedBarcodes = {};
  final Map<String, int> _receivedQuantities = {};
  final Map<String, String> _batchNumbers = {};
  final Map<String, String> _binLocations = {};

  List<GoodsReceiptOrder> get orders => _orders;
  bool get isLoading => _isLoading;
  String? get error => _error;
  int get currentItemIndex => _currentItemIndex;
  GoodsReceiptOrder get activeOrder => _activeOrder;
  GoodsReceiptOrderItem get currentItem =>
      _activeOrder.items[_currentItemIndex];
  Map<String, int> get scannedBarcodes => _scannedBarcodes;
  Map<String, int> get receivedQuantities => _receivedQuantities;
  Map<String, String> get batchNumbers => _batchNumbers;
  Map<String, String> get binLocations => _binLocations;

  double get progressPercent =>
      (_currentItemIndex / _activeOrder.items.length) * 100;

  Future<void> loadOrders() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _orders = await _service.getPendingOrders();
      _error = null;
    } catch (e) {
      _error = 'Failed to load orders: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  void selectOrder(GoodsReceiptOrder order) {
    _activeOrder = order;
    _currentItemIndex = 0;
    _scannedBarcodes.clear();
    _receivedQuantities.clear();
    _batchNumbers.clear();
    _binLocations.clear();
    notifyListeners();
  }

  bool validateBarcode(String scannedBarcode) {
    return currentItem.barcode == scannedBarcode;
  }

  void recordScannedBarcode(String barcode) {
    _scannedBarcodes[currentItem.itemId] = 1;
    notifyListeners();
  }

  void setReceivedQuantity(int quantity) {
    _receivedQuantities[currentItem.itemId] = quantity;
    notifyListeners();
  }

  void setBatchNumber(String batch) {
    _batchNumbers[currentItem.itemId] = batch;
    notifyListeners();
  }

  void setBinLocation(String bin) {
    _binLocations[currentItem.itemId] = bin;
    notifyListeners();
  }

  bool get isCurrentItemComplete {
    return _scannedBarcodes.containsKey(currentItem.itemId) &&
        _receivedQuantities.containsKey(currentItem.itemId) &&
        _binLocations.containsKey(currentItem.itemId);
  }

  void nextItem() {
    if (_currentItemIndex < _activeOrder.items.length - 1) {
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

  Future<bool> confirmOrder() async {
    try {
      final result = await _service.confirmOrder(_activeOrder.receiptId);
      if (result) {
        _scannedBarcodes.clear();
        _receivedQuantities.clear();
        _batchNumbers.clear();
        _binLocations.clear();
      }
      return result;
    } catch (e) {
      _error = 'Failed to confirm order: $e';
      notifyListeners();
      return false;
    }
  }
}

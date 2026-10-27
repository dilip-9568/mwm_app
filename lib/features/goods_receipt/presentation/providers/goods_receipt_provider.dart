import 'package:flutter/material.dart';
import '../../data/models/goods_receipt_model.dart';
import '../../data/services/mock_goods_receipt_service.dart';
import '../../../../shared/services/logger_service.dart';

class GoodsReceiptProvider extends ChangeNotifier {
  final MockGoodsReceiptService _service = MockGoodsReceiptService();
  final LoggerService _logger = LoggerService();

  List<GoodsReceipt> _receipts = [];
  GoodsReceipt? _selectedReceipt;
  GoodsReceiptItem? _scannedItem;
  bool _isLoading = false;
  String? _error;
  String _scanInput = '';

  List<GoodsReceipt> get receipts => _receipts;
  GoodsReceipt? get selectedReceipt => _selectedReceipt;
  GoodsReceiptItem? get scannedItem => _scannedItem;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String get scanInput => _scanInput;

  Future<void> loadReceipts() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _receipts = await _service.getPendingReceipts();
      _logger.info('Loaded ${_receipts.length} receipts');
    } catch (e) {
      _error = e.toString();
      _logger.error('Failed to load receipts: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadReceiptById(String receiptId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _selectedReceipt = await _service.getReceiptById(receiptId);
      if (_selectedReceipt == null) {
        _error = 'Receipt not found';
      }
      _logger.info('Loaded receipt: $receiptId');
    } catch (e) {
      _error = e.toString();
      _logger.error('Failed to load receipt: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> scanBarcode(String barcode) async {
    _isLoading = true;
    _error = null;
    _scanInput = barcode;
    notifyListeners();

    try {
      _scannedItem = await _service.scanBarcode(barcode);
      if (_scannedItem == null) {
        _error = 'Barcode not found';
      }
      _logger.info('Scanned barcode: $barcode');
    } catch (e) {
      _error = e.toString();
      _logger.error('Scan failed: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> confirmReceipt(String receiptId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success = await _service.confirmReceipt(receiptId);
      if (success) {
        _logger.info('Receipt confirmed: $receiptId');
      } else {
        _error = 'Failed to confirm receipt';
      }
    } catch (e) {
      _error = e.toString();
      _logger.error('Confirm failed: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void clearScannedItem() {
    _scannedItem = null;
    _scanInput = '';
    _error = null;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}

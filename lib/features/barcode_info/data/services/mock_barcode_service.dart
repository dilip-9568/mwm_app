import '../models/barcode_model.dart';

class MockBarcodeService {
  static final Map<String, BarcodeInfo> _barcodeDatabase = {
    '1111111111111': BarcodeInfo(
      barcode: '1111111111111',
      productName: 'Product A - Electronics',
      productId: 'PA-001',
      batch: 'BATCH-2026-001',
      quantity: 50,
      unit: 'pcs',
      unitPrice: 45.99,
      status: 'Valid',
      createdDate: DateTime.now().subtract(const Duration(days: 15)),
      supplier: 'Tech Supplies Inc',
      reorderLevel: 20,
    ),
    '2222222222222': BarcodeInfo(
      barcode: '2222222222222',
      productName: 'Product B - Components',
      productId: 'PB-002',
      batch: 'BATCH-2026-002',
      quantity: 30,
      unit: 'pcs',
      unitPrice: 22.50,
      status: 'Valid',
      createdDate: DateTime.now().subtract(const Duration(days: 30)),
      supplier: 'Component World',
      reorderLevel: 15,
    ),
    '3333333333333': BarcodeInfo(
      barcode: '3333333333333',
      productName: 'Product C - Packaging',
      productId: 'PC-003',
      batch: 'BATCH-2026-003',
      quantity: 100,
      unit: 'box',
      unitPrice: 8.75,
      status: 'Valid',
      createdDate: DateTime.now().subtract(const Duration(days: 45)),
      supplier: 'Packaging Solutions Ltd',
      reorderLevel: 50,
    ),
    '4444444444444': BarcodeInfo(
      barcode: '4444444444444',
      productName: 'Product D - Hardware',
      productId: 'PD-004',
      batch: 'BATCH-2025-999',
      quantity: 5,
      unit: 'pcs',
      unitPrice: 125.00,
      status: 'Expired',
      createdDate: DateTime.now().subtract(const Duration(days: 180)),
      supplier: 'Hardware Depot',
      reorderLevel: 10,
    ),
  };

  Future<BarcodeInfo?> scanBarcode(String barcode) async {
    await Future.delayed(const Duration(milliseconds: 800));

    if (_barcodeDatabase.containsKey(barcode)) {
      return _barcodeDatabase[barcode];
    }

    return null;
  }

  Future<List<BarcodeInfo>> getAllBarcodes() async {
    await Future.delayed(const Duration(seconds: 1));
    return _barcodeDatabase.values.toList();
  }

  Future<List<BarcodeInfo>> getValidBarcodes() async {
    await Future.delayed(const Duration(seconds: 1));
    return _barcodeDatabase.values
        .where((info) => info.status == 'Valid')
        .toList();
  }

  Future<List<BarcodeInfo>> getLowStockItems() async {
    await Future.delayed(const Duration(seconds: 1));
    return _barcodeDatabase.values
        .where((info) =>
            info.quantity != null &&
            info.reorderLevel != null &&
            info.quantity! <= info.reorderLevel!)
        .toList();
  }

  Future<List<BarcodeInfo>> getExpiredItems() async {
    await Future.delayed(const Duration(seconds: 1));
    return _barcodeDatabase.values
        .where((info) => info.status == 'Expired')
        .toList();
  }

  Future<bool> validateBarcode(String barcode) async {
    await Future.delayed(const Duration(milliseconds: 500));
    return _barcodeDatabase.containsKey(barcode);
  }
}

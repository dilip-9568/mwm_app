import '../models/stock_data_model.dart';

class MockStockDataService {
  static final Map<String, ProductStock> _stockDatabase = {
    '1111111111111': ProductStock(
      barcode: '1111111111111',
      productName: 'Product A - Electronics',
      productId: 'PA-001',
      unit: 'pcs',
      unitPrice: 45.99,
      supplier: 'Tech Supplies Inc',
      reorderLevel: 20,
      locations: [
        StockLocation(
          bin: 'A01',
          quantity: 50,
          batch: 'BATCH-2026-001',
          receivedDate: DateTime.now().subtract(const Duration(days: 15)),
        ),
        StockLocation(
          bin: 'A02',
          quantity: 30,
          batch: 'BATCH-2026-002',
          receivedDate: DateTime.now().subtract(const Duration(days: 10)),
        ),
        StockLocation(
          bin: 'B05',
          quantity: 20,
          batch: 'BATCH-2026-001',
          receivedDate: DateTime.now().subtract(const Duration(days: 8)),
        ),
      ],
    ),
    '2222222222222': ProductStock(
      barcode: '2222222222222',
      productName: 'Product B - Components',
      productId: 'PB-002',
      unit: 'pcs',
      unitPrice: 22.50,
      supplier: 'Component World',
      reorderLevel: 15,
      locations: [
        StockLocation(
          bin: 'B01',
          quantity: 25,
          batch: 'BATCH-2026-003',
          receivedDate: DateTime.now().subtract(const Duration(days: 30)),
        ),
        StockLocation(
          bin: 'B02',
          quantity: 20,
          batch: 'BATCH-2026-004',
          receivedDate: DateTime.now().subtract(const Duration(days: 20)),
        ),
      ],
    ),
    '3333333333333': ProductStock(
      barcode: '3333333333333',
      productName: 'Product C - Packaging',
      productId: 'PC-003',
      unit: 'box',
      unitPrice: 8.75,
      supplier: 'Packaging Solutions Ltd',
      reorderLevel: 50,
      locations: [
        StockLocation(
          bin: 'C02',
          quantity: 100,
          batch: 'BATCH-2026-005',
          receivedDate: DateTime.now().subtract(const Duration(days: 45)),
        ),
      ],
    ),
  };

  Future<ProductStock?> getProductStock(String barcode) async {
    await Future.delayed(const Duration(milliseconds: 800));
    return _stockDatabase[barcode];
  }

  Future<List<ProductStock>> getAllProducts() async {
    await Future.delayed(const Duration(seconds: 1));
    return _stockDatabase.values.toList();
  }

  Future<List<ProductStock>> getLowStockProducts() async {
    await Future.delayed(const Duration(seconds: 1));
    return _stockDatabase.values
        .where((product) => product.isLowStock)
        .toList();
  }

  Future<List<ProductStock>> searchProducts(String query) async {
    await Future.delayed(const Duration(milliseconds: 500));
    final lowerQuery = query.toLowerCase();
    return _stockDatabase.values
        .where((product) =>
            product.productName.toLowerCase().contains(lowerQuery) ||
            product.barcode.contains(query) ||
            product.productId.toLowerCase().contains(lowerQuery))
        .toList();
  }

  Future<int> getTotalWarehouseStock() async {
    await Future.delayed(const Duration(milliseconds: 500));
    return _stockDatabase.values
        .fold<int>(0, (sum, product) => sum + product.totalQuantity);
  }

  Future<Map<String, int>> getStockByBin() async {
    await Future.delayed(const Duration(milliseconds: 500));
    final stockByBin = <String, int>{};
    for (var product in _stockDatabase.values) {
      for (var location in product.locations) {
        stockByBin[location.bin] =
            (stockByBin[location.bin] ?? 0) + location.quantity;
      }
    }
    return stockByBin;
  }
}

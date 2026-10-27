import '../models/stock_transfer_model.dart';

class MockStockTransferService {
  // Simulated warehouse stock across bins
  static final Map<String, Map<String, int>> _warehouseStock = {
    // Product A: distributed across bins
    '1111111111111': {
      'A01': 50,
      'A02': 30,
      'B01': 0,
      'B02': 20,
      'C01': 0,
      'C02': 40,
      'D01': 0,
      'D02': 0,
    },
    // Product B: distributed across bins
    '2222222222222': {
      'A01': 0,
      'A02': 15,
      'B01': 25,
      'B02': 0,
      'C01': 35,
      'C02': 0,
      'D01': 20,
      'D02': 0,
    },
    // Product C: distributed across bins
    '3333333333333': {
      'A01': 0,
      'A02': 0,
      'B01': 0,
      'B02': 0,
      'C01': 0,
      'C02': 100,
      'D01': 0,
      'D02': 0,
    },
  };

  static const Map<String, String> _productNames = {
    '1111111111111': 'Product A - Electronics',
    '2222222222222': 'Product B - Components',
    '3333333333333': 'Product C - Packaging',
  };

  static const Map<String, String> _productUnits = {
    '1111111111111': 'pcs',
    '2222222222222': 'pcs',
    '3333333333333': 'box',
  };

  // Get all available bins with stock
  Future<List<BinStock>> getAvailableStock() async {
    await Future.delayed(const Duration(seconds: 1));

    final List<BinStock> stock = [];
    _warehouseStock.forEach((barcode, bins) {
      bins.forEach((bin, qty) {
        if (qty > 0) {
          stock.add(
            BinStock(
              binLocation: bin,
              productName: _productNames[barcode]!,
              barcode: barcode,
              quantity: qty,
              unit: _productUnits[barcode]!,
            ),
          );
        }
      });
    });

    return stock;
  }

  // Get stock for a specific product
  Future<WarehouseStock?> getProductStock(String barcode) async {
    await Future.delayed(const Duration(milliseconds: 500));

    if (!_warehouseStock.containsKey(barcode)) {
      return null;
    }

    final bins = _warehouseStock[barcode]!;
    final total = bins.values.fold<int>(0, (sum, qty) => sum + qty);

    return WarehouseStock(
      binStock: Map.from(bins),
      productName: _productNames[barcode]!,
      barcode: barcode,
      unit: _productUnits[barcode]!,
      totalQuantity: total,
    );
  }

  // Get stock in specific bin
  Future<int> getStockInBin(String barcode, String bin) async {
    await Future.delayed(const Duration(milliseconds: 300));

    final binStock = _warehouseStock[barcode]?[bin];
    return binStock ?? 0;
  }

  // Transfer stock between bins
  Future<bool> transferStock({
    required String barcode,
    required String sourceBin,
    required String destinationBin,
    required int quantity,
  }) async {
    await Future.delayed(const Duration(seconds: 1));

    if (!_warehouseStock.containsKey(barcode)) {
      return false;
    }

    // Validate source bin has enough stock
    final sourceStock = _warehouseStock[barcode]![sourceBin] ?? 0;
    if (sourceStock < quantity) {
      return false;
    }

    // Perform transfer
    _warehouseStock[barcode]![sourceBin] = sourceStock - quantity;
    final destStock = _warehouseStock[barcode]![destinationBin] ?? 0;
    _warehouseStock[barcode]![destinationBin] = destStock + quantity;

    return true;
  }

  // Get recent transfers (for history)
  Future<List<StockTransferItem>> getRecentTransfers() async {
    await Future.delayed(const Duration(milliseconds: 500));

    return [
      StockTransferItem(
        transferId: 'ST-001',
        productName: 'Product A - Electronics',
        barcode: '1111111111111',
        transferQuantity: 10,
        unit: 'pcs',
        sourceBin: 'A01',
        destinationBin: 'B01',
        transferDate: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      StockTransferItem(
        transferId: 'ST-002',
        productName: 'Product B - Components',
        barcode: '2222222222222',
        transferQuantity: 15,
        unit: 'pcs',
        sourceBin: 'B01',
        destinationBin: 'C01',
        transferDate: DateTime.now().subtract(const Duration(hours: 1)),
      ),
    ];
  }
}

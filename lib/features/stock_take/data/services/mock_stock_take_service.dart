import '../models/stock_take_model.dart';

class MockStockTakeService {
  static final List<StockTake> _stockTakes = [
    StockTake(
      takeId: 'ST001',
      takeNumber: 'ST-2026-001',
      createdDate: DateTime.now(),
      warehouse: 'Warehouse A',
      status: 'Open',
      items: [
        StockTakeItem(
          itemId: 'STI001',
          productName: 'Product A - Electronics',
          barcode: '1111111111111',
          bin: 'A01',
          expectedQuantity: 50,
          actualQuantity: null,
          status: 'Pending',
        ),
        StockTakeItem(
          itemId: 'STI002',
          productName: 'Product A - Electronics',
          barcode: '1111111111111',
          bin: 'A02',
          expectedQuantity: 30,
          actualQuantity: null,
          status: 'Pending',
        ),
        StockTakeItem(
          itemId: 'STI003',
          productName: 'Product B - Components',
          barcode: '2222222222222',
          bin: 'B01',
          expectedQuantity: 25,
          actualQuantity: null,
          status: 'Pending',
        ),
      ],
    ),
    StockTake(
      takeId: 'ST002',
      takeNumber: 'ST-2026-002',
      createdDate: DateTime.now().subtract(const Duration(days: 1)),
      warehouse: 'Warehouse A',
      status: 'Completed',
      items: [
        StockTakeItem(
          itemId: 'STI004',
          productName: 'Product C - Packaging',
          barcode: '3333333333333',
          bin: 'C01',
          expectedQuantity: 100,
          actualQuantity: 98,
          status: 'Verified',
        ),
        StockTakeItem(
          itemId: 'STI005',
          productName: 'Product C - Packaging',
          barcode: '3333333333333',
          bin: 'C02',
          expectedQuantity: 50,
          actualQuantity: 55,
          status: 'Verified',
        ),
      ],
    ),
  ];

  Future<List<StockTake>> getOpenStockTakes() async {
    await Future.delayed(const Duration(seconds: 1));
    return _stockTakes.where((st) => st.status != 'Completed').toList();
  }

  Future<List<StockTake>> getAllStockTakes() async {
    await Future.delayed(const Duration(seconds: 1));
    return List.from(_stockTakes);
  }

  Future<StockTake?> getStockTakeById(String takeId) async {
    await Future.delayed(const Duration(milliseconds: 500));
    try {
      return _stockTakes.firstWhere((st) => st.takeId == takeId);
    } catch (e) {
      return null;
    }
  }

  Future<bool> recordCount({
    required String takeId,
    required String itemId,
    required int actualQuantity,
  }) async {
    await Future.delayed(const Duration(milliseconds: 500));

    try {
      final takeIndex =
          _stockTakes.indexWhere((st) => st.takeId == takeId);
      if (takeIndex < 0) return false;

      final stockTake = _stockTakes[takeIndex];
      final itemIndex =
          stockTake.items.indexWhere((item) => item.itemId == itemId);
      if (itemIndex < 0) return false;

      final oldItem = stockTake.items[itemIndex];
      stockTake.items[itemIndex] = StockTakeItem(
        itemId: oldItem.itemId,
        productName: oldItem.productName,
        barcode: oldItem.barcode,
        bin: oldItem.bin,
        expectedQuantity: oldItem.expectedQuantity,
        actualQuantity: actualQuantity,
        status: 'Counted',
      );

      // Update status if all items counted
      if (stockTake.items.every((item) => item.actualQuantity != null)) {
        _stockTakes[takeIndex] = StockTake(
          takeId: stockTake.takeId,
          takeNumber: stockTake.takeNumber,
          createdDate: stockTake.createdDate,
          warehouse: stockTake.warehouse,
          items: stockTake.items,
          status: 'Completed',
        );
      } else {
        _stockTakes[takeIndex] = StockTake(
          takeId: stockTake.takeId,
          takeNumber: stockTake.takeNumber,
          createdDate: stockTake.createdDate,
          warehouse: stockTake.warehouse,
          items: stockTake.items,
          status: 'In Progress',
        );
      }

      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> completeStockTake(String takeId) async {
    await Future.delayed(const Duration(milliseconds: 500));

    try {
      final index = _stockTakes.indexWhere((st) => st.takeId == takeId);
      if (index >= 0) {
        final stockTake = _stockTakes[index];
        _stockTakes[index] = StockTake(
          takeId: stockTake.takeId,
          takeNumber: stockTake.takeNumber,
          createdDate: stockTake.createdDate,
          warehouse: stockTake.warehouse,
          items: stockTake.items,
          status: 'Completed',
        );
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }
}

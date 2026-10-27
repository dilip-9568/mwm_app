import '../models/goods_receipt_order_model.dart';

class MockGoodsReceiptOrderService {
  Future<List<GoodsReceiptOrder>> getPendingOrders() async {
    await Future.delayed(const Duration(seconds: 1));

    return [
      GoodsReceiptOrder(
        receiptId: 'GRO001',
        purchaseOrderNumber: 'PO-1001',
        createdDate: DateTime.now(),
        supplier: 'Supplier A',
        warehouse: 'Main Warehouse',
        items: [
          GoodsReceiptOrderItem(
            itemId: 'ITEM001',
            productName: 'Product A - Electronics',
            barcode: '1111111111111',
            orderedQuantity: 100,
            receivedQuantity: 0,
            unit: 'pcs',
            status: 'Pending',
          ),
          GoodsReceiptOrderItem(
            itemId: 'ITEM002',
            productName: 'Product B - Components',
            barcode: '2222222222222',
            orderedQuantity: 50,
            receivedQuantity: 0,
            unit: 'pcs',
            status: 'Pending',
          ),
        ],
        status: 'Open',
      ),
      GoodsReceiptOrder(
        receiptId: 'GRO002',
        purchaseOrderNumber: 'PO-1002',
        createdDate: DateTime.now().subtract(const Duration(days: 1)),
        supplier: 'Supplier B',
        warehouse: 'Main Warehouse',
        items: [
          GoodsReceiptOrderItem(
            itemId: 'ITEM003',
            productName: 'Product C - Packaging',
            barcode: '3333333333333',
            orderedQuantity: 200,
            receivedQuantity: 200,
            unit: 'box',
            status: 'Received',
          ),
        ],
        status: 'Completed',
      ),
    ];
  }

  Future<GoodsReceiptOrder?> getOrderById(String orderId) async {
    await Future.delayed(const Duration(milliseconds: 500));

    final orders = await getPendingOrders();
    try {
      return orders.firstWhere((o) => o.receiptId == orderId);
    } catch (e) {
      return null;
    }
  }

  Future<bool> confirmOrder(String orderId) async {
    await Future.delayed(const Duration(seconds: 1));
    return true;
  }
}

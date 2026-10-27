import '../models/goods_receipt_model.dart';

/// Mock Goods Receipt Service - for demo/testing
/// Will be replaced with real SAP API later
class MockGoodsReceiptService {
  /// Get list of pending goods receipts
  Future<List<GoodsReceipt>> getPendingReceipts() async {
    await Future.delayed(const Duration(seconds: 1));

    return [
      GoodsReceipt(
        receiptId: 'GR001',
        documentNumber: 'PO-2026-001',
        receiptDate: DateTime.now(),
        vendor: 'Supplier A',
        warehouse: 'Main Warehouse',
        items: [
          GoodsReceiptItem(
            itemId: 'ITEM001',
            productName: 'Electronic Components',
            barcode: '1234567890123',
            quantity: 50,
            unit: 'pcs',
            warehouse: 'Bin A1',
            status: 'Pending',
          ),
          GoodsReceiptItem(
            itemId: 'ITEM002',
            productName: 'Cables and Connectors',
            barcode: '9876543210987',
            quantity: 100,
            unit: 'pcs',
            warehouse: 'Bin A2',
            status: 'Pending',
          ),
        ],
        status: 'Open',
        notes: 'Standard delivery',
      ),
      GoodsReceipt(
        receiptId: 'GR002',
        documentNumber: 'PO-2026-002',
        receiptDate: DateTime.now().subtract(const Duration(days: 1)),
        vendor: 'Supplier B',
        warehouse: 'Main Warehouse',
        items: [
          GoodsReceiptItem(
            itemId: 'ITEM003',
            productName: 'Packaging Materials',
            barcode: '5555555555555',
            quantity: 200,
            unit: 'box',
            warehouse: 'Bin B1',
            status: 'Received',
          ),
        ],
        status: 'Completed',
        notes: 'Partial delivery - remaining items expected tomorrow',
      ),
    ];
  }

  /// Get receipt by ID
  Future<GoodsReceipt?> getReceiptById(String receiptId) async {
    await Future.delayed(const Duration(milliseconds: 500));

    final receipts = await getPendingReceipts();
    try {
      return receipts.firstWhere((r) => r.receiptId == receiptId);
    } catch (e) {
      return null;
    }
  }

  /// Scan barcode and get item details
  Future<GoodsReceiptItem?> scanBarcode(String barcode) async {
    await Future.delayed(const Duration(milliseconds: 800));

    // Mock barcode lookup
    final mockBarcodes = {
      '1234567890123': GoodsReceiptItem(
        itemId: 'ITEM001',
        productName: 'Electronic Components',
        barcode: '1234567890123',
        quantity: 50,
        unit: 'pcs',
        warehouse: 'Bin A1',
        status: 'Scanned',
      ),
      '9876543210987': GoodsReceiptItem(
        itemId: 'ITEM002',
        productName: 'Cables and Connectors',
        barcode: '9876543210987',
        quantity: 100,
        unit: 'pcs',
        warehouse: 'Bin A2',
        status: 'Scanned',
      ),
      '5555555555555': GoodsReceiptItem(
        itemId: 'ITEM003',
        productName: 'Packaging Materials',
        barcode: '5555555555555',
        quantity: 200,
        unit: 'box',
        warehouse: 'Bin B1',
        status: 'Scanned',
      ),
    };

    return mockBarcodes[barcode];
  }

  /// Confirm goods receipt
  Future<bool> confirmReceipt(String receiptId) async {
    await Future.delayed(const Duration(seconds: 1));
    // In real implementation, this will call SAP API
    return true;
  }

  /// Update item quantity
  Future<bool> updateItemQuantity(String itemId, int quantity) async {
    await Future.delayed(const Duration(milliseconds: 500));
    // In real implementation, this will validate and update in SAP
    return true;
  }
}

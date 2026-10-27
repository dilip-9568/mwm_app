class GoodsReceiptOrderItem {
  final String itemId;
  final String productName;
  final String barcode;
  final int orderedQuantity;
  final int receivedQuantity;
  final String unit;
  final String status;

  GoodsReceiptOrderItem({
    required this.itemId,
    required this.productName,
    required this.barcode,
    required this.orderedQuantity,
    required this.receivedQuantity,
    required this.unit,
    required this.status,
  });
}

class GoodsReceiptOrder {
  final String receiptId;
  final String purchaseOrderNumber;
  final DateTime createdDate;
  final String supplier;
  final String warehouse;
  final List<GoodsReceiptOrderItem> items;
  final String status;

  GoodsReceiptOrder({
    required this.receiptId,
    required this.purchaseOrderNumber,
    required this.createdDate,
    required this.supplier,
    required this.warehouse,
    required this.items,
    required this.status,
  });
}

class GoodsReceiptItem {
  final String itemId;
  final String productName;
  final String barcode;
  final int quantity;
  final String unit;
  final String warehouse;
  final String status;

  GoodsReceiptItem({
    required this.itemId,
    required this.productName,
    required this.barcode,
    required this.quantity,
    required this.unit,
    required this.warehouse,
    required this.status,
  });
}

class GoodsReceipt {
  final String receiptId;
  final String documentNumber;
  final DateTime receiptDate;
  final String vendor;
  final String warehouse;
  final List<GoodsReceiptItem> items;
  final String status;
  final String notes;

  GoodsReceipt({
    required this.receiptId,
    required this.documentNumber,
    required this.receiptDate,
    required this.vendor,
    required this.warehouse,
    required this.items,
    required this.status,
    required this.notes,
  });
}

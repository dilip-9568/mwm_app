class DeliveryNoteItem {
  final String itemId;
  final String productName;
  final String barcode;
  final int pickedQuantity;
  final String unit;
  final String binLocation;

  DeliveryNoteItem({
    required this.itemId,
    required this.productName,
    required this.barcode,
    required this.pickedQuantity,
    required this.unit,
    required this.binLocation,
  });
}

class DeliveryNote {
  final String deliveryNoteId;
  final String deliveryNoteNumber;
  final DateTime createdDate;
  final String customerOrder;
  final String picklistNumber;
  final String warehouse;
  final List<DeliveryNoteItem> items;
  final String status;
  final double progressPercent;

  DeliveryNote({
    required this.deliveryNoteId,
    required this.deliveryNoteNumber,
    required this.createdDate,
    required this.customerOrder,
    required this.picklistNumber,
    required this.warehouse,
    required this.items,
    required this.status,
    required this.progressPercent,
  });
}

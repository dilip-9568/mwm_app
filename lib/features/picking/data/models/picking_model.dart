class PicklistItem {
  final String itemId;
  final String productName;
  final String barcode;
  final int requiredQuantity;
  final int pickedQuantity;
  final String unit;
  final String binLocation;
  final String status;

  PicklistItem({
    required this.itemId,
    required this.productName,
    required this.barcode,
    required this.requiredQuantity,
    required this.pickedQuantity,
    required this.unit,
    required this.binLocation,
    required this.status,
  });
}

class Picklist {
  final String picklistId;
  final String picklistNumber;
  final DateTime createdDate;
  final String customerOrder;
  final String warehouse;
  final List<PicklistItem> items;
  final String status;
  final double progressPercent;

  Picklist({
    required this.picklistId,
    required this.picklistNumber,
    required this.createdDate,
    required this.customerOrder,
    required this.warehouse,
    required this.items,
    required this.status,
    required this.progressPercent,
  });
}

class TransferPicklistItem {
  final String itemId;
  final String productName;
  final String barcode;
  final int quantity;
  final String unit;
  final String sourceBin;
  final String destinationBin;
  final String status; // Pending, In Progress, Completed

  TransferPicklistItem({
    required this.itemId,
    required this.productName,
    required this.barcode,
    required this.quantity,
    required this.unit,
    required this.sourceBin,
    required this.destinationBin,
    required this.status,
  });
}

class TransferPicklist {
  final String picklistId;
  final String picklistNumber;
  final DateTime createdDate;
  final List<TransferPicklistItem> items;
  final String status; // Open, In Progress, Completed

  TransferPicklist({
    required this.picklistId,
    required this.picklistNumber,
    required this.createdDate,
    required this.items,
    required this.status,
  });

  double get progressPercent {
    if (items.isEmpty) return 0;
    final completed =
        items.where((item) => item.status == 'Completed').length;
    return (completed / items.length) * 100;
  }
}

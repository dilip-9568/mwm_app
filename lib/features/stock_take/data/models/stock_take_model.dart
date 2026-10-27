class StockTakeItem {
  final String itemId;
  final String productName;
  final String barcode;
  final String bin;
  final int expectedQuantity;
  final int? actualQuantity;
  final String status; // Pending, Counted, Verified

  int get variance =>
      actualQuantity != null ? actualQuantity! - expectedQuantity : 0;

  String get varianceStatus {
    if (actualQuantity == null) return 'Not counted';
    if (variance == 0) return 'Match';
    if (variance > 0) return 'Surplus (+$variance)';
    return 'Shortage ($variance)';
  }

  StockTakeItem({
    required this.itemId,
    required this.productName,
    required this.barcode,
    required this.bin,
    required this.expectedQuantity,
    this.actualQuantity,
    required this.status,
  });
}

class StockTake {
  final String takeId;
  final String takeNumber;
  final DateTime createdDate;
  final List<StockTakeItem> items;
  final String status; // Open, In Progress, Completed
  final String? warehouse;

  StockTake({
    required this.takeId,
    required this.takeNumber,
    required this.createdDate,
    required this.items,
    required this.status,
    this.warehouse,
  });

  double get progressPercent {
    if (items.isEmpty) return 0;
    final counted = items.where((item) => item.actualQuantity != null).length;
    return (counted / items.length) * 100;
  }

  int get totalExpected =>
      items.fold<int>(0, (sum, item) => sum + item.expectedQuantity);

  int get totalActual =>
      items.fold<int>(0, (sum, item) => sum + (item.actualQuantity ?? 0));

  int get totalVariance => totalActual - totalExpected;

  int get surplusItems =>
      items.where((item) => item.variance > 0).length;

  int get shortageItems =>
      items.where((item) => item.variance < 0).length;

  int get matchItems =>
      items.where((item) => item.variance == 0 && item.actualQuantity != null).length;
}

class StockLocation {
  final String bin;
  final int quantity;
  final String? batch;
  final DateTime? receivedDate;

  StockLocation({
    required this.bin,
    required this.quantity,
    this.batch,
    this.receivedDate,
  });
}

class ProductStock {
  final String barcode;
  final String productName;
  final String productId;
  final String unit;
  final double? unitPrice;
  final List<StockLocation> locations;
  final String? supplier;
  final int? reorderLevel;

  ProductStock({
    required this.barcode,
    required this.productName,
    required this.productId,
    required this.unit,
    this.unitPrice,
    required this.locations,
    this.supplier,
    this.reorderLevel,
  });

  int get totalQuantity =>
      locations.fold<int>(0, (sum, loc) => sum + loc.quantity);

  bool get isLowStock =>
      reorderLevel != null && totalQuantity <= reorderLevel!;

  int get locationsCount => locations.length;

  StockLocation get highestStock =>
      locations.reduce((a, b) => a.quantity > b.quantity ? a : b);

  List<StockLocation> get sortedByQuantity {
    final sorted = [...locations];
    sorted.sort((a, b) => b.quantity.compareTo(a.quantity));
    return sorted;
  }
}

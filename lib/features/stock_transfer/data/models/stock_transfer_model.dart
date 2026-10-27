class BinStock {
  final String binLocation;
  final String productName;
  final String barcode;
  final int quantity;
  final String unit;

  BinStock({
    required this.binLocation,
    required this.productName,
    required this.barcode,
    required this.quantity,
    required this.unit,
  });
}

class StockTransferItem {
  final String transferId;
  final String productName;
  final String barcode;
  final int transferQuantity;
  final String unit;
  final String sourceBin;
  final String destinationBin;
  final DateTime transferDate;

  StockTransferItem({
    required this.transferId,
    required this.productName,
    required this.barcode,
    required this.transferQuantity,
    required this.unit,
    required this.sourceBin,
    required this.destinationBin,
    required this.transferDate,
  });
}

class WarehouseStock {
  final Map<String, int> binStock; // bin -> quantity
  final String productName;
  final String barcode;
  final String unit;
  final int totalQuantity;

  WarehouseStock({
    required this.binStock,
    required this.productName,
    required this.barcode,
    required this.unit,
    required this.totalQuantity,
  });
}

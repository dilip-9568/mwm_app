class BarcodeInfo {
  final String barcode;
  final String productName;
  final String? productId;
  final String? batch;
  final int? quantity;
  final String? unit;
  final double? unitPrice;
  final String? status; // Valid, Invalid, Expired
  final DateTime? createdDate;
  final String? supplier;
  final int? reorderLevel;

  BarcodeInfo({
    required this.barcode,
    required this.productName,
    this.productId,
    this.batch,
    this.quantity,
    this.unit,
    this.unitPrice,
    this.status,
    this.createdDate,
    this.supplier,
    this.reorderLevel,
  });

  bool get isValid => status == 'Valid';
  bool get isExpired => status == 'Expired';
  bool get isInvalid => status == 'Invalid';
}

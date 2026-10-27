class StockTransferRequest {
  final String requestId;
  final String requestNumber;
  final DateTime createdDate;
  final String productName;
  final String barcode;
  final int requestedQuantity;
  final String unit;
  final String sourceBin;
  final String destinationBin;
  final String status; // Pending, Approved, Rejected, Completed
  final String? notes;

  StockTransferRequest({
    required this.requestId,
    required this.requestNumber,
    required this.createdDate,
    required this.productName,
    required this.barcode,
    required this.requestedQuantity,
    required this.unit,
    required this.sourceBin,
    required this.destinationBin,
    required this.status,
    this.notes,
  });
}

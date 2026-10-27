import '../models/stock_transfer_request_model.dart';

class MockStockTransferRequestService {
  static final List<StockTransferRequest> _requests = [
    StockTransferRequest(
      requestId: 'STR001',
      requestNumber: 'STR-2026-001',
      createdDate: DateTime.now(),
      productName: 'Product A - Electronics',
      barcode: '1111111111111',
      requestedQuantity: 20,
      unit: 'pcs',
      sourceBin: 'A01',
      destinationBin: 'B05',
      status: 'Pending',
      notes: 'Needed for picking area',
    ),
    StockTransferRequest(
      requestId: 'STR002',
      requestNumber: 'STR-2026-002',
      createdDate: DateTime.now().subtract(const Duration(hours: 1)),
      productName: 'Product B - Components',
      barcode: '2222222222222',
      requestedQuantity: 15,
      unit: 'pcs',
      sourceBin: 'B01',
      destinationBin: 'C01',
      status: 'Approved',
      notes: 'Reorganization request',
    ),
    StockTransferRequest(
      requestId: 'STR003',
      requestNumber: 'STR-2026-003',
      createdDate: DateTime.now().subtract(const Duration(hours: 2)),
      productName: 'Product C - Packaging',
      barcode: '3333333333333',
      requestedQuantity: 50,
      unit: 'box',
      sourceBin: 'C02',
      destinationBin: 'D01',
      status: 'Pending',
      notes: 'Storage consolidation',
    ),
  ];

  Future<List<StockTransferRequest>> getPendingRequests() async {
    await Future.delayed(const Duration(seconds: 1));
    return _requests.where((r) => r.status == 'Pending').toList();
  }

  Future<List<StockTransferRequest>> getAllRequests() async {
    await Future.delayed(const Duration(seconds: 1));
    return List.from(_requests);
  }

  Future<StockTransferRequest?> getRequestById(String requestId) async {
    await Future.delayed(const Duration(milliseconds: 500));
    try {
      return _requests.firstWhere((r) => r.requestId == requestId);
    } catch (e) {
      return null;
    }
  }

  Future<bool> createTransferRequest({
    required String productName,
    required String barcode,
    required int quantity,
    required String unit,
    required String sourceBin,
    required String destinationBin,
    String? notes,
  }) async {
    await Future.delayed(const Duration(seconds: 1));

    final newRequest = StockTransferRequest(
      requestId: 'STR${_requests.length + 1}',
      requestNumber: 'STR-2026-${_requests.length + 1}',
      createdDate: DateTime.now(),
      productName: productName,
      barcode: barcode,
      requestedQuantity: quantity,
      unit: unit,
      sourceBin: sourceBin,
      destinationBin: destinationBin,
      status: 'Pending',
      notes: notes,
    );

    _requests.add(newRequest);
    return true;
  }

  Future<bool> approveRequest(String requestId) async {
    await Future.delayed(const Duration(milliseconds: 500));

    try {
      final index = _requests.indexWhere((r) => r.requestId == requestId);
      if (index >= 0) {
        final request = _requests[index];
        _requests[index] = StockTransferRequest(
          requestId: request.requestId,
          requestNumber: request.requestNumber,
          createdDate: request.createdDate,
          productName: request.productName,
          barcode: request.barcode,
          requestedQuantity: request.requestedQuantity,
          unit: request.unit,
          sourceBin: request.sourceBin,
          destinationBin: request.destinationBin,
          status: 'Approved',
          notes: request.notes,
        );
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  Future<bool> rejectRequest(String requestId) async {
    await Future.delayed(const Duration(milliseconds: 500));

    try {
      final index = _requests.indexWhere((r) => r.requestId == requestId);
      if (index >= 0) {
        final request = _requests[index];
        _requests[index] = StockTransferRequest(
          requestId: request.requestId,
          requestNumber: request.requestNumber,
          createdDate: request.createdDate,
          productName: request.productName,
          barcode: request.barcode,
          requestedQuantity: request.requestedQuantity,
          unit: request.unit,
          sourceBin: request.sourceBin,
          destinationBin: request.destinationBin,
          status: 'Rejected',
          notes: request.notes,
        );
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }
}

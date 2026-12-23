import 'package:flutter/foundation.dart';

import '../models/documents.dart';
import '../models/location.dart';
import '../models/transaction.dart';

// Repository contracts for SAP document workflows. Every method maps to an
// endpoint proposed in MWM_API_Requirements.pdf; the Service Layer
// implementations are in `service_layer/`, wired in `providers.dart`.

@immutable
class ReceiptLineInput {
  const ReceiptLineInput({
    required this.lineNum,
    required this.quantity,
    this.batch,
    this.serials = const [],
    this.expiry,
    this.to,
  });

  final int lineNum;
  final double quantity;
  final String? batch;
  final List<String> serials;
  final DateTime? expiry;

  /// Bin this quantity is received into; a line may go into several. Null =
  /// the receipt's destination.
  final LocationRef? to;
}

/// Goods Receipt PO (OPDN) against purchase orders (OPOR).
abstract interface class PurchaseOrderRepository {
  Future<List<PurchaseOrder>> openOrders();
  Future<PurchaseOrder> order(int docEntry);
  Future<PostingResult> postReceipt(int docEntry, LocationRef destination, List<ReceiptLineInput> lines,
      {required String user});
}

@immutable
class PickInput {
  const PickInput({
    required this.lineNum,
    required this.pickedQty,
    required this.binCode,
    this.byBin = const {},
    this.batchesByBin = const {},
    this.serials = const [],
  });
  final int lineNum;
  final double pickedQty;

  /// The line's current source bin; used for the whole quantity when
  /// [byBin] is empty.
  final String binCode;

  /// Quantity picked per source bin, when the line was picked from bins.
  final Map<String, double> byBin;

  /// Batches picked per source bin: bin -> batch -> quantity. Quantity of a
  /// bin beyond its batches (entered by hand, no batch scanned) is filled
  /// from the bin's stock, earliest expiry first.
  final Map<String, Map<String, double>> batchesByBin;
  final List<String> serials;
}

/// Pick lists (OPKL).
abstract interface class PickListRepository {
  /// Pick lists that are not yet fully picked.
  Future<List<PickList>> openPickLists();
  Future<PickList> pickList(int absEntry);
  Future<PostingResult> savePick(int absEntry, List<PickInput> picks, {required String user});
}

/// Delivery (ODLN) created from picked pick lists.
abstract interface class DeliveryRepository {
  /// Picked or partially picked pick lists that have not been delivered.
  Future<List<PickList>> deliverable();
  Future<PostingResult> postDelivery(int absEntry, {required String user});
}

/// One scanned quantity of a request line; a line may have several, in
/// different batches and bins.
@immutable
class RequestTransferInput {
  const RequestTransferInput({
    required this.lineNum,
    required this.quantity,
    required this.fromBin,
    this.toBin,
    this.batch,
    this.serial,
  });
  final int lineNum;
  final double quantity;
  final String fromBin;

  /// Null = the transfer's destination bin.
  final String? toBin;

  /// Null on a batch- or serial-managed item = taken from the bin's stock,
  /// earliest expiry first.
  final String? batch;
  final String? serial;
}

/// Inventory transfer requests (OWTQ) and transfers based on them (OWTR).
abstract interface class TransferRequestRepository {
  Future<List<TransferRequest>> requests();
  Future<TransferRequest> request(int docEntry);
  Future<PostingResult> create(TxDraft draft, {required String user});
  Future<PostingResult> transferFromRequest(int docEntry, String destinationBin, List<RequestTransferInput> lines,
      {required String user});
}

/// What was counted of one item in a bin.
@immutable
class CountInput {
  const CountInput({
    this.lineNum,
    required this.itemCode,
    required this.quantity,
    this.batches = const {},
    this.expiry = const {},
    this.serials = const [],
  });

  /// The counting document's line; null for an item found in the bin that
  /// the document does not list, which gets a line of its own.
  final int? lineNum;
  final String itemCode;

  /// Null takes an earlier count back: the line is not counted again.
  final double? quantity;

  /// Counted quantity per batch, and the expiry read from its label.
  final Map<String, double> batches;
  final Map<String, DateTime> expiry;
  final List<String> serials;
}

/// Inventory counting (OINC).
abstract interface class CountingRepository {
  Future<List<InventoryCounting>> countings();
  Future<InventoryCounting> counting(int docEntry);
  Future<void> saveBinCount(int docEntry, String binCode, List<CountInput> counts);
  Future<PostingResult> complete(int docEntry, {required String user});
}

/// Free-entry postings: Goods Receipt (OIGN), Goods Issue (OIGE),
/// Stock Transfer (OWTR).
abstract interface class TransactionRepository {
  Future<PostingResult> post(TxDraft draft, {required String user});
}

abstract interface class ActivityRepository {
  Future<List<ActivityEntry>> recent({int limit = 50});
}

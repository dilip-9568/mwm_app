import 'dart:math' show min;

import 'package:flutter/foundation.dart';

/// SAP Business One document objects used by the app.
/// [objType] is the SAP object type code, [table] the header table.
enum SapObject {
  purchaseOrder(22, 'OPOR'),
  goodsReceiptPo(20, 'OPDN'),
  goodsReceipt(59, 'OIGN'),
  goodsIssue(60, 'OIGE'),
  salesOrder(17, 'ORDR'),
  reserveInvoice(13, 'OINV'),
  pickList(156, 'OPKL'),
  delivery(15, 'ODLN'),
  stockTransfer(67, 'OWTR'),
  transferRequest(1250000001, 'OWTQ'),
  inventoryCounting(1470000065, 'OINC');

  const SapObject(this.objType, this.table);
  final int objType;
  final String table;
}

@immutable
class BusinessPartner {
  const BusinessPartner({required this.cardCode, required this.name, required this.city});
  final String cardCode;
  final String name;
  final String city;
}

// ---------------------------------------------------------------------------
// Purchase order (OPOR) – source for Goods Receipt PO.
// ---------------------------------------------------------------------------

enum PoStatus { open, partiallyReceived, received }

@immutable
class PoLine {
  const PoLine({
    required this.lineNum,
    required this.itemCode,
    required this.orderedQty,
    this.receivedQty = 0,
    this.warehouseCode = '',
    this.unitPrice,
  });

  final int lineNum;
  final String itemCode;
  final double orderedQty;

  /// The PO line's unit price (UnitPrice); null when not known. A line
  /// without a price (0) cannot be received: the GR from Order is refused.
  final double? unitPrice;

  /// Warehouse of the PO line; '' = the order's. One PO may have lines in
  /// several warehouses (MGS and FGS), each received into its own.
  final String warehouseCode;

  /// Quantity received by earlier goods receipts.
  final double receivedQty;

  double get openQty => (orderedQty - receivedQty).clamp(0, double.infinity);

  PoLine copyWith({double? receivedQty}) => PoLine(
        lineNum: lineNum,
        itemCode: itemCode,
        orderedQty: orderedQty,
        receivedQty: receivedQty ?? this.receivedQty,
        warehouseCode: warehouseCode,
        unitPrice: unitPrice,
      );
}

@immutable
class PurchaseOrder {
  const PurchaseOrder({
    required this.docEntry,
    required this.docNum,
    required this.vendor,
    required this.docDate,
    required this.dueDate,
    required this.warehouseCode,
    required this.lines,
    this.vendorRef,
  });

  final int docEntry;
  final int docNum;
  final BusinessPartner vendor;
  final DateTime docDate;
  final DateTime dueDate;
  final String warehouseCode;
  final List<PoLine> lines;
  final String? vendorRef;

  /// Warehouse [line] is received into.
  String warehouseOf(PoLine line) => line.warehouseCode.isEmpty ? warehouseCode : line.warehouseCode;

  /// Every warehouse the lines are received into, the first line's first.
  List<String> get warehouses => {for (final l in lines) warehouseOf(l)}.where((w) => w.isNotEmpty).toList();

  /// [warehouses] for display, e.g. "MGS, FGS".
  String get warehouseLabel => warehouses.isEmpty ? warehouseCode : warehouses.join(', ');

  double get orderedTotal => lines.fold(0, (s, l) => s + l.orderedQty);
  double get receivedTotal => lines.fold(0, (s, l) => s + l.receivedQty);
  double get progress => orderedTotal == 0 ? 0 : receivedTotal / orderedTotal;

  PoStatus get status {
    if (lines.every((l) => l.openQty <= 0)) return PoStatus.received;
    if (lines.any((l) => l.receivedQty > 0)) return PoStatus.partiallyReceived;
    return PoStatus.open;
  }

  PurchaseOrder copyWith({List<PoLine>? lines}) => PurchaseOrder(
        docEntry: docEntry,
        docNum: docNum,
        vendor: vendor,
        docDate: docDate,
        dueDate: dueDate,
        warehouseCode: warehouseCode,
        lines: lines ?? this.lines,
        vendorRef: vendorRef,
      );
}

// ---------------------------------------------------------------------------
// Pick list (OPKL) – picking and delivery.
// ---------------------------------------------------------------------------

/// Mirrors SAP pick list status: Released, Partially picked, Picked, Closed.
enum PickStatus { released, partiallyPicked, picked, delivered }

enum Priority { high, normal, low }

/// The transfer request row (WTQ1) a pick list line was released from.
@immutable
class RequestRow {
  const RequestRow({
    required this.docNum,
    required this.toWarehouse,
    required this.quantity,
    required this.openQty,
    this.closed = false,
  });

  /// Number of the request.
  final int docNum;
  final String toWarehouse;
  final double quantity;

  /// What no transfer has taken from the row yet. Unlike the picked quantity
  /// this is sure to go down with every transfer, so it is what tells whether
  /// SAP holds one it did not answer.
  final double openQty;

  /// SAP closed the row, or the pick list line: nothing is left to transfer.
  final bool closed;
}

/// One pick SAP holds on a pick list line: its own bin, batch or serial.
typedef SavedPick = ({String bin, double quantity, String? batch, String? serial});

@immutable
class PickLine {
  const PickLine({
    required this.lineNum,
    required this.itemCode,
    required this.binCode,
    this.defaultBin = '',
    required this.requiredQty,
    this.warehouseCode = '',
    this.pickedQty = 0,
    this.batches = const [],
    this.serials = const [],
    this.pickedByBin = const {},
    this.batchesByBin = const {},
    this.serialsByBin = const {},
    this.request,
  });

  final int lineNum;
  final String itemCode;
  final String binCode;

  /// Warehouse of the line's base document line; '' = the pick list's.
  /// One pick list may take lines from several warehouses (MGS and FGS),
  /// as in the old app, so each line is picked in its own warehouse.
  final String warehouseCode;

  /// Default bin of the line's warehouse, which an item scanned without a
  /// bin is picked from (old app). Empty when the warehouse has none.
  final String defaultBin;

  /// Set when released from a transfer request: what is picked then leaves
  /// with a stock transfer, never with a delivery.
  final RequestRow? request;

  /// What is to be picked in all, by what the sales order or transfer request
  /// needs now.
  final double requiredQty;
  final double pickedQty;

  /// Every batch saved on the line; a line may be picked from several.
  final List<String> batches;
  final List<String> serials;

  /// Quantity saved on the pick list per bin (e.g. 4 + 4 + 2 from three
  /// bins); empty when the warehouse has no bins or nothing is picked.
  final Map<String, double> pickedByBin;

  /// Batches saved on the pick list per bin: bin -> batch -> quantity. In a
  /// warehouse without bins the warehouse code stands for the bin.
  final Map<String, Map<String, double>> batchesByBin;

  /// Serials saved on the pick list per bin, as far as SAP names their bin.
  final Map<String, List<String>> serialsByBin;

  bool get isComplete => pickedQty >= requiredQty;

  /// How much more SAP holds than the line requires: its sales order or
  /// transfer request was lowered after it was picked.
  double get overPicked => pickedQty > requiredQty + 1e-9 ? pickedQty - requiredQty : 0;

  /// What was picked for the line's transfer request and is not transferred
  /// yet, as far as SAP tells: no more than the request has open.
  double get toTransfer => switch (request) {
        RequestRow(closed: false, :final openQty) => min(pickedQty, openQty),
        _ => 0,
      };

  /// Bins and quantities the line holds on the pick list in SAP.
  Map<String, double> get savedBins => pickedByBin.isNotEmpty ? pickedByBin : {if (pickedQty > 0) binCode: pickedQty};

  /// What SAP already holds for the line: one per bin and batch, one per
  /// serial, as the old app lists it.
  List<SavedPick> get savedPicks {
    final located = {for (final list in serialsByBin.values) ...list};
    final loose = [for (final s in serials) if (!located.contains(s)) s];
    final out = <SavedPick>[];
    for (final MapEntry(key: bin, value: qty) in savedBins.entries) {
      var left = qty;
      for (final serial in serialsByBin[bin] ?? const <String>[]) {
        out.add((bin: bin, quantity: 1, batch: null, serial: serial));
        left -= 1;
      }
      while (loose.isNotEmpty && left >= 1) {
        out.add((bin: bin, quantity: 1, batch: null, serial: loose.removeAt(0)));
        left -= 1;
      }
      for (final MapEntry(key: batch, value: q) in (batchesByBin[bin] ?? const <String, double>{}).entries) {
        final take = q < left ? q : left;
        if (take <= 1e-9) continue;
        out.add((bin: bin, quantity: take, batch: batch, serial: null));
        left -= take;
      }
      if (left > 1e-9) out.add((bin: bin, quantity: left, batch: null, serial: null));
    }
    return out;
  }

  PickLine copyWith({double? pickedQty, String? binCode, List<String>? serials}) => PickLine(
        lineNum: lineNum,
        itemCode: itemCode,
        binCode: binCode ?? this.binCode,
        defaultBin: defaultBin,
        requiredQty: requiredQty,
        warehouseCode: warehouseCode,
        pickedQty: pickedQty ?? this.pickedQty,
        batches: batches,
        serials: serials ?? this.serials,
        pickedByBin: pickedByBin,
        batchesByBin: batchesByBin,
        serialsByBin: serialsByBin,
        request: request,
      );
}

@immutable
class PickList {
  const PickList({
    required this.absEntry,
    required this.salesOrderNum,
    required this.customer,
    required this.shipTo,
    required this.pickDate,
    required this.warehouseCode,
    required this.lines,
    this.priority = Priority.normal,
    this.reserveInvoiceNum,
    this.transferRequestNum,
    this.toWarehouse = '',
    this.delivered = false,
    this.deliveryNum,
  });

  final int absEntry;

  /// 0 when the list was released from a transfer request.
  final int salesOrderNum;
  final int? reserveInvoiceNum;

  /// The transfer request the list was released from, and the warehouse its
  /// goods go to. Null for a list that also holds lines of a sales order or
  /// reserve invoice: that one is named instead.
  final int? transferRequestNum;
  final String toWarehouse;
  final BusinessPartner customer;
  final String shipTo;
  final DateTime pickDate;
  final String warehouseCode;
  final List<PickLine> lines;
  final Priority priority;
  final bool delivered;
  final int? deliveryNum;

  /// The document the list is named after.
  (SapObject, int) get source => switch (transferRequestNum) {
        final n? => (SapObject.transferRequest, n),
        null => (SapObject.salesOrder, salesOrderNum),
      };

  /// Who the goods are for: the customer, or for a transfer request the
  /// warehouses they go from and to.
  String get title => transferRequestNum == null ? customer.name : '$warehouseLabel → $toWarehouse';

  /// Without the lines that are not delivered ([PickLine.request]).
  PickList get forDelivery => copyWith(lines: [for (final l in lines) if (l.request == null) l]);

  /// Only the lines that leave with a stock transfer, named after their
  /// transfer request.
  PickList get forTransfer {
    final own = [for (final l in lines) if (l.request != null) l];
    return PickList(
      absEntry: absEntry,
      salesOrderNum: 0,
      transferRequestNum: own.firstOrNull?.request!.docNum,
      toWarehouse: {for (final l in own) l.request!.toWarehouse}.join(', '),
      customer: customer,
      shipTo: '',
      pickDate: pickDate,
      warehouseCode: own.isEmpty ? warehouseCode : warehouseOf(own.first),
      lines: own,
      priority: priority,
      delivered: delivered,
    );
  }

  /// The transfer requests of the lines, and the warehouses they go to.
  List<int> get requestNums => {for (final l in lines) ?l.request?.docNum}.toList();
  List<String> get toWarehouses => {for (final l in lines) ?l.request?.toWarehouse}.toList();

  double get toTransferTotal => lines.fold(0, (s, l) => s + l.toTransfer);

  /// Warehouse [line] is picked in.
  String warehouseOf(PickLine line) => line.warehouseCode.isEmpty ? warehouseCode : line.warehouseCode;

  /// Every warehouse the lines are picked in, the first line's first.
  List<String> get warehouses => {for (final l in lines) warehouseOf(l)}.where((w) => w.isNotEmpty).toList();

  /// [warehouses] for display, e.g. "MGS, FGS".
  String get warehouseLabel => warehouses.isEmpty ? warehouseCode : warehouses.join(', ');

  double get requiredTotal => lines.fold(0, (s, l) => s + l.requiredQty);
  double get pickedTotal => lines.fold(0, (s, l) => s + l.pickedQty);
  double get progress => requiredTotal == 0 ? 0 : (pickedTotal / requiredTotal).clamp(0, 1);
  int get completedLines => lines.where((l) => l.isComplete).length;
  bool get overPicked => lines.any((l) => l.overPicked > 0);

  PickStatus get status {
    if (delivered) return PickStatus.delivered;
    if (lines.every((l) => l.isComplete)) return PickStatus.picked;
    if (lines.any((l) => l.pickedQty > 0)) return PickStatus.partiallyPicked;
    return PickStatus.released;
  }

  PickList copyWith({List<PickLine>? lines, bool? delivered, int? deliveryNum}) => PickList(
        absEntry: absEntry,
        salesOrderNum: salesOrderNum,
        reserveInvoiceNum: reserveInvoiceNum,
        transferRequestNum: transferRequestNum,
        toWarehouse: toWarehouse,
        customer: customer,
        shipTo: shipTo,
        pickDate: pickDate,
        warehouseCode: warehouseCode,
        lines: lines ?? this.lines,
        priority: priority,
        delivered: delivered ?? this.delivered,
        deliveryNum: deliveryNum ?? this.deliveryNum,
      );
}

// ---------------------------------------------------------------------------
// Inventory transfer request (OWTQ).
// ---------------------------------------------------------------------------

enum RequestStatus { open, partiallyTransferred, closed }

@immutable
class TransferRequestLine {
  const TransferRequestLine({
    required this.lineNum,
    required this.itemCode,
    required this.quantity,
    this.transferredQty = 0,
  });

  final int lineNum;
  final String itemCode;
  final double quantity;
  final double transferredQty;

  double get openQty => (quantity - transferredQty).clamp(0, double.infinity);

  TransferRequestLine copyWith({double? transferredQty}) => TransferRequestLine(
        lineNum: lineNum,
        itemCode: itemCode,
        quantity: quantity,
        transferredQty: transferredQty ?? this.transferredQty,
      );
}

@immutable
class TransferRequest {
  const TransferRequest({
    required this.docEntry,
    required this.docNum,
    required this.fromWarehouse,
    required this.toWarehouse,
    required this.docDate,
    required this.dueDate,
    required this.requester,
    required this.lines,
    this.remarks = '',
    this.createdOnDevice = false,
  });

  final int docEntry;
  final int docNum;
  final String fromWarehouse;
  final String toWarehouse;
  final DateTime docDate;
  final DateTime dueDate;
  final String requester;
  final List<TransferRequestLine> lines;
  final String remarks;
  final bool createdOnDevice;

  double get quantityTotal => lines.fold(0, (s, l) => s + l.quantity);
  double get transferredTotal => lines.fold(0, (s, l) => s + l.transferredQty);
  double get progress => quantityTotal == 0 ? 0 : transferredTotal / quantityTotal;

  RequestStatus get status {
    if (lines.every((l) => l.openQty <= 0)) return RequestStatus.closed;
    if (lines.any((l) => l.transferredQty > 0)) return RequestStatus.partiallyTransferred;
    return RequestStatus.open;
  }

  TransferRequest copyWith({List<TransferRequestLine>? lines}) => TransferRequest(
        docEntry: docEntry,
        docNum: docNum,
        fromWarehouse: fromWarehouse,
        toWarehouse: toWarehouse,
        docDate: docDate,
        dueDate: dueDate,
        requester: requester,
        lines: lines ?? this.lines,
        remarks: remarks,
        createdOnDevice: createdOnDevice,
      );
}

// ---------------------------------------------------------------------------
// Inventory counting (OINC).
// ---------------------------------------------------------------------------

enum CountingStatus { open, inProgress, completed }

@immutable
class CountLine {
  const CountLine({
    required this.lineNum,
    required this.itemCode,
    required this.binCode,
    required this.expectedQty,
    this.countedQty,
    this.batches = const {},
    this.serials = const [],
    this.unexpected = false,
  });

  final int lineNum;
  final String itemCode;
  final String binCode;
  final double expectedQty;
  final double? countedQty;

  /// Counted quantity per batch, and the serials counted, as SAP holds them.
  final Map<String, double> batches;
  final List<String> serials;

  /// Found during counting but not part of the expected bin content.
  final bool unexpected;

  bool get isCounted => countedQty != null;
  double get variance => (countedQty ?? expectedQty) - expectedQty;

  CountLine copyWith({double? countedQty, bool clearCount = false}) => CountLine(
        lineNum: lineNum,
        itemCode: itemCode,
        binCode: binCode,
        expectedQty: expectedQty,
        countedQty: clearCount ? null : (countedQty ?? this.countedQty),
        batches: batches,
        serials: serials,
        unexpected: unexpected,
      );
}

@immutable
class InventoryCounting {
  const InventoryCounting({
    required this.docEntry,
    required this.docNum,
    required this.warehouseCode,
    required this.title,
    required this.countDate,
    required this.lines,
    this.completed = false,
  });

  final int docEntry;
  final int docNum;
  final String warehouseCode;
  final String title;
  final DateTime countDate;
  final List<CountLine> lines;
  final bool completed;

  List<String> get bins {
    final set = <String>{for (final l in lines) l.binCode};
    return set.toList()..sort();
  }

  double get progress => bins.isEmpty ? 0 : countedBins.length / bins.length;

  /// The bins with every item counted. One with only zeros is not among them
  /// while the document is open: it was found empty, or was set to zero in SAP
  /// to be counted again, and SAP does not tell which.
  Set<String> get countedBins => {
        for (final l in lines) if (l.isCounted && (completed || l.countedQty! > 0)) l.binCode,
      }.difference({for (final l in lines) if (!l.isCounted) l.binCode});

  /// As in the old app a counted bin is not counted again, unless its counted
  /// quantities are set to zero in SAP.
  bool isLocked(String bin) => countedBins.contains(bin);

  /// SAP holds a zero for every item of [bin] (see [countedBins]).
  bool isZero(String bin) {
    final own = lines.where((l) => l.binCode == bin);
    return own.isNotEmpty && own.every((l) => l.countedQty == 0);
  }

  CountingStatus get status {
    if (completed) return CountingStatus.completed;
    if (lines.any((l) => l.isCounted)) return CountingStatus.inProgress;
    return CountingStatus.open;
  }

  InventoryCounting copyWith({List<CountLine>? lines, bool? completed}) =>
      InventoryCounting(
        docEntry: docEntry,
        docNum: docNum,
        warehouseCode: warehouseCode,
        title: title,
        countDate: countDate,
        lines: lines ?? this.lines,
        completed: completed ?? this.completed,
      );
}

// ---------------------------------------------------------------------------
// Activity log entry (documents posted on this device).
// ---------------------------------------------------------------------------

@immutable
class ActivityEntry {
  const ActivityEntry({
    required this.id,
    required this.object,
    required this.docNum,
    required this.timestamp,
    required this.lineCount,
    required this.quantity,
    required this.summary,
    required this.user,
    this.userCode = '',
  });

  final String id;
  final SapObject object;
  final int docNum;
  final DateTime timestamp;
  final int lineCount;
  final double quantity;

  /// Short description, e.g. "Nordwerk Fasteners GmbH" or "01-RECV → 01-A-02-03".
  final String summary;

  /// Display name of the user who posted.
  final String user;

  /// SAP user code of the user who posted; empty for entries saved before
  /// it was recorded.
  final String userCode;
}

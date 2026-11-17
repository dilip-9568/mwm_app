import 'package:flutter/foundation.dart';

/// Quantity of one item in one bin, optionally for one batch or serial.
/// Mirrors OIBQ/OBBQ/OSBQ in SAP Business One.
@immutable
class StockRecord {
  const StockRecord({
    required this.itemCode,
    required this.warehouseCode,
    required this.binCode,
    required this.quantity,
    this.batch,
    this.serial,
    this.expiry,
    this.receivedOn,
  });

  final String itemCode;
  final String warehouseCode;
  final String binCode;
  final double quantity;
  final String? batch;
  final String? serial;
  final DateTime? expiry;
  final DateTime? receivedOn;

  StockRecord copyWith({double? quantity}) => StockRecord(
        itemCode: itemCode,
        warehouseCode: warehouseCode,
        binCode: binCode,
        quantity: quantity ?? this.quantity,
        batch: batch,
        serial: serial,
        expiry: expiry,
        receivedOn: receivedOn,
      );

  bool sameKey(String item, String bin, String? batch, String? serial) =>
      itemCode == item && binCode == bin && this.batch == batch && this.serial == serial;
}

@immutable
class PalletLine {
  const PalletLine({required this.itemCode, required this.quantity, this.batch, this.serial});
  final String itemCode;
  final double quantity;
  final String? batch;
  final String? serial;
}

/// A logistic unit identified by an SSCC (NVE in German logistics).
@immutable
class Pallet {
  const Pallet({
    required this.sscc,
    required this.warehouseCode,
    required this.binCode,
    required this.lines,
    required this.packedOn,
    required this.origin,
    this.weightKg,
  });

  final String sscc;
  final String warehouseCode;
  final String binCode;
  final List<PalletLine> lines;
  final DateTime packedOn;
  final String origin;
  final double? weightKg;
}

/// Aggregated stock figures for an item.
@immutable
class ItemStockSummary {
  const ItemStockSummary({
    required this.itemCode,
    required this.onHand,
    required this.committed,
    required this.byWarehouse,
  });

  final String itemCode;
  final double onHand;
  final double committed;
  final Map<String, double> byWarehouse;

  double get available => onHand - committed;
}

/// One batch of an item from the batch master (SAP OBTN / Service Layer
/// `BatchNumberDetails`) with the quantity currently in stock.
@immutable
class BatchInfo {
  const BatchInfo({required this.itemCode, required this.batch, required this.onHand, this.expiry, this.admissionDate});

  final String itemCode;
  final String batch;
  final double onHand;
  final DateTime? expiry;

  /// First receipt of the batch (OBTN.InDate).
  final DateTime? admissionDate;
}

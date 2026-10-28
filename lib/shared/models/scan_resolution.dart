import 'package:flutter/foundation.dart';

import '../../core/scanner/barcode_parser.dart';
import 'item.dart';
import 'location.dart';
import 'stock.dart';

/// What a scanned barcode refers to after resolving it against master data.
enum ScanTarget { item, bin, warehouse, pallet, serial, unknown }

@immutable
class ScanResolution {
  const ScanResolution({
    required this.parsed,
    required this.target,
    this.item,
    this.bin,
    this.warehouse,
    this.pallet,
    this.serialRecord,
  });

  final ParsedBarcode parsed;
  final ScanTarget target;
  final Item? item;
  final BinLocation? bin;
  final Warehouse? warehouse;
  final Pallet? pallet;

  /// Where a scanned serial number currently is in stock.
  final StockRecord? serialRecord;

  String? get batch => parsed.batch;
  String? get serial => parsed.serial ?? serialRecord?.serial;
  double? get quantity => parsed.quantity;
  DateTime? get expiry => parsed.expiry;
  String get code => parsed.normalized;
}

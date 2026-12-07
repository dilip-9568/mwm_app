import 'package:flutter/foundation.dart';

import '../../core/scanner/barcode_parser.dart';
import '../../core/scanner/scan_notice.dart';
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
    this.defaultBin,
    this.inactiveBin = false,
  });

  final ParsedBarcode parsed;
  final ScanTarget target;
  final Item? item;
  final BinLocation? bin;
  final Warehouse? warehouse;
  final Pallet? pallet;

  /// Where a scanned serial number currently is in stock.
  final StockRecord? serialRecord;

  /// The scanned warehouse's default bin, if it has one.
  final BinLocation? defaultBin;

  /// An unknown scan that is a bin code which is inactive in SAP.
  final bool inactiveBin;

  /// Notice for a scan that resolved to nothing usable.
  NoticeCode get unknownNotice => inactiveBin ? NoticeCode.binInactive : NoticeCode.unknownBarcode;

  /// Legacy rule on scan pages: a warehouse code stands for its default bin.
  /// Other scans, and warehouses without one, are returned unchanged.
  ScanResolution get asLocationScan => target == ScanTarget.warehouse && defaultBin != null
      ? ScanResolution(parsed: parsed, target: ScanTarget.bin, bin: defaultBin, warehouse: warehouse)
      : this;

  /// A warehouse that uses bins was scanned, but it has no default bin, so
  /// the scan cannot stand for a bin location.
  bool get lacksDefaultBin => target == ScanTarget.warehouse && defaultBin == null && (warehouse?.binManaged ?? false);

  String? get batch => parsed.batch;
  String? get serial => parsed.serial ?? serialRecord?.serial;
  double? get quantity => parsed.quantity;
  DateTime? get expiry => parsed.expiry;
  String get code => parsed.normalized;
}

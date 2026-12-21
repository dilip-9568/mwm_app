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
    this.contents = const [],
  }) : palletLine = null;

  /// One row of a scanned pallet, read as a scan of its item (legacy
  /// `AddScanRow(NveRaw)`): batch or serial and quantity come from the
  /// NVE table. An item code SAP does not know resolves to [ScanTarget.unknown].
  const ScanResolution.palletLine({required this.parsed, required this.item, required PalletLine this.palletLine})
      : target = item == null ? ScanTarget.unknown : ScanTarget.item,
        bin = null,
        warehouse = null,
        pallet = null,
        serialRecord = null,
        defaultBin = null,
        inactiveBin = false,
        contents = const [];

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

  /// For a pallet scan: one item scan per row of the NVE table, which every
  /// workflow handles as if each had been scanned on its own.
  final List<ScanResolution> contents;

  /// The NVE table row this item scan stands for.
  final PalletLine? palletLine;

  /// Notice for a scan that resolved to nothing usable, as on the legacy
  /// terminal: an SSCC is an NVE missing from SAP's NVE table, a GS1 label
  /// names an item SAP lacks ("ItemNotFoundInB1"). Said with [unknownArgs].
  NoticeCode get unknownNotice => inactiveBin
      ? NoticeCode.binInactive
      : parsed.format == BarcodeFormat.sscc
          ? NoticeCode.nveNotFound
          : _labelItem != null
              ? NoticeCode.itemNotInSap
              : NoticeCode.unknownBarcode;

  Map<String, String> get unknownArgs => {'code': _labelItem ?? code};

  /// The item a GS1 label names: AI 240 + container, else its GTIN.
  String? get _labelItem => parsed.format == BarcodeFormat.gs1 ? parsed.itemCode ?? parsed.gtin : null;

  /// Legacy rule on scan pages: a warehouse code stands for its default bin.
  /// Other scans, and warehouses without one, are returned unchanged.
  ScanResolution get asLocationScan => target == ScanTarget.warehouse && defaultBin != null
      ? ScanResolution(parsed: parsed, target: ScanTarget.bin, bin: defaultBin, warehouse: warehouse)
      : this;

  /// A warehouse that uses bins was scanned, but it has no default bin, so
  /// the scan cannot stand for a bin location.
  bool get lacksDefaultBin => target == ScanTarget.warehouse && defaultBin == null && (warehouse?.binManaged ?? false);

  String? get batch => palletLine == null ? parsed.batch : palletLine!.batch;
  String? get serial => palletLine == null ? parsed.serial ?? serialRecord?.serial : palletLine!.serial;
  double? get quantity => palletLine?.quantity ?? parsed.quantity;

  /// The quantity one scan of this label stands for (AI 30/37/310n of a
  /// 2D DataMatrix, e.g. a 2.5 kg tin): the row's +/− step. Null for a
  /// pallet row, whose quantity is that row's total, not a pack size.
  double? get packQuantity {
    final q = palletLine == null ? parsed.quantity : null;
    return q != null && q > 0 ? q : null;
  }
  DateTime? get expiry => palletLine == null ? parsed.expiry : palletLine!.expiry;
  String get code => palletLine?.itemCode ?? parsed.normalized;
}

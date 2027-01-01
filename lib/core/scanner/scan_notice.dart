import 'package:flutter/foundation.dart';

/// Outcome of processing one scan. Drives colour, sound and haptics.
enum ScanTone { success, info, warning, error }

/// Language-neutral message codes produced by scan handlers.
/// The UI maps them to localized text (see `notice_text.dart`).
enum NoticeCode {
  ready,
  itemAdded,
  qtyIncreased,
  sourceSet,
  targetSet,
  palletAdded,
  palletItemUnknown,
  nveNotFound,
  itemNotInSap,
  unknownBarcode,
  binInactive,
  duplicateSerial,
  duplicateBarcode,
  scanSourceFirst,
  scanTargetFirst,
  scanBinFirst,
  noItemCost,
  noUnitPrice,
  saveSourceBinMissing,
  saveTargetBinMissing,
  saveSourceWhsMissing,
  saveTargetWhsMissing,
  saveBatchMissing,
  serialNotInSource,
  notInStock,
  insufficientStock,
  batchRequired,
  serialRequired,
  serialAssigned,
  locationUnlocked,
  itemNotOnDocument,
  notPicked,
  exceedsOpen,
  scanSplit,
  lineComplete,
  allComplete,
  binConfirmed,
  wrongBin,
  binCounted,
  wrongBatch,
  lineVerified,
  alreadyVerified,
  counted,
  unexpectedItem,
  wrongWarehouse,
  noDefaultBin,
  infoResult,
  lineRemoved,
  listCleared,
  rowLocationSet,
  rowLocationMissing,
  scanRowBin,
  rowsTargetSet,
  labelFilled,
  scanItemLabel,
  scansRestored,
  scansMisfit,
  scansPartInSap,
  scansInSap,
  noStockRight,
}

/// A message shown under the scan field after a scan or action.
@immutable
class ScanNotice {
  ScanNotice(this.tone, this.code, [this.args = const {}]) : id = _seq++;

  /// The first message of a screen. One that checks stock at the scan says
  /// at once when SAP does not let the user read it ([canReadStock]).
  ScanNotice.ready({bool canReadStock = true})
      : this(canReadStock ? ScanTone.info : ScanTone.error, canReadStock ? NoticeCode.ready : NoticeCode.noStockRight);

  static int _seq = 0;

  final ScanTone tone;
  final NoticeCode code;
  final Map<String, String> args;

  /// Unique per notice so the UI can animate identical consecutive messages.
  final int id;

  String arg(String key) => args[key] ?? '';
}

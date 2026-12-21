import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/scanner/scan_notice.dart';
import '../../../core/utilities/formatters.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/location.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/repositories/document_repositories.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/transaction/pallet_scan.dart';
import '../../../shared/validation/validators.dart';

final openPurchaseOrdersProvider = FutureProvider.autoDispose<List<PurchaseOrder>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(purchaseOrderRepositoryProvider).openOrders();
});

@immutable
class GrpoState {
  const GrpoState({
    required this.po,
    required this.items,
    required this.receipt,
    required this.destination,
    this.destinations = const {},
    this.destinationLocked = true,
    this.selected,
    this.notice,
    this.scannedCodes = const {},
  });

  final PurchaseOrder po;
  final Map<String, Item> items;

  /// Line number → quantity being received now.
  final Map<int, ReceiptLineDraft> receipt;
  /// Bin shown in the header: the one the last scan or selected line uses.
  final LocationRef destination;

  /// Receiving bin per warehouse. A PO may have lines in several warehouses
  /// (MGS and FGS), as in the old app: each line is received into the bin of
  /// its own warehouse, and a scanned bin becomes its warehouse's bin.
  final Map<String, LocationRef> destinations;
  final bool destinationLocked;
  final int? selected;
  final ScanNotice? notice;
  final Set<String> scannedCodes;

  ReceiptLineDraft draftFor(int lineNum) => receipt[lineNum] ?? const ReceiptLineDraft();

  /// Lines listed on the scan screen: open, and not yet scanned in full.
  List<PoLine> get toScanLines =>
      [for (final l in po.lines) if (l.openQty > 0 && draftFor(l.lineNum).quantity < l.openQty) l];

  /// Bin [line] is received into.
  LocationRef destinationFor(PoLine line) => destinations[po.warehouseOf(line)] ?? destination;

  /// Lines being received now (quantity > 0).
  Iterable<PoLine> get activePoLines => po.lines.where((l) => draftFor(l.lineNum).quantity > 0);

  /// The bins this receipt goes to, for display ("MGS-REC, FGS-90-9-9").
  String get destinationLabel {
    final used = {for (final l in activePoLines) destinationFor(l).label};
    return used.isEmpty ? destination.label : used.join(', ');
  }

  /// Every line being received has a bin where its warehouse needs one.
  bool get allHaveBins => activePoLines.every((l) => destinationFor(l).hasBin);
  double get totalNow => receipt.values.fold(0, (s, d) => s + d.quantity);
  int get activeLines => receipt.values.where((d) => d.quantity > 0).length;
  int get serialCount => receipt.values.fold(0, (s, d) => s + d.serials.length);

  GrpoState copyWith({
    Map<int, ReceiptLineDraft>? receipt,
    LocationRef? destination,
    Map<String, LocationRef>? destinations,
    bool? destinationLocked,
    int? selected,
    ScanNotice? notice,
    Set<String>? scannedCodes,
  }) =>
      GrpoState(
        po: po,
        items: items,
        receipt: receipt ?? this.receipt,
        destination: destination ?? this.destination,
        destinations: destinations ?? this.destinations,
        destinationLocked: destinationLocked ?? this.destinationLocked,
        selected: selected ?? this.selected,
        notice: notice ?? this.notice,
        scannedCodes: scannedCodes ?? this.scannedCodes,
      );
}

class GrpoController extends AsyncNotifier<GrpoState> {
  GrpoController(this.docEntry);
  final int docEntry;

  @override
  Future<GrpoState> build() async {
    final po = await ref.read(purchaseOrderRepositoryProvider).order(docEntry);
    final items = await ref.read(inventoryRepositoryProvider).items(po.lines.map((l) => l.itemCode));
    final all = await ref.read(inventoryRepositoryProvider).warehouses();
    // Each warehouse receives into its default (receiving) bin. Warehouses
    // without bins use the warehouse code, which postings ignore.
    LocationRef defaultIn(String code) {
      final whs = all.where((w) => w.code == code).firstOrNull;
      return LocationRef(code, whs == null || whs.binManaged ? whs?.defaultBin : code);
    }

    final destinations = {for (final w in {po.warehouseCode, ...po.warehouses}) w: defaultIn(w)};
    return GrpoState(
      po: po,
      items: items,
      receipt: const {},
      destination: destinations[po.warehouseCode]!,
      destinations: destinations,
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
  }

  GrpoState get _s => state.requireValue;
  void _emit(GrpoState s) => state = AsyncData(s);

  ScanTone _say(ScanTone tone, NoticeCode code, [Map<String, String> args = const {}]) {
    _emit(_s.copyWith(notice: ScanNotice(tone, code, args)));
    return tone;
  }

  void _setDraft(int lineNum, ReceiptLineDraft d) => _emit(_s.copyWith(receipt: {..._s.receipt, lineNum: d}, selected: lineNum));

  Future<ScanTone> handleScan(String raw) async {
    final scanned = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!ref.mounted) return ScanTone.error;
    // Legacy rule: a warehouse code stands for its default bin.
    if (scanned.lacksDefaultBin) {
      return _say(ScanTone.error, NoticeCode.noDefaultBin, {'warehouse': scanned.warehouse!.code});
    }
    final res = scanned.asLocationScan;
    final s = _s;
    switch (res.target) {
      case ScanTarget.bin:
        // A bin of any warehouse the PO's lines use (old app: each line takes
        // the warehouse of its bin). It becomes that warehouse's bin.
        if (!s.po.warehouses.contains(res.bin!.warehouseCode)) {
          return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': s.po.warehouseLabel});
        }
        final bin = LocationRef(res.bin!.warehouseCode, res.bin!.code);
        if (s.destinationLocked && s.destination == bin) {
          // Scanning the locked bin again releases it, as on the legacy terminal.
          _emit(s.copyWith(destinationLocked: false));
          return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': bin.label});
        }
        // Any other bin replaces the locked one and is locked in its place.
        _emit(s.copyWith(
            destination: bin, destinations: {...s.destinations, bin.warehouseCode: bin}, destinationLocked: true));
        return _say(ScanTone.success, NoticeCode.targetSet, {'location': res.bin!.code});
      case ScanTarget.warehouse:
        final code = res.warehouse!.code;
        if (!s.po.warehouses.contains(code)) {
          return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': s.po.warehouseLabel});
        }
        final loc = s.destinations[code] ?? LocationRef(code);
        _emit(s.copyWith(destination: loc));
        return _say(ScanTone.info, NoticeCode.targetSet, {'location': loc.label});
      case ScanTarget.item:
        return await _receiveItem(res);
      case ScanTarget.serial:
        return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': res.serial ?? res.code});
      case ScanTarget.pallet:
        return await _receivePallet(res);
      case ScanTarget.unknown:
        return _say(ScanTone.error, res.unknownNotice, res.unknownArgs);
    }
  }

  Future<ScanTone> _receiveItem(ScanResolution res) async {
    final item = res.item!;
    final candidates = _s.po.lines.where((l) => l.itemCode == item.code).toList();
    if (candidates.isEmpty) {
      return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': item.code});
    }
    final line =
        candidates.firstWhere((l) => _s.draftFor(l.lineNum).quantity < l.openQty, orElse: () => candidates.first);
    // A PO line without a unit price cannot be received: SAP refuses the
    // GR from Order, so the scan is refused straight away.
    if (line.unitPrice != null && line.unitPrice! <= 0) {
      return _say(ScanTone.error, NoticeCode.noUnitPrice, {'item': item.code, 'order': 'OPOR ${_s.po.docNum}'});
    }
    // Legacy price rule (CIT_EWS AddGoodsReceipt, extended to GRPO by user
    // decision 2026-12-16): with perpetual inventory the item needs a cost
    // (OITW.AvgPrice) above zero in the receiving warehouse (the line's).
    final whs = _s.destinationFor(line).warehouseCode;
    final cost = await ref.read(inventoryRepositoryProvider).warehouseCost(item.code, whs);
    if (!ref.mounted) return ScanTone.error;
    if (cost != null && cost <= 0) {
      return _say(ScanTone.error, NoticeCode.noItemCost, {'item': item.code, 'warehouse': whs});
    }
    // The header shows where this line goes.
    _emit(_s.copyWith(destination: _s.destinationFor(line)));
    final s = _s;
    final d = s.draftFor(line.lineNum);
    final qty = res.quantity ?? 1;
    if (d.quantity + qty > line.openQty) {
      return _say(ScanTone.error, NoticeCode.exceedsOpen, {'item': item.code, 'open': Fmt.qty(line.openQty)});
    }

    if (item.isSerial) {
      final serial = res.serial;
      if (serial == null) return _say(ScanTone.warning, NoticeCode.serialRequired, {'item': item.code});
      final allSerials = s.receipt.values.expand((r) => r.serials);
      if (allSerials.contains(serial) || res.serialRecord != null) {
        return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
      }
      _setDraft(line.lineNum, d.copyWith(quantity: d.quantity + 1, serials: [...d.serials, serial]));
      return _progressNotice(line, d.quantity + 1, item);
    }

    if (item.isBatch && res.batch != null && d.batch != null && d.batch != res.batch && d.quantity > 0) {
      return _say(ScanTone.warning, NoticeCode.wrongBatch, {'expected': d.batch!});
    }
    // A label's batch and expiry are kept only for a batch-managed item.
    _setDraft(
      line.lineNum,
      item.isBatch
          ? d.copyWith(
              quantity: d.quantity + qty,
              batch: res.batch ?? d.batch,
              expiry: res.expiry ?? d.expiry,
              step: res.packQuantity,
            )
          : d.copyWith(quantity: d.quantity + qty, step: res.packQuantity),
    );
    if (item.isBatch && (res.batch ?? d.batch) == null) {
      return _say(ScanTone.warning, NoticeCode.batchRequired, {'item': item.code});
    }
    return _progressNotice(line, d.quantity + qty, item);
  }

  ScanTone _progressNotice(PoLine line, double now, Item item) {
    if (now >= line.openQty) return _say(ScanTone.success, NoticeCode.lineComplete, {'item': item.code});
    return _say(ScanTone.success, NoticeCode.qtyIncreased, {'item': item.code, 'qty': Fmt.qty(now)});
  }

  /// Each NVE row is received as a scan of its item, into the receiving
  /// bin of its PO line (legacy: template rows matched per NVE row).
  Future<ScanTone> _receivePallet(ScanResolution res) async {
    final pallet = res.pallet!;
    if (_s.scannedCodes.contains(pallet.sscc)) {
      return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': pallet.sscc});
    }
    final before = _s;
    final tone = await scanPalletContents(
      res,
      scanLine: _receiveItem,
      notice: () => _s.notice,
      rollback: (keep) => _emit(before.copyWith(notice: keep)),
      say: _say,
      mounted: () => ref.mounted,
    );
    if (tone != ScanTone.error && ref.mounted) _emit(_s.copyWith(scannedCodes: {..._s.scannedCodes, pallet.sscc}));
    return tone;
  }

  void select(int lineNum) => _emit(_s.copyWith(
        selected: lineNum,
        destination: _s.destinationFor(_s.po.lines.firstWhere((l) => l.lineNum == lineNum)),
      ));

  /// Tab: the next listed line (still to scan).
  void selectNext() {
    final lines = _s.toScanLines;
    if (lines.isEmpty) return;
    final idx = lines.indexWhere((l) => l.lineNum == _s.selected);
    select(lines[(idx + 1) % lines.length].lineNum);
  }

  void updateDraft(int lineNum, ReceiptLineDraft d) => _setDraft(lineNum, d);

  void clearLine(int lineNum) {
    final next = {..._s.receipt}..remove(lineNum);
    _emit(_s.copyWith(receipt: next, notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _itemCode(lineNum)})));
  }

  /// "Remove all": discards everything received on this screen.
  void clearAll() => _emit(_s.copyWith(
        receipt: const {},
        scannedCodes: const {},
        notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
      ));

  String _itemCode(int lineNum) => _s.po.lines.firstWhere((l) => l.lineNum == lineNum).itemCode;

  void setDestination(LocationRef loc) => _emit(_s.copyWith(
        destination: loc,
        destinations: {..._s.destinations, loc.warehouseCode: loc},
        destinationLocked: true,
        notice: ScanNotice(ScanTone.success, NoticeCode.targetSet, {'location': loc.label}),
      ));

  void toggleLock() => _emit(_s.copyWith(destinationLocked: !_s.destinationLocked));

  List<ValidationIssue> validate() =>
      DocumentValidators.goodsReceiptPo(_s.po, _s.receipt, _s.items, hasBin: _s.allHaveBins);

  Future<PostingResult> post() async {
    final s = _s;
    final inputs = [
      for (final e in s.receipt.entries.where((e) => e.value.quantity > 0))
        ReceiptLineInput(
          lineNum: e.key,
          quantity: e.value.quantity,
          batch: e.value.batch,
          serials: e.value.serials,
          expiry: e.value.expiry,
          to: s.destinationFor(s.po.lines.firstWhere((l) => l.lineNum == e.key)),
        ),
    ];
    final result = await ref
        .read(purchaseOrderRepositoryProvider)
        .postReceipt(docEntry, s.destination, inputs, user: ref.read(currentUserNameProvider));
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) ref.invalidateSelf();
    return result;
  }
}

final grpoControllerProvider =
    AsyncNotifierProvider.autoDispose.family<GrpoController, GrpoState, int>(GrpoController.new);

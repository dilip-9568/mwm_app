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
    this.destinationLocked = true,
    this.selected,
    this.notice,
    this.scannedCodes = const {},
  });

  final PurchaseOrder po;
  final Map<String, Item> items;

  /// Line number → quantity being received now.
  final Map<int, ReceiptLineDraft> receipt;
  final LocationRef destination;
  final bool destinationLocked;
  final int? selected;
  final ScanNotice? notice;
  final Set<String> scannedCodes;

  ReceiptLineDraft draftFor(int lineNum) => receipt[lineNum] ?? const ReceiptLineDraft();
  double get totalNow => receipt.values.fold(0, (s, d) => s + d.quantity);
  int get activeLines => receipt.values.where((d) => d.quantity > 0).length;
  int get serialCount => receipt.values.fold(0, (s, d) => s + d.serials.length);

  GrpoState copyWith({
    Map<int, ReceiptLineDraft>? receipt,
    LocationRef? destination,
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
    final items = await ref.read(itemCatalogProvider.future);
    final whs = (await ref.read(inventoryRepositoryProvider).warehouses())
        .where((w) => w.code == po.warehouseCode)
        .firstOrNull;
    return GrpoState(
      po: po,
      items: items,
      receipt: const {},
      // Receive into the warehouse's default (receiving) bin. Warehouses
      // without bins use the warehouse code, which postings ignore.
      destination: LocationRef(
        po.warehouseCode,
        whs == null || whs.binManaged ? whs?.defaultBin : po.warehouseCode,
      ),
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
        if (res.bin!.warehouseCode != s.po.warehouseCode) {
          return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': s.po.warehouseCode});
        }
        final bin = LocationRef(res.bin!.warehouseCode, res.bin!.code);
        if (s.destinationLocked && s.destination == bin) {
          // Scanning the locked bin again releases it, as on the legacy terminal.
          _emit(s.copyWith(destinationLocked: false));
          return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': bin.label});
        }
        // Any other bin replaces the locked one and is locked in its place.
        _emit(s.copyWith(destination: bin, destinationLocked: true));
        return _say(ScanTone.success, NoticeCode.targetSet, {'location': res.bin!.code});
      case ScanTarget.warehouse:
        if (res.warehouse!.code != s.po.warehouseCode) {
          return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': s.po.warehouseCode});
        }
        return _say(ScanTone.info, NoticeCode.targetSet, {'location': s.destination.label});
      case ScanTarget.item:
        return await _receiveItem(res);
      case ScanTarget.serial:
        return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': res.serial ?? res.code});
      case ScanTarget.pallet:
        return _receivePallet(res);
      case ScanTarget.unknown:
        return _say(ScanTone.error, res.unknownNotice, {'code': res.code});
    }
  }

  Future<ScanTone> _receiveItem(ScanResolution res) async {
    final item = res.item!;
    if (!_s.po.lines.any((l) => l.itemCode == item.code)) {
      return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': item.code});
    }
    // Legacy price rule (CIT_EWS AddGoodsReceipt, extended to GRPO by user
    // decision 2026-12-16): with perpetual inventory the item needs a cost
    // (OITW.AvgPrice) above zero in the receiving warehouse.
    final whs = _s.destination.warehouseCode;
    final cost = await ref.read(inventoryRepositoryProvider).warehouseCost(item.code, whs);
    if (!ref.mounted) return ScanTone.error;
    if (cost != null && cost <= 0) {
      return _say(ScanTone.error, NoticeCode.noItemCost, {'item': item.code, 'warehouse': whs});
    }
    final s = _s;
    final candidates = s.po.lines.where((l) => l.itemCode == item.code).toList();
    final line = candidates.firstWhere((l) => s.draftFor(l.lineNum).quantity < l.openQty, orElse: () => candidates.first);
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
    _setDraft(
      line.lineNum,
      d.copyWith(quantity: d.quantity + qty, batch: res.batch ?? d.batch, expiry: res.expiry ?? d.expiry),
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

  ScanTone _receivePallet(ScanResolution res) {
    final pallet = res.pallet!;
    if (_s.scannedCodes.contains(pallet.sscc)) {
      return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': pallet.sscc});
    }
    var applied = 0;
    for (final pl in pallet.lines) {
      final line = _s.po.lines.where((l) => l.itemCode == pl.itemCode).firstOrNull;
      if (line == null) continue;
      final d = _s.draftFor(line.lineNum);
      final room = line.openQty - d.quantity;
      if (room <= 0) continue;
      final qty = pl.quantity > room ? room : pl.quantity;
      _setDraft(line.lineNum, d.copyWith(quantity: d.quantity + qty, batch: pl.batch ?? d.batch));
      applied++;
    }
    if (applied == 0) return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': pallet.sscc});
    _emit(_s.copyWith(scannedCodes: {..._s.scannedCodes, pallet.sscc}));
    return _say(ScanTone.success, NoticeCode.palletAdded, {'sscc': pallet.sscc, 'lines': '$applied'});
  }

  void select(int lineNum) => _emit(_s.copyWith(selected: lineNum));

  void selectNext() {
    final lines = _s.po.lines;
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
        destinationLocked: true,
        notice: ScanNotice(ScanTone.success, NoticeCode.targetSet, {'location': loc.label}),
      ));

  void toggleLock() => _emit(_s.copyWith(destinationLocked: !_s.destinationLocked));

  List<ValidationIssue> validate() =>
      DocumentValidators.goodsReceiptPo(_s.po, _s.receipt, _s.items, hasBin: _s.destination.hasBin);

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

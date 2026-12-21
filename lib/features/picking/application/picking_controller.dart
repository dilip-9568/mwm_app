import 'dart:math' as math;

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

final openPickListsProvider = FutureProvider.autoDispose<List<PickList>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(pickListRepositoryProvider).openPickLists();
});

@immutable
class PickingState {
  const PickingState({
    required this.pickList,
    required this.items,
    required this.pickedByBin,
    this.batches = const {},
    required this.serials,
    required this.bins,
    required this.current,
    this.binConfirmed = false,
    this.locked = false,
    this.unscannedQty = 0,
    this.unscannedBatches = const {},
    this.sourceBin,
    this.sourceWarehouse,
    this.notice,
    this.steps = const {},
  });

  final PickList pickList;
  final Map<String, Item> items;

  /// Quantity picked per line and source bin. A line can be picked from
  /// several bins: scanning another bin mid-line moves its next picks there.
  final Map<int, Map<String, double>> pickedByBin;

  /// Batches picked per line and bin (line -> bin -> batch -> quantity), as
  /// scanned: any batch of the item may be picked. A bin's quantity beyond
  /// its batches (entered by hand) gets batches from stock when saved.
  final Map<int, Map<String, Map<String, double>>> batches;
  final Map<int, List<String>> serials;

  /// Bin the next picks of each line come from (may be changed by the picker).
  final Map<int, String> bins;

  /// Quantity picked per line, over all its bins.
  Map<int, double> get picked => {
        for (final e in pickedByBin.entries) e.key: e.value.values.fold(0.0, (s, q) => s + q),
      };
  final int? current;

  /// The current line's bin was scanned (or chosen) by the picker.
  final bool binConfirmed;

  /// Header lock, set only by the picker: every pick comes from the line's
  /// bin as it is. Scanning or choosing a bin never switches it on.
  final bool locked;

  /// Quantity of the current line picked with the lock off before a bin was
  /// scanned for it. It sits on the line's planned bin until the picker
  /// scans or chooses the bin it really came from, which then takes it.
  final double unscannedQty;

  /// The batches within [unscannedQty]; they move with it to the bin.
  final Map<String, double> unscannedBatches;

  /// Old app lock-on (⊖): a bin scanned with no line selected. Every item
  /// scanned next is picked from it, whatever its line, until the same bin
  /// is scanned again (released) or another bin takes its place.
  final String? sourceBin;

  /// Warehouse of [sourceBin].
  final String? sourceWarehouse;
  final ScanNotice? notice;

  /// Line → the quantity on its last scanned 2D label (a 2.5 kg tin), which
  /// the keypad's quick-add chips step by.
  final Map<int, double> steps;
  double stepOf(int lineNum) => steps[lineNum] ?? 1;

  PickLine line(int lineNum) => pickList.lines.firstWhere((l) => l.lineNum == lineNum);

  /// Warehouse [lineNum] is picked in (lines may come from several).
  String warehouseOf(int lineNum) => pickList.warehouseOf(line(lineNum));
  PickLine? get currentLine => current == null ? null : line(current!);
  double pickedOf(int lineNum) => (pickedByBin[lineNum] ?? const {}).values.fold(0, (s, q) => s + q);

  /// Bins [lineNum] was picked from (quantity > 0), in scan order.
  Map<String, double> pickedBins(int lineNum) => {
        for (final e in (pickedByBin[lineNum] ?? const <String, double>{}).entries)
          if (e.value > 0) e.key: e.value,
      };
  /// Batches [lineNum] was picked in (quantity > 0) per bin.
  Map<String, Map<String, double>> pickedBatches(int lineNum) => {
        for (final e in (batches[lineNum] ?? const <String, Map<String, double>>{}).entries)
          if (e.value.values.any((q) => q > 0)) e.key: {for (final b in e.value.entries) if (b.value > 0) b.key: b.value},
      };

  /// Batches [lineNum] was picked in, over all its bins.
  Map<String, double> batchesOf(int lineNum) {
    final out = <String, double>{};
    for (final m in pickedBatches(lineNum).values) {
      for (final e in m.entries) {
        out[e.key] = (out[e.key] ?? 0) + e.value;
      }
    }
    return out;
  }

  bool isDone(PickLine l) => pickedOf(l.lineNum) >= l.requiredQty;

  /// Lines on the scan list. As in the old app, a line drops off as soon as
  /// it is fully picked (a bin scanned after it still takes its picks).
  List<PickLine> get shownLines => pickList.lines.where((l) => !isDone(l)).toList();
  int get doneLines => pickList.lines.where(isDone).length;
  double get progress => pickList.lines.isEmpty ? 0 : doneLines / pickList.lines.length;
  double get pickedTotal => picked.values.fold(0, (s, q) => s + q);
  bool get changed => pickList.lines.any((l) =>
      pickedOf(l.lineNum) != l.pickedQty ||
      bins[l.lineNum] != l.binCode ||
      !mapEquals(pickedBins(l.lineNum), savedBins(l)) ||
      !_sameBatches(pickedBatches(l.lineNum), l.batchesByBin));

  static bool _sameBatches(Map<String, Map<String, double>> a, Map<String, Map<String, double>> b) {
    bool sub(Map<String, Map<String, double>> x, Map<String, Map<String, double>> y) =>
        x.entries.every((e) => e.value.isEmpty || mapEquals(e.value, y[e.key]));
    return sub(a, b) && sub(b, a);
  }

  /// Bins and quantities [l] holds on the pick list in SAP.
  static Map<String, double> savedBins(PickLine l) =>
      l.pickedByBin.isNotEmpty ? l.pickedByBin : {if (l.pickedQty > 0) l.binCode: l.pickedQty};

  PickingState copyWith({
    Map<int, Map<String, double>>? pickedByBin,
    Map<int, Map<String, Map<String, double>>>? batches,
    Map<int, List<String>>? serials,
    Map<int, String>? bins,
    int? current,
    bool clearCurrent = false,
    bool? binConfirmed,
    bool? locked,
    double? unscannedQty,
    Map<String, double>? unscannedBatches,
    String? sourceBin,
    String? sourceWarehouse,
    bool clearSourceBin = false,
    ScanNotice? notice,
    Map<int, double>? steps,
  }) {
    final next = clearCurrent ? null : (current ?? this.current);
    final sameLine = next == this.current;
    final unscanned = unscannedQty ?? (sameLine ? this.unscannedQty : 0);
    return PickingState(
      pickList: pickList,
      items: items,
      pickedByBin: pickedByBin ?? this.pickedByBin,
      batches: batches ?? this.batches,
      serials: serials ?? this.serials,
      bins: bins ?? this.bins,
      current: next,
      binConfirmed: binConfirmed ?? this.binConfirmed,
      locked: locked ?? this.locked,
      // Unscanned picks belong to the current line: another line starts at 0.
      unscannedQty: unscanned,
      unscannedBatches: unscanned <= 0 ? const {} : unscannedBatches ?? (sameLine ? this.unscannedBatches : const {}),
      sourceBin: clearSourceBin ? null : sourceBin ?? this.sourceBin,
      sourceWarehouse: clearSourceBin ? null : sourceWarehouse ?? this.sourceWarehouse,
      notice: notice ?? this.notice,
      steps: steps ?? this.steps,
    );
  }
}

class PickingController extends AsyncNotifier<PickingState> {
  PickingController(this.absEntry);
  final int absEntry;

  /// On-hand stock per "item|bin", looked up once per session so scanning
  /// in a bin that has enough stays as fast as before.
  final _stock = <String, double>{};

  /// Batches SAP holds per "item|warehouse" (any bin), looked up again
  /// when a scanned batch is not among them.
  final _batchesInSap = <String, Set<String>>{};

  @override
  Future<PickingState> build() async {
    _stock.clear();
    _batchesInSap.clear();
    _pallets.clear();
    final pl = await ref.read(pickListRepositoryProvider).pickList(absEntry);
    final items = await ref.read(inventoryRepositoryProvider).items(pl.lines.map((l) => l.itemCode));
    return PickingState(
      pickList: pl,
      items: items,
      // A line saved from several bins comes back as 4 + 4 + 2, not 10 in one.
      pickedByBin: {for (final l in pl.lines) l.lineNum: {...PickingState.savedBins(l)}},
      batches: {
        for (final l in pl.lines) l.lineNum: {for (final e in l.batchesByBin.entries) e.key: {...e.value}},
      },
      serials: {for (final l in pl.lines) l.lineNum: l.serials},
      bins: {for (final l in pl.lines) l.lineNum: l.binCode},
      // No line is selected until the picker taps one or scans a bin/item.
      current: null,
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
  }

  PickingState get _s => state.requireValue;
  void _emit(PickingState s) => state = AsyncData(s);

  ScanTone _say(ScanTone tone, NoticeCode code, [Map<String, String> args = const {}]) {
    _emit(_s.copyWith(notice: ScanNotice(tone, code, args)));
    return tone;
  }

  String binOf(int lineNum) => _s.bins[lineNum]!;

  /// Quantity of [itemCode] this list takes from [bin], over all its lines.
  double _takenFrom(String itemCode, String bin) => _s.pickList.lines
      .where((l) => l.itemCode == itemCode)
      .fold(0.0, (s, l) => s + (_s.pickedByBin[l.lineNum]?[bin] ?? 0));

  /// Whether SAP holds [batch] of [itemCode] in warehouse [whs] (the
  /// line's), in any bin: SAP refuses to save a batch it does not hold
  /// (480000112).
  Future<bool> _batchInSap(String itemCode, String whs, String batch) async {
    final key = '$itemCode|$whs';
    if (_batchesInSap[key]?.contains(batch) ?? false) return true;
    final known = {
      for (final r in await ref.read(inventoryRepositoryProvider).stockForItem(itemCode))
        if (r.warehouseCode == whs && r.quantity > 0) ?r.batch,
    };
    _batchesInSap[key] = known;
    return known.contains(batch);
  }

  /// Checks right at the scan, not at save, that [bin] holds enough of
  /// [line]'s item for what this list takes from it plus [extra]. Only the
  /// item is checked, not the scanned batch: any batch may be picked.
  /// Returns the error tone (and says why) when it does not, else null.
  Future<ScanTone?> _lacksStock(PickLine line, String bin, double extra) async {
    if (bin.isEmpty) return null;
    final key = '${line.itemCode}|$bin';
    final avail = _stock[key] ??= await ref
        .read(inventoryRepositoryProvider)
        .available(line.itemCode, LocationRef(_s.warehouseOf(line.lineNum), bin));
    if (!ref.mounted) return ScanTone.error;
    final need = _takenFrom(line.itemCode, bin) + extra;
    // A bin holding none of the item is refused even before anything is
    // picked from it: nothing could be picked there.
    if (avail > 1e-9 && need <= avail + 1e-9) return null;
    // Looked up again next time, in case stock was put there meanwhile.
    _stock.remove(key);
    if (avail <= 1e-9) {
      return _say(ScanTone.error, NoticeCode.notInStock, {'item': line.itemCode, 'location': bin});
    }
    return _say(ScanTone.error, NoticeCode.insufficientStock, {'item': line.itemCode, 'available': Fmt.qty(avail)});
  }

  Future<ScanTone> handleScan(String raw) async {
    final scanned = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!ref.mounted) return ScanTone.error;
    // Legacy rule: a warehouse code stands for its default bin.
    if (scanned.lacksDefaultBin) {
      return _say(ScanTone.error, NoticeCode.noDefaultBin, {'warehouse': scanned.warehouse!.code});
    }
    final res = scanned.asLocationScan;
    final current = _s.currentLine;
    switch (res.target) {
      case ScanTarget.bin:
        final code = res.bin!.code;
        final whs = res.bin!.warehouseCode;
        // As in the old app, a list may take lines from several warehouses
        // (MGS and FGS): a bin of any of them is accepted here, and a bin
        // for a line must be in that line's warehouse.
        if (!_s.pickList.warehouses.contains(whs)) {
          return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': _s.pickList.warehouseLabel});
        }
        // Old app lock-on: the locked bin scanned again releases it.
        if (_s.sourceBin == code) {
          _emit(_s.copyWith(clearSourceBin: true, binConfirmed: false));
          return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': code});
        }
        // With no line selected the bin is locked as the source of the items
        // scanned next, whatever their line (old app). It selects no line:
        // only an item scan does. With a bin already locked, another bin
        // just takes its place, even with a line selected: the item scanned
        // next may be of another line, so the stock is checked against that
        // item at its scan, not against the selected line's item here.
        if (current == null || (_s.sourceBin != null && _s.unscannedQty <= 0)) {
          _emit(_s.copyWith(sourceBin: code, sourceWarehouse: whs, binConfirmed: current == null ? null : false));
          return _say(ScanTone.success, NoticeCode.sourceSet, {'location': code});
        }
        // A line is selected: the bin is for it, and a locked bin follows.
        final locked = _s.sourceBin != null;
        final tone = await _binForLine(current, code, whs);
        if (locked && tone != ScanTone.error && ref.mounted) _emit(_s.copyWith(sourceBin: code, sourceWarehouse: whs));
        return tone;
      case ScanTarget.item:
      case ScanTarget.serial:
        return _pickItem(res);
      case ScanTarget.pallet:
        return _scanPallet(res);
      case ScanTarget.warehouse:
        return _say(ScanTone.error, NoticeCode.wrongBin, {'expected': current == null ? '-' : binOf(current.lineNum)});
      case ScanTarget.unknown:
        return _say(ScanTone.error, res.unknownNotice, res.unknownArgs);
    }
  }

  /// NVEs taken in on this screen (legacy `_allreadyScannedNves`).
  final _pallets = <String>{};

  Future<ScanTone> _scanPallet(ScanResolution res) async {
    final sscc = res.pallet!.sscc;
    if (_pallets.contains(sscc)) return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': sscc});
    final before = _s;
    final tone = await scanPalletContents(
      res,
      scanLine: _pickItem,
      notice: () => _s.notice,
      rollback: (keep) => _emit(before.copyWith(notice: keep)),
      say: _say,
      mounted: () => ref.mounted,
    );
    if (tone != ScanTone.error) _pallets.add(sscc);
    return tone;
  }

  /// A bin of warehouse [whs] scanned while [current] is selected. It never
  /// selects another line: only an item scan does.
  Future<ScanTone> _binForLine(PickLine current, String code, String whs) async {
    final unscanned = _s.unscannedQty > 0;
    final midLine = !_s.isDone(current) && _s.pickedOf(current.lineNum) > 0;
    final own = binOf(current.lineNum) == code;
    // Nothing picked on the line yet and another bin: locked for the next
    // item, whatever its line, as with no line selected.
    if (!unscanned && !midLine && !own) {
      _emit(_s.copyWith(sourceBin: code, sourceWarehouse: whs, binConfirmed: false));
      return _say(ScanTone.success, NoticeCode.sourceSet, {'location': code});
    }
    // The bin is for this line: it must be in the line's warehouse.
    final lineWhs = _s.warehouseOf(current.lineNum);
    if (whs != lineWhs) return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': lineWhs});
    // The bin is for this line: one without stock of its item is refused
    // right here, not at save.
    final short = await _lacksStock(current, code, unscanned && !own ? _s.unscannedQty : 0.0);
    if (short != null) return short;
    // Lock off, item scanned first: the bin scanned next is where those
    // items came from, so they move there.
    if (unscanned) {
      changeBin(current.lineNum, code);
      return ScanTone.success;
    }
    if (own) {
      _emit(_s.copyWith(binConfirmed: true));
      return _say(ScanTone.success, NoticeCode.binConfirmed, {'bin': code});
    }
    // Mid-line, any other bin: the line's next picks come from there; what
    // was picked so far stays on its own bin.
    changeBin(current.lineNum, code);
    return ScanTone.success;
  }

  Future<ScanTone> _pickItem(ScanResolution res) async {
    final item = res.item!;
    // A locked bin can only serve lines of its own warehouse: of the item's
    // open lines, one in that warehouse is taken first.
    final srcWhs = _s.sourceBin == null ? null : _s.sourceWarehouse;
    bool fits(PickLine l) => srcWhs == null || _s.pickList.warehouseOf(l) == srcWhs;
    var line = _s.currentLine;
    if (line == null || line.itemCode != item.code || _s.isDone(line) || !fits(line)) {
      final open = _s.pickList.lines.where((l) => l.itemCode == item.code && !_s.isDone(l));
      final match = open.where(fits).firstOrNull ?? open.firstOrNull;
      if (match == null) {
        final any = _s.pickList.lines.any((l) => l.itemCode == item.code);
        return any
            ? _say(ScanTone.warning, NoticeCode.lineComplete, {'item': item.code})
            : _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': item.code});
      }
      _emit(_s.copyWith(current: match.lineNum, binConfirmed: false));
      line = match;
    }
    if (!fits(line)) {
      return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': _s.warehouseOf(line.lineNum)});
    }
    // A locked bin is where this item comes from, whatever the line planned.
    if (_s.sourceBin case final src? when binOf(line.lineNum) != src || !_s.binConfirmed) {
      _emit(_s.copyWith(bins: {..._s.bins, line.lineNum: src}, binConfirmed: true));
    }
    final bin = binOf(line.lineNum);
    // Legacy rule: without a scanned bin the item comes from the line's
    // planned bin (SAP allocation, else the warehouse default bin). Only a
    // line with no bin at all waits for a bin scan.
    if (!_s.binConfirmed && bin.isEmpty) {
      return _say(ScanTone.warning, NoticeCode.rowLocationMissing, {'item': item.code});
    }
    // Any batch of the item may be picked (as in the old app), in any bin;
    // the one scanned is the one saved, so SAP must hold it in the warehouse.
    final batch = item.isBatch ? res.batch : null;
    // As in the old app, every pick of a batch-managed item names its batch:
    // a label without one is refused rather than given a batch at save.
    if (item.isBatch && batch == null) {
      return _say(ScanTone.error, NoticeCode.batchRequired, {'item': item.code});
    }
    final whs = _s.warehouseOf(line.lineNum);
    if (batch != null && !await _batchInSap(item.code, whs, batch)) {
      if (!ref.mounted) return ScanTone.error;
      return _say(ScanTone.error, NoticeCode.notInStock,
          {'item': '${item.code} · $batch', 'location': bin.isEmpty ? whs : bin});
    }
    if (!ref.mounted) return ScanTone.error;

    final open = line.requiredQty - _s.pickedOf(line.lineNum);
    if (item.isSerial) {
      final serial = res.serial;
      if (serial == null) return _say(ScanTone.warning, NoticeCode.serialRequired, {'item': item.code});
      final all = _s.serials.values.expand((s) => s);
      if (all.contains(serial)) return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
      if (res.serialRecord == null || res.serialRecord!.binCode != bin) {
        return _say(ScanTone.error, NoticeCode.serialNotInSource, {'serial': serial, 'location': bin});
      }
      _emit(_s.copyWith(serials: {..._s.serials, line.lineNum: [...?_s.serials[line.lineNum], serial]}));
    }
    final qty = item.isSerial ? 1.0 : (res.quantity ?? 1);
    if (qty > open) return _say(ScanTone.error, NoticeCode.exceedsOpen, {'item': item.code, 'open': Fmt.qty(open)});
    // The pick comes from a known bin: it must hold this much more. A pick
    // still waiting for its bin is checked when that bin is scanned, and a
    // serial was already found in its bin above.
    if (!item.isSerial && (_s.binConfirmed || _s.locked)) {
      final short = await _lacksStock(line, bin, qty);
      if (short != null) return short;
    }
    return _addPicked(line, qty, batch, step: res.packQuantity);
  }

  /// [step] is the scanned label's own quantity; the line keeps the latest.
  ScanTone _addPicked(PickLine line, double qty, String? batch, {double? step}) {
    final next = _s.pickedOf(line.lineNum) + qty;
    final bin = binOf(line.lineNum);
    final byBin = {...?_s.pickedByBin[line.lineNum]};
    byBin[bin] = (byBin[bin] ?? 0) + qty;
    final lineBatches = {...?_s.batches[line.lineNum]};
    if (batch != null) lineBatches[bin] = _plus(lineBatches[bin], batch, qty);
    // Lock off and no bin scanned: the pick waits for the bin scanned next.
    // A serial was already checked against its bin, so it never waits.
    final unscanned = !_s.locked && !_s.binConfirmed && !(_s.items[line.itemCode]?.isSerial ?? false);
    _emit(_s.copyWith(
      pickedByBin: {..._s.pickedByBin, line.lineNum: byBin},
      batches: {..._s.batches, line.lineNum: lineBatches},
      unscannedQty: unscanned ? _s.unscannedQty + qty : 0,
      unscannedBatches: unscanned && batch != null ? _plus(_s.unscannedBatches, batch, qty) : null,
      steps: step == null ? null : {..._s.steps, line.lineNum: step},
    ));
    if (next >= line.requiredQty) {
      // The line stays selected until its bin is scanned.
      if (unscanned) return _say(ScanTone.success, NoticeCode.lineComplete, {'item': line.itemCode});
      return _advance(bin);
    }
    return _say(ScanTone.success, NoticeCode.qtyIncreased, {'item': line.itemCode, 'qty': Fmt.qty(next)});
  }

  /// Moves to the next open line once the current one is complete; the bin
  /// stays confirmed when that line comes from the same [confirmedBin].
  ScanTone _advance(String? confirmedBin) {
    final line = _s.currentLine;
    final upcoming = _s.pickList.lines.where((l) => !_s.isDone(l)).firstOrNull;
    if (upcoming == null) {
      _emit(_s.copyWith(clearCurrent: true, binConfirmed: false));
      return _say(ScanTone.success, NoticeCode.allComplete);
    }
    final sameBin = (_s.binConfirmed || _s.locked) && binOf(upcoming.lineNum) == confirmedBin;
    _emit(_s.copyWith(current: upcoming.lineNum, binConfirmed: sameBin));
    return line == null ? ScanTone.success : _say(ScanTone.success, NoticeCode.lineComplete, {'item': line.itemCode});
  }

  /// Selects a line. The bin stays confirmed when the line is already the
  /// current one or comes from the confirmed bin.
  void select(int lineNum) {
    final current = _s.current;
    final keepLock = _s.binConfirmed && current != null && (current == lineNum || binOf(current) == binOf(lineNum));
    _emit(_s.copyWith(current: lineNum, binConfirmed: keepLock));
  }

  void skip() {
    final lines = _s.pickList.lines;
    final idx = lines.indexWhere((l) => l.lineNum == _s.current);
    for (var i = 1; i <= lines.length; i++) {
      final l = lines[(idx + i) % lines.length];
      if (!_s.isDone(l)) {
        select(l.lineNum);
        return;
      }
    }
  }

  /// A batch-managed line with no batch scanned yet: every pick of it names
  /// its batch, so the first one is scanned, not entered (old app: a line
  /// has no quantity to edit until a row of it was scanned).
  bool needsBatchScan(int lineNum) {
    final line = _s.line(lineNum);
    return (_s.items[line.itemCode]?.isBatch ?? false) && _s.batchesOf(lineNum).isEmpty;
  }

  /// Says that [lineNum]'s first batch must be scanned.
  void sayBatchRequired(int lineNum) =>
      _say(ScanTone.warning, NoticeCode.batchRequired, {'item': _s.line(lineNum).itemCode});

  /// The most [setPicked] takes for the line: its required quantity, as in
  /// the old app (a scanned row's quantity may be typed up to what the
  /// document still needs). A batch-managed line with no batch scanned can
  /// only stay at what it has.
  double maxEntered(int lineNum) =>
      needsBatchScan(lineNum) ? _s.pickedOf(lineNum) : _s.line(lineNum).requiredQty;

  /// Sets the line's total; the difference goes to (or comes off) its
  /// current bin, and other bins are cleared only if that is not enough.
  /// Raised by hand, a batch-managed line puts the extra on its last
  /// scanned batch, as the old app did when the scanned row's quantity was
  /// typed over; with no batch in the current bin, on the bin of the last
  /// one scanned.
  void setPicked(int lineNum, double qty) {
    final clamped = qty.clamp(0, maxEntered(lineNum)).toDouble();
    final old = _s.batches[lineNum] ?? const <String, Map<String, double>>{};
    final lineBin = binOf(lineNum);
    var bin = lineBin;
    String? topUp;
    if ((_s.items[_s.line(lineNum).itemCode]?.isBatch ?? false) && clamped > _s.pickedOf(lineNum)) {
      final scanned = _s.pickedBatches(lineNum);
      final src = scanned.containsKey(bin) ? bin : scanned.keys.lastOrNull;
      if (src != null) {
        bin = src;
        topUp = scanned[src]!.keys.last;
      }
    }
    final others = {..._s.pickedBins(lineNum)}..remove(bin);
    final otherQty = others.values.fold(0.0, (s, q) => s + q);
    final byBin = clamped >= otherQty ? {...others, bin: clamped - otherQty} : {bin: clamped};
    // A bin keeps its scanned batches up to its new quantity; any more is
    // entered by hand: on a batch-managed line it goes on [topUp], else the
    // item has no batches.
    final lineBatches = {for (final e in byBin.entries) e.key: _fit(old[e.key] ?? const {}, e.value)};
    var gap = 0.0;
    if (topUp != null) {
      gap = (byBin[bin] ?? 0) - (lineBatches[bin] ?? const <String, double>{}).values.fold(0.0, (s, q) => s + q);
      if (gap > 1e-9) lineBatches[bin] = _plus(lineBatches[bin], topUp, gap);
    }
    // Lock off and no bin scanned: an entered quantity waits for its bin too.
    final waits = lineNum == _s.current && !_s.locked && !_s.binConfirmed && bin == lineBin;
    final unscanned = math.min(math.max(0.0, _s.unscannedQty + clamped - _s.pickedOf(lineNum)), byBin[bin] ?? 0.0);
    final inBin = lineBatches[bin] ?? const <String, double>{};
    final waitingBatches = topUp != null && gap > 1e-9 ? _plus(_s.unscannedBatches, topUp, gap) : _s.unscannedBatches;
    _emit(_s.copyWith(
      pickedByBin: {..._s.pickedByBin, lineNum: byBin},
      batches: {..._s.batches, lineNum: lineBatches},
      unscannedQty: waits ? unscanned : null,
      unscannedBatches: waits
          ? {
              for (final e in _fit(waitingBatches, unscanned).entries)
                if ((inBin[e.key] ?? 0) > 0) e.key: math.min(e.value, inBin[e.key]!),
            }
          : null,
    ));
  }

  /// Makes [bin] the line's bin (from a bin scan or the bin picker). With
  /// the lock off, what was picked on the line before a bin was scanned
  /// moves to [bin]. The header lock is left as it is.
  void changeBin(int lineNum, String bin) {
    final s = _s;
    final from = binOf(lineNum);
    final moved = lineNum == s.current && from != bin ? s.unscannedQty : 0.0;
    var byBin = s.pickedByBin[lineNum] ?? const <String, double>{};
    if (moved > 0) {
      byBin = {...byBin};
      final left = (byBin[from] ?? 0) - moved;
      if (left > 0) {
        byBin[from] = left;
      } else {
        byBin.remove(from);
      }
      byBin[bin] = (byBin[bin] ?? 0) + moved;
    }
    // The batches of those picks move with them.
    var lineBatches = s.batches[lineNum] ?? const <String, Map<String, double>>{};
    if (moved > 0 && s.unscannedBatches.isNotEmpty) {
      final fromB = {...?lineBatches[from]};
      var toB = lineBatches[bin] ?? const <String, double>{};
      for (final e in s.unscannedBatches.entries) {
        final left = (fromB[e.key] ?? 0) - e.value;
        left > 1e-9 ? fromB[e.key] = left : fromB.remove(e.key);
        toB = _plus(toB, e.key, e.value);
      }
      lineBatches = {...lineBatches, from: fromB, bin: toB};
    }
    final line = s.line(lineNum);
    _emit(s.copyWith(
      bins: {...s.bins, lineNum: bin},
      pickedByBin: {...s.pickedByBin, lineNum: byBin},
      batches: {...s.batches, lineNum: lineBatches},
      // A bin chosen while one is locked becomes the locked bin.
      sourceBin: s.sourceBin == null ? null : bin,
      sourceWarehouse: s.sourceBin == null ? null : s.warehouseOf(lineNum),
      current: lineNum,
      binConfirmed: true,
      unscannedQty: 0,
      notice: moved > 0
          ? ScanNotice(ScanTone.success, NoticeCode.rowLocationSet, {'item': line.itemCode, 'location': bin})
          : ScanNotice(ScanTone.success, NoticeCode.binConfirmed, {'bin': bin}),
    ));
    // A line completed before its bin was scanned moves on now.
    if (s.unscannedQty > 0 && _s.isDone(line)) {
      final notice = _s.notice;
      _advance(bin);
      _emit(_s.copyWith(notice: notice));
    }
  }

  /// Header lock: locking confirms the line's bin (picks waiting for a bin
  /// stay on it); unlocking releases it.
  void toggleBinLock() {
    // A bin locked by a scan is released first.
    if (_s.sourceBin case final src?) {
      _emit(_s.copyWith(clearSourceBin: true, binConfirmed: false));
      _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': src});
      return;
    }
    final lock = !_s.locked;
    _emit(_s.copyWith(locked: lock, binConfirmed: lock, unscannedQty: 0));
  }

  void resetLine(int lineNum) => _emit(_s.copyWith(
        pickedByBin: {..._s.pickedByBin, lineNum: const {}},
        batches: {..._s.batches, lineNum: const {}},
        serials: {..._s.serials, lineNum: const []},
        unscannedQty: lineNum == _s.current ? 0 : null,
        notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _s.line(lineNum).itemCode}),
      ));

  /// "Remove all": clears every picked quantity and serial on this list.
  void resetAll() {
    _pallets.clear();
    _emit(_s.copyWith(
      pickedByBin: {for (final l in _s.pickList.lines) l.lineNum: const {}},
      batches: {for (final l in _s.pickList.lines) l.lineNum: const {}},
      serials: {for (final l in _s.pickList.lines) l.lineNum: const []},
      unscannedQty: 0,
      notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
    ));
  }

  List<ValidationIssue> validate() => DocumentValidators.picking(_s.pickList, _s.picked, _s.serials, _s.items);

  Future<PostingResult> save() async {
    final s = _s;
    final picks = [
      for (final l in s.pickList.lines)
        PickInput(
          lineNum: l.lineNum,
          pickedQty: s.pickedOf(l.lineNum),
          binCode: s.bins[l.lineNum]!,
          byBin: s.pickedBins(l.lineNum),
          batchesByBin: s.pickedBatches(l.lineNum),
          serials: s.serials[l.lineNum] ?? const [],
        ),
    ];
    final result = await ref.read(pickListRepositoryProvider).savePick(absEntry, picks, user: ref.read(currentUserNameProvider));
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) ref.invalidateSelf();
    // Lines still open: the pick is saved as partial, and the toast says so.
    final partial = s.pickList.lines.any((l) => !s.isDone(l));
    return PostingResult(
      object: result.object,
      docNum: result.docNum,
      postedAt: result.postedAt,
      lineCount: result.lineCount,
      quantity: result.quantity,
      summary: result.summary,
      partial: partial,
    );
  }
}

/// [m] with [qty] more of [batch].
Map<String, double> _plus(Map<String, double>? m, String batch, double qty) => {...?m, batch: (m?[batch] ?? 0) + qty};

/// [batches] cut down to [qty] in all; the last scanned go first.
Map<String, double> _fit(Map<String, double> batches, double qty) {
  final out = <String, double>{};
  var left = qty;
  for (final e in batches.entries) {
    if (left <= 1e-9) break;
    final q = math.min(e.value, left);
    if (q > 0) out[e.key] = q;
    left -= q;
  }
  return out;
}

final pickingControllerProvider =
    AsyncNotifierProvider.autoDispose.family<PickingController, PickingState, int>(PickingController.new);

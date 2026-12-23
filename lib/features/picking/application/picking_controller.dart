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

/// One scan (or one quantity typed on a line), its own row as in the old
/// app: changing or removing it never touches what another scan picked.
@immutable
class Pick {
  const Pick({
    required this.id,
    required this.lineNum,
    required this.bin,
    required this.quantity,
    this.batch,
    this.serial,
    this.step = 1,
    this.waiting = false,
    this.saved = false,
  });

  final int id;
  final int lineNum;
  final String bin;
  final double quantity;
  final String? batch;
  final String? serial;

  /// What +/− adds or takes away: the scanned label's quantity (a 2.5 kg
  /// tin steps by 2.5), else 1.
  final double step;

  /// Picked with the lock off before a bin was scanned: it sits on the
  /// line's planned bin until the picker scans or chooses the bin it really
  /// came from, which then takes it.
  final bool waiting;

  /// Already on the pick list in SAP when it was opened. As in the old app it
  /// counts for what the line still needs but is not listed with the scans,
  /// and it can't be lowered or removed here: a save only adds to it.
  final bool saved;

  Pick copyWith({String? bin, double? quantity, bool? waiting}) => Pick(
        id: id,
        lineNum: lineNum,
        bin: bin ?? this.bin,
        quantity: quantity ?? this.quantity,
        batch: batch,
        serial: serial,
        step: step,
        waiting: waiting ?? this.waiting,
        saved: saved,
      );
}

@immutable
class PickingState {
  const PickingState({
    required this.pickList,
    required this.items,
    this.picks = const [],
    this.selectedPick,
    required this.bins,
    required this.current,
    this.binConfirmed = false,
    this.locked = false,
    this.sourceBin,
    this.sourceWarehouse,
    this.notice,
  });

  final PickList pickList;
  final Map<String, Item> items;

  /// What SAP already holds ([Pick.saved]), then every scan, oldest first. A
  /// line can be picked from several bins and in several batches (any batch of
  /// the item may be picked): scanning another bin mid-line moves its next
  /// picks there.
  final List<Pick> picks;

  /// The rows scanned (or typed) since the list was opened.
  List<Pick> get scans => [for (final p in picks) if (!p.saved) p];

  /// Whether [lineNum] was picked since the list was opened.
  bool scannedOn(int? lineNum) => picks.any((p) => !p.saved && p.lineNum == lineNum);

  /// Row last scanned or tapped; target of "Remove selected row".
  final int? selectedPick;

  /// Bin the next picks of each line come from (may be changed by the picker).
  final Map<int, String> bins;

  /// Quantity picked per line, over all its bins.
  Map<int, double> get picked => {for (final l in pickList.lines) l.lineNum: pickedOf(l.lineNum)};
  final int? current;

  /// The current line's bin was scanned (or chosen) by the picker.
  final bool binConfirmed;

  /// Header lock, set only by the picker: every pick comes from the line's
  /// bin as it is. Scanning or choosing a bin never switches it on.
  final bool locked;

  /// Quantity of the current line still waiting for its bin ([Pick.waiting]).
  double get unscannedQty => picks.where((p) => p.waiting).fold(0, (s, p) => s + p.quantity);

  /// Old app lock-on (⊖): a bin scanned with no line selected. Every item
  /// scanned next is picked from it, whatever its line, until the same bin
  /// is scanned again (released) or another bin takes its place.
  final String? sourceBin;

  /// Warehouse of [sourceBin].
  final String? sourceWarehouse;
  final ScanNotice? notice;

  /// The quantity on [lineNum]'s last scanned 2D label (a 2.5 kg tin), which
  /// the keypad's quick-add chips step by.
  double stepOf(int lineNum) => picksOf(lineNum).lastOrNull?.step ?? 1;

  /// The rows picked on [lineNum], oldest first.
  Iterable<Pick> picksOf(int lineNum) => picks.where((p) => p.lineNum == lineNum);
  Pick? pick(int? id) => picks.where((p) => p.id == id).firstOrNull;

  /// What [lineNum] still needs.
  double openOf(int lineNum) {
    final open = line(lineNum).requiredQty - pickedOf(lineNum);
    return open > 1e-9 ? open : 0;
  }

  PickLine line(int lineNum) => pickList.lines.firstWhere((l) => l.lineNum == lineNum);

  /// Warehouse [lineNum] is picked in (lines may come from several).
  String warehouseOf(int lineNum) => pickList.warehouseOf(line(lineNum));
  PickLine? get currentLine => current == null ? null : line(current!);
  double pickedOf(int lineNum) => picksOf(lineNum).fold(0, (s, p) => s + p.quantity);

  /// What was scanned on [lineNum] since the list was opened.
  double scannedOf(int lineNum) => picksOf(lineNum).where((p) => !p.saved).fold(0, (s, p) => s + p.quantity);

  /// Serials picked on [lineNum].
  List<String> serialsOf(int lineNum) => [for (final p in picksOf(lineNum)) ?p.serial];

  /// Bins [lineNum] was picked from, in scan order.
  Map<String, double> pickedBins(int lineNum) {
    final out = <String, double>{};
    for (final p in picksOf(lineNum)) {
      out[p.bin] = (out[p.bin] ?? 0) + p.quantity;
    }
    return out;
  }

  /// Batches [lineNum] was picked in per bin. A quantity without a batch is
  /// left out; it gets batches from stock when saved.
  Map<String, Map<String, double>> pickedBatches(int lineNum) {
    final out = <String, Map<String, double>>{};
    for (final p in picksOf(lineNum)) {
      if (p.batch case final batch?) {
        final inBin = out.putIfAbsent(p.bin, () => {});
        inBin[batch] = (inBin[batch] ?? 0) + p.quantity;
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
  double get scannedTotal => scans.fold(0, (s, p) => s + p.quantity);

  /// Something new to save: what SAP holds is never changed here.
  bool get changed => picks.any((p) => !p.saved);

  /// Bins and quantities [l] holds on the pick list in SAP.
  static Map<String, double> savedBins(PickLine l) =>
      l.pickedByBin.isNotEmpty ? l.pickedByBin : {if (l.pickedQty > 0) l.binCode: l.pickedQty};

  PickingState copyWith({
    List<Pick>? picks,
    int? selectedPick,
    bool clearSelectedPick = false,
    Map<int, String>? bins,
    int? current,
    bool clearCurrent = false,
    bool? binConfirmed,
    bool? locked,
    String? sourceBin,
    String? sourceWarehouse,
    bool clearSourceBin = false,
    ScanNotice? notice,
  }) {
    final next = clearCurrent ? null : (current ?? this.current);
    var rows = picks ?? this.picks;
    // Waiting picks belong to the current line: they stay where they are
    // once another line is selected.
    if (next != this.current) rows = settled(rows);
    return PickingState(
      pickList: pickList,
      items: items,
      picks: rows,
      selectedPick: clearSelectedPick ? null : (selectedPick ?? this.selectedPick),
      bins: bins ?? this.bins,
      current: next,
      binConfirmed: binConfirmed ?? this.binConfirmed,
      locked: locked ?? this.locked,
      sourceBin: clearSourceBin ? null : sourceBin ?? this.sourceBin,
      sourceWarehouse: clearSourceBin ? null : sourceWarehouse ?? this.sourceWarehouse,
      notice: notice ?? this.notice,
    );
  }

  /// [picks] with none waiting for a bin any more.
  static List<Pick> settled(List<Pick> picks) =>
      picks.any((p) => p.waiting) ? [for (final p in picks) p.waiting ? p.copyWith(waiting: false) : p] : picks;
}

class PickingController extends AsyncNotifier<PickingState> {
  PickingController(this.absEntry);
  final int absEntry;
  int _seq = 0;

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
      picks: [for (final l in pl.lines) ..._savedPicks(l)],
      bins: {for (final l in pl.lines) l.lineNum: l.binCode},
      // No line is selected until the picker taps one or scans a bin/item.
      current: null,
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
  }

  /// What SAP already holds for [l]: one per bin and batch, one per serial.
  List<Pick> _savedPicks(PickLine l) {
    Pick row(String bin, double qty, {String? batch, String? serial}) =>
        Pick(id: ++_seq, lineNum: l.lineNum, bin: bin, quantity: qty, batch: batch, serial: serial, saved: true);
    final serials = [...l.serials];
    final out = <Pick>[];
    for (final MapEntry(key: bin, value: qty) in PickingState.savedBins(l).entries) {
      var left = qty;
      while (serials.isNotEmpty && left >= 1) {
        out.add(row(bin, 1, serial: serials.removeAt(0)));
        left -= 1;
      }
      for (final MapEntry(key: batch, value: q) in (l.batchesByBin[bin] ?? const <String, double>{}).entries) {
        final take = q < left ? q : left;
        if (take <= 1e-9) continue;
        out.add(row(bin, take, batch: batch));
        left -= take;
      }
      if (left > 1e-9) out.add(row(bin, left));
    }
    return out;
  }

  PickingState get _s => state.requireValue;
  void _emit(PickingState s) => state = AsyncData(s);

  ScanTone _say(ScanTone tone, NoticeCode code, [Map<String, String> args = const {}]) {
    _emit(_s.copyWith(notice: ScanNotice(tone, code, args)));
    return tone;
  }

  String binOf(int lineNum) => _s.bins[lineNum]!;

  /// Quantity of [itemCode] this list takes from [bin], over all its lines.
  double _takenFrom(String itemCode, String bin) => _s.picks
      .where((p) => p.bin == bin && _s.line(p.lineNum).itemCode == itemCode)
      .fold(0.0, (s, p) => s + p.quantity);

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
      if (_s.picks.any((p) => p.serial == serial)) return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
      if (res.serialRecord == null || res.serialRecord!.binCode != bin) {
        return _say(ScanTone.error, NoticeCode.serialNotInSource, {'serial': serial, 'location': bin});
      }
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
    return _addPick(line, qty, batch: batch, serial: item.isSerial ? res.serial : null, step: res.packQuantity);
  }

  /// Adds the scan as a row of its own. [step] is the label's own quantity.
  ScanTone _addPick(PickLine line, double qty, {String? batch, String? serial, double? step}) {
    final bin = binOf(line.lineNum);
    // Lock off and no bin scanned: the pick waits for the bin scanned next.
    // A serial was already checked against its bin, so it never waits.
    final unscanned = !_s.locked && !_s.binConfirmed && serial == null;
    final row = Pick(
      id: ++_seq,
      lineNum: line.lineNum,
      bin: bin,
      quantity: qty,
      batch: batch,
      serial: serial,
      step: step ?? 1,
      waiting: unscanned,
    );
    _emit(_s.copyWith(
      picks: [...unscanned ? _s.picks : PickingState.settled(_s.picks), row],
      selectedPick: row.id,
    ));
    final next = _s.pickedOf(line.lineNum);
    if (next >= line.requiredQty) {
      // The line stays selected until its bin is scanned.
      if (unscanned) return _say(ScanTone.success, NoticeCode.lineComplete, {'item': line.itemCode});
      return _advance(bin);
    }
    return _say(ScanTone.success, NoticeCode.qtyIncreased,
        {'item': line.itemCode, 'qty': Fmt.qty(_s.scannedOf(line.lineNum))});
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
    _emit(_s.copyWith(current: lineNum, binConfirmed: keepLock, clearSelectedPick: true));
  }

  /// Selects a scanned row, for "Remove selected row". The line (and bin) the
  /// next scans go to stay as they are.
  void selectPick(int id) => _emit(_s.copyWith(selectedPick: id));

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

  /// Every pick of a batch- or serial-managed line names its batch or
  /// serial, so it is scanned, not typed; its scanned rows can be changed.
  bool needsScan(int lineNum) {
    final item = _s.items[_s.line(lineNum).itemCode];
    return item != null && (item.isBatch || item.isSerial);
  }

  /// Says that [lineNum] is picked by scanning its batch or serial.
  void sayScanRequired(int lineNum) {
    final code = _s.line(lineNum).itemCode;
    final serial = _s.items[code]?.isSerial ?? false;
    _say(ScanTone.warning, serial ? NoticeCode.serialRequired : NoticeCode.batchRequired, {'item': code});
  }

  /// A quantity typed on a line is a row of its own, like a scan, up to what
  /// the line still needs.
  void addEntered(int lineNum, double qty) {
    if (needsScan(lineNum)) return;
    final add = qty.clamp(0, _s.openOf(lineNum)).toDouble();
    if (add <= 0) return;
    final row = Pick(
      id: ++_seq,
      lineNum: lineNum,
      bin: binOf(lineNum),
      quantity: add,
      step: _s.stepOf(lineNum),
      // Lock off and no bin scanned: an entered quantity waits for its bin too.
      waiting: lineNum == _s.current && !_s.locked && !_s.binConfirmed,
    );
    _emit(_s.copyWith(picks: [..._s.picks, row], selectedPick: row.id));
  }

  /// The most a row may be set to: what it has plus what its line still
  /// needs. A serial stays 1.
  double maxOf(Pick pick) => pick.serial != null ? 1 : pick.quantity + _s.openOf(pick.lineNum);

  /// Changes one scanned row, up or down. Its bin and batch stay, and so do
  /// all other rows (old app); 0 removes it.
  void setPickQty(int id, double qty) {
    final pick = _s.pick(id);
    if (pick == null || pick.saved) return;
    if (qty <= 0) return removePick(id);
    if (pick.serial != null) return;
    final next = pick.copyWith(quantity: qty.clamp(0, maxOf(pick)).toDouble());
    _emit(_s.copyWith(picks: [for (final p in _s.picks) p.id == id ? next : p], selectedPick: id));
  }

  /// Removes one scanned row.
  void removePick(int id) {
    final pick = _s.pick(id);
    if (pick == null || pick.saved) return;
    _emit(_s.copyWith(
      picks: [for (final p in _s.picks) if (p.id != id) p],
      clearSelectedPick: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _s.line(pick.lineNum).itemCode}),
    ));
  }

  /// Makes [bin] the line's bin (from a bin scan or the bin picker). With
  /// the lock off, what was picked on the line before a bin was scanned
  /// moves to [bin]. The header lock is left as it is.
  void changeBin(int lineNum, String bin) {
    final s = _s;
    final from = binOf(lineNum);
    // Each waiting pick moves with its own batch.
    bool moves(Pick p) => p.waiting && p.lineNum == lineNum && lineNum == s.current && from != bin;
    final moved = s.picks.any(moves);
    final wasWaiting = s.unscannedQty > 0;
    final picks = PickingState.settled([for (final p in s.picks) moves(p) ? p.copyWith(bin: bin) : p]);
    final line = s.line(lineNum);
    _emit(s.copyWith(
      bins: {...s.bins, lineNum: bin},
      picks: picks,
      // A bin chosen while one is locked becomes the locked bin.
      sourceBin: s.sourceBin == null ? null : bin,
      sourceWarehouse: s.sourceBin == null ? null : s.warehouseOf(lineNum),
      current: lineNum,
      binConfirmed: true,
      notice: moved
          ? ScanNotice(ScanTone.success, NoticeCode.rowLocationSet, {'item': line.itemCode, 'location': bin})
          : ScanNotice(ScanTone.success, NoticeCode.binConfirmed, {'bin': bin}),
    ));
    // A line completed before its bin was scanned moves on now.
    if (wasWaiting && _s.isDone(line)) {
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
    _emit(_s.copyWith(locked: lock, binConfirmed: lock, picks: PickingState.settled(_s.picks)));
  }

  /// Removes every row scanned on the line; what SAP holds stays.
  void resetLine(int lineNum) {
    if (!_s.scannedOn(lineNum)) return;
    _emit(_s.copyWith(
      picks: [for (final p in _s.picks) if (p.saved || p.lineNum != lineNum) p],
      clearSelectedPick: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _s.line(lineNum).itemCode}),
    ));
  }

  /// "Remove all": clears every row scanned on this list; what SAP holds
  /// stays.
  void resetAll() {
    _pallets.clear();
    _emit(_s.copyWith(
      picks: [for (final p in _s.picks) if (p.saved) p],
      clearSelectedPick: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
    ));
  }

  List<ValidationIssue> validate() => DocumentValidators.picking(
      _s.pickList, _s.picked, {for (final l in _s.pickList.lines) l.lineNum: _s.serialsOf(l.lineNum)}, _s.items);

  /// Sends each line's whole pick, what SAP held plus the new scans: the
  /// save replaces the line's bin and batch rows, so nothing saved is lost.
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
          serials: s.serialsOf(l.lineNum),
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

final pickingControllerProvider =
    AsyncNotifierProvider.autoDispose.family<PickingController, PickingState, int>(PickingController.new);

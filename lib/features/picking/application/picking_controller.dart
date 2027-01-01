import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/scanner/scan_notice.dart';
import '../../../core/utilities/formatters.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/location.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/models/stock.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/repositories/document_repositories.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/repositories/service_layer/service_layer_client.dart' show SapException;
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/scan_drafts.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/transaction/pallet_scan.dart';
import '../../../shared/transaction/split_scan.dart';
import '../../../shared/validation/validators.dart';
import 'pick.dart';
import 'pick_drafts.dart';

export 'pick.dart';

final openPickListsProvider = FutureProvider.autoDispose<List<PickList>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(pickListRepositoryProvider).openPickLists();
});

@immutable
class PickingState {
  const PickingState({
    required this.pickList,
    required this.items,
    this.picks = const [],
    this.selectedPick,
    this.binFor,
    required this.bins,
    required this.current,
    this.binConfirmed = false,
    this.locked = false,
    this.sourceBin,
    this.sourceWarehouse,
    this.notice,
    this.gone = const [],
    this.unsure = const {},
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

  /// What the next bin scanned is for: the scanned row tapped to correct its
  /// bin, or [nextItem] after a row was removed, so that the removed item can
  /// be picked again from the right bin. Null: the usual rules.
  final int? binFor;
  static const nextItem = 0;

  /// Bin the next picks of each line come from: the default bin of its
  /// warehouse until the picker scans or chooses one. As in the old app, the
  /// bins of an earlier pick are not offered again.
  final Map<int, String> bins;

  /// The bin scanned or chosen for [lineNum]; null while its picks still go
  /// to the default bin, so only the warehouse is shown.
  String? chosenBin(int lineNum) {
    final bin = bins[lineNum] ?? '';
    final chosen = bin != line(lineNum).defaultBin || (current == lineNum && binConfirmed);
    return chosen && bin.isNotEmpty ? bin : null;
  }

  /// Quantity picked per line, over all its bins.
  Map<int, double> get picked => {for (final l in pickList.lines) l.lineNum: pickedOf(l.lineNum)};
  final int? current;

  /// The current line's bin was scanned (or chosen) by the picker.
  final bool binConfirmed;

  /// Header lock, set only by the picker: every pick comes from the line's
  /// bin as it is. Scanning or choosing a bin never switches it on.
  final bool locked;

  /// Quantity still waiting for its bin ([Pick.waiting]): of the current line,
  /// and of the lines before it that its last scan was split over.
  double get unscannedQty => picks.where((p) => p.waiting).fold(0, (s, p) => s + p.quantity);

  /// Old app lock-on (⊖): a bin scanned with no line selected. Every item
  /// scanned next is picked from it, whatever its line, until the same bin
  /// is scanned again (released) or another bin takes its place.
  final String? sourceBin;

  /// Warehouse of [sourceBin].
  final String? sourceWarehouse;
  final ScanNotice? notice;

  /// Scans kept on the device whose line SAP removed or gave to another item
  /// meanwhile, for the picker to see before they are dropped.
  final List<({String itemCode, Pick pick})> gone;

  /// Lines whose scans may already be in SAP: it never answered their save,
  /// and somebody changed them since. Only the picker can tell.
  final Set<int> unsure;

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

  /// How much more than it requires [lineNum] holds.
  double overOf(int lineNum) {
    final over = pickedOf(lineNum) - line(lineNum).requiredQty;
    return over > 1e-9 ? over : 0;
  }

  /// Quantity of [itemCode] (in [batch], when given) this list takes from
  /// [bin], over all its lines.
  double takenFrom(String itemCode, String bin, {String? batch}) => picks
      .where((p) => p.bin == bin && (batch == null || p.batch == batch) && line(p.lineNum).itemCode == itemCode)
      .fold(0.0, (s, p) => s + p.quantity);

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

  bool isDone(PickLine l) => openOf(l.lineNum) <= 0;

  /// Lines on the scan list. As in the old app, a line drops off as soon as
  /// it is fully picked (a bin scanned after it still takes its picks).
  List<PickLine> get shownLines => pickList.lines.where((l) => !isDone(l)).toList();
  int get doneLines => pickList.lines.where(isDone).length;
  double get progress => pickList.lines.isEmpty ? 0 : doneLines / pickList.lines.length;
  double get scannedTotal => scans.fold(0, (s, p) => s + p.quantity);

  /// Something new to save: what SAP holds is never changed here.
  bool get changed => picks.any((p) => !p.saved);

  PickingState copyWith({
    List<Pick>? picks,
    int? selectedPick,
    bool clearSelectedPick = false,
    int? binFor,
    bool clearBinFor = false,
    Map<int, String>? bins,
    int? current,
    bool clearCurrent = false,
    bool? binConfirmed,
    bool? locked,
    String? sourceBin,
    String? sourceWarehouse,
    bool clearSourceBin = false,
    ScanNotice? notice,
    List<({String itemCode, Pick pick})>? gone,
    Set<int>? unsure,
  }) {
    final next = clearCurrent ? null : (current ?? this.current);
    var rows = picks ?? this.picks;
    // Waiting picks belong to the current line: they stay where they are
    // once another line is selected. Not when a scan was split on to that line
    // ([picks]): then they wait for the same bin.
    if (picks == null && next != this.current) rows = settled(rows);
    return PickingState(
      pickList: pickList,
      items: items,
      picks: rows,
      selectedPick: clearSelectedPick ? null : (selectedPick ?? this.selectedPick),
      binFor: clearBinFor ? null : (binFor ?? this.binFor),
      bins: bins ?? this.bins,
      current: next,
      binConfirmed: binConfirmed ?? this.binConfirmed,
      locked: locked ?? this.locked,
      sourceBin: clearSourceBin ? null : sourceBin ?? this.sourceBin,
      sourceWarehouse: clearSourceBin ? null : sourceWarehouse ?? this.sourceWarehouse,
      notice: notice ?? this.notice,
      gone: gone ?? this.gone,
      unsure: unsure ?? this.unsure,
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

  /// On-hand stock per item and bin (all its batches), looked up once per
  /// session so scanning in a bin that has enough stays fast.
  final _stock = <(String item, String bin), List<StockRecord>>{};

  /// Stock that was too little when last asked: looked up again next time, in
  /// case some was put there meanwhile.
  final _outdated = <(String item, String bin)>{};

  /// Saves of this list SAP never answered, so that saving again does not add
  /// the same picks twice.
  PickAttempts? _unanswered;

  /// Where the scans are kept on the device, and for whom.
  late PickDrafts _drafts;
  late String _owner;

  @override
  Future<PickingState> build() async {
    _stock.clear();
    _outdated.clear();
    _pallets.clear();
    _unanswered = null;
    _drafts = ref.read(pickDraftsProvider.notifier);
    _owner = ref.read(scanDraftOwnerProvider);
    final draft = ref.read(pickDraftsProvider)[absEntry];
    final pl = await ref.read(pickListRepositoryProvider).pickList(absEntry);
    final items = await ref.read(inventoryRepositoryProvider).items(pl.lines.map((l) => l.itemCode));
    if (draft != null) return _resume(draft, pl, items);
    return PickingState(
      pickList: pl,
      items: items,
      // A line saved from several bins comes back as 4 + 4 + 2, not 10 in one.
      picks: [for (final l in pl.lines) ..._savedPicks(l.lineNum, l.savedPicks)],
      bins: {for (final l in pl.lines) l.lineNum: l.defaultBin},
      // No line is selected until the picker taps one or scans a bin/item.
      current: null,
      notice: ScanNotice.ready(canReadStock: ref.read(canReadStockProvider)),
    );
  }

  /// Goes on with a paused pick list: every row scanned then is back, checked
  /// against what SAP holds now, as others may have picked or moved stock
  /// meanwhile. Nothing is dropped without telling the picker.
  Future<PickingState> _resume(PickDraft draft, PickList pl, Map<String, Item> items) async {
    final attempts = draft.unanswered;
    bool isGone(Pick p) => !pl.lines.any((l) => l.lineNum == p.lineNum && l.itemCode == draft.items[p.lineNum]);
    final gone = [for (final p in draft.scans) if (isGone(p)) (itemCode: draft.items[p.lineNum] ?? '', pick: p)];
    var scans = [for (final p in draft.scans) if (!isGone(p)) p];

    // What SAP holds of each line apart from these scans. The last save may
    // have got through without an answer: its picks must not count twice.
    final held = <int, List<SavedPick>>{};
    // Lines for which it is known what became of that save.
    final known = {for (final g in gone) g.pick.lineNum};
    final unsure = <int>{};
    for (final l in pl.lines) {
      final n = l.lineNum;
      final now = l.savedPicks;
      held[n] = now;
      if (attempts == null || !attempts.held.containsKey(n) || known.contains(n)) continue;
      final mine = [for (final p in scans) if (p.lineNum == n) p];
      final before = attempts.before(l);
      if (before == null) {
        unsure.add(n);
      } else if (mine.isNotEmpty && samePicks([...before, for (final p in mine) p.inSap], now)) {
        known.add(n);
        scans = [for (final p in scans) if (p.lineNum != n) p];
      } else {
        held[n] = before;
      }
    }
    // A serial SAP holds is picked, whoever picked it.
    final serials = {for (final picks in held.values) for (final p in picks) ?p.serial};
    scans = [for (final p in scans) if (!serials.contains(p.serial)) p];
    // That also settles a line of serials, and there is nothing to ask about
    // a line without scans.
    for (final n in [...unsure]) {
      if (scans.any((p) => p.lineNum == n && p.serial == null)) continue;
      unsure.remove(n);
      known.add(n);
    }
    _unanswered = attempts?.without(known);
    _pallets.addAll(draft.pallets);
    final inSap = draft.scans.length - gone.length - scans.length;

    // SAP takes one request at a time.
    for (final p in scans) {
      if (p.bin.isEmpty) continue;
      try {
        await _readStock(pl, pl.lines.firstWhere((l) => l.lineNum == p.lineNum), p.bin);
      } on SapException catch (e) {
        // Without an answer the list can't be opened. A user SAP does not let
        // read stock goes on; the save checks it.
        if (e.failure != null) rethrow;
        break;
      }
    }

    scans = [for (final p in scans) p.withId(++_seq)];
    // The bin scanned next is still for the rows waiting for theirs.
    final waiting = scans.where((p) => p.waiting).lastOrNull;
    final s = PickingState(
      pickList: pl,
      items: items,
      picks: [for (final MapEntry(key: n, value: picks) in held.entries) ..._savedPicks(n, picks), ...scans],
      bins: {
        for (final l in pl.lines) l.lineNum: l.defaultBin,
        if (waiting != null) waiting.lineNum: waiting.bin,
      },
      current: waiting?.lineNum,
      gone: gone,
      unsure: unsure,
    );
    final misfits = scans.where((p) => _problemsOf(s, p).isNotEmpty).length;
    // Kept as it is until the picker has seen what is dropped.
    if (gone.isEmpty) await _store(s, draft.changedAt);
    return s.copyWith(
      notice: resumedNotice(count: scans.length, misfits: misfits, inSap: inSap, at: draft.changedAt),
    );
  }

  /// The picker has seen the scans that no longer fit ([PickingState.gone]).
  void dropGone() {
    _emit(_s.copyWith(gone: const []));
    unawaited(_keep());
  }

  /// The picker's answer about the scans of [PickingState.unsure]: they are
  /// not in SAP and still to be saved, or they are and leave the list here.
  void settleUnsure({required bool inSap}) {
    final lines = _s.unsure;
    _unanswered = _unanswered?.without(lines);
    _emit(_s.copyWith(
      picks: [for (final p in _s.picks) if (p.saved || !inSap || !lines.contains(p.lineNum)) p],
      unsure: const {},
    ));
  }

  /// Keeps what is scanned on the device, after every change, until it is
  /// saved in SAP or removed: the picker can stop at any moment.
  Future<void> _keep() => _inPallet ? Future.value() : _store(_s, DateTime.now());

  Future<void> _store(PickingState s, DateTime changedAt) {
    final scans = s.scans;
    if (scans.isEmpty) return _drafts.remove(_owner, absEntry);
    return _drafts.put(
      _owner,
      PickDraft(
        absEntry: absEntry,
        customer: s.pickList.title,
        changedAt: changedAt,
        scans: scans,
        items: {for (final p in scans) p.lineNum: s.line(p.lineNum).itemCode},
        pallets: {..._pallets},
        unanswered: _unanswered,
      ),
    );
  }

  /// What SAP already holds of a line: one per bin and batch, one per serial.
  List<Pick> _savedPicks(int lineNum, List<SavedPick> picks) => [
        for (final p in picks)
          Pick(
            id: ++_seq,
            lineNum: lineNum,
            bin: p.bin,
            quantity: p.quantity,
            batch: p.batch,
            serial: p.serial,
            saved: true,
          ),
      ];

  PickingState get _s => state.requireValue;
  void _emit(PickingState s) {
    final before = _s.picks;
    state = AsyncData(s);
    if (!identical(before, s.picks)) unawaited(_keep());
  }

  ScanTone _say(ScanTone tone, NoticeCode code, [Map<String, String> args = const {}]) {
    _emit(_s.copyWith(notice: ScanNotice(tone, code, args)));
    return tone;
  }

  String binOf(int lineNum) => _s.bins[lineNum]!;

  /// What SAP holds of [itemCode] (in [batch], when given) in [bin], as last
  /// looked up; null when it was not.
  double? _onHand(String itemCode, String bin, {String? batch}) => _stock[(itemCode, bin)]
      ?.where((r) => batch == null || r.batch == batch)
      .fold<double>(0, (s, r) => s + r.quantity);

  /// [_onHand] beyond what this list takes.
  double? _freeIn(String itemCode, String bin, {String? batch}) {
    final stock = _onHand(itemCode, bin, batch: batch);
    return stock == null ? null : max(0, stock - _s.takenFrom(itemCode, bin, batch: batch));
  }

  /// Shown on a scanned row: what its bin holds of its batch (of the item,
  /// without one), not less what is picked here, as on Goods Issue. Null
  /// while the row has no bin.
  double? stockOfPick(Pick pick) => _onHand(_s.line(pick.lineNum).itemCode, pick.bin, batch: pick.batch);

  /// Shown on a pick line once a bin was scanned or chosen for it: what that
  /// bin holds of the item, and whether that covers what is left to pick.
  ({double onHand, bool enough})? stockOfLine(int lineNum) {
    final bin = _s.chosenBin(lineNum);
    if (bin == null) return null;
    final item = _s.line(lineNum).itemCode;
    final onHand = _onHand(item, bin);
    return onHand == null ? null : (onHand: onHand, enough: _freeIn(item, bin)! + 1e-9 >= _s.openOf(lineNum));
  }

  /// Looks up what [bin] holds of [line]'s item, unless that is known.
  Future<void> _readStock(PickList pl, PickLine line, String bin) async {
    final key = (line.itemCode, bin);
    if (_stock.containsKey(key) && !_outdated.contains(key)) return;
    final rows = await ref
        .read(inventoryRepositoryProvider)
        .itemStockAt(line.itemCode, LocationRef(pl.warehouseOf(line), bin));
    _stock[key] = rows;
    _outdated.remove(key);
  }

  /// Checks right when it is picked, not at save, that [bin] holds enough of
  /// [line]'s item for what this list takes from it plus [extra]. With a
  /// [batch] the bin must hold that batch: SAP refuses to save another one.
  /// Every scan, typed or changed quantity and change of bin goes through
  /// here. Returns the error tone (and says why) when it does not, else null.
  Future<ScanTone?> _lacksStock(PickLine line, String bin, double extra, {String? batch}) async {
    if (bin.isEmpty) return null;
    await _readStock(_s.pickList, line, bin);
    if (!ref.mounted) return ScanTone.error;
    final stock = _onHand(line.itemCode, bin, batch: batch)!;
    final need = _s.takenFrom(line.itemCode, bin, batch: batch) + extra;
    // A bin holding none of the item is refused even before anything is
    // picked from it: nothing could be picked there.
    if (stock > 1e-9 && need <= stock + 1e-9) return null;
    return _sayShort(line.itemCode, bin, stock, batch: batch);
  }

  ScanTone _sayShort(String itemCode, String bin, double stock, {String? batch}) {
    _outdated.add((itemCode, bin));
    final item = _named(itemCode, batch);
    return stock <= 1e-9
        ? _say(ScanTone.error, NoticeCode.notInStock, {'item': item, 'location': bin})
        : _say(ScanTone.error, NoticeCode.insufficientStock, {'item': item, 'available': Fmt.qty(stock)});
  }

  static String _named(String itemCode, String? batch) => batch == null ? itemCode : '$itemCode · $batch';

  /// [_lacksStock] for making [bin] the bin of [line]: it must hold the item,
  /// and the picks still waiting for their bin, which move there with their
  /// batches.
  Future<ScanTone?> _binLacksStock(PickLine line, String bin) async {
    final moving = <String?, double>{};
    if (line.lineNum == _s.current && binOf(line.lineNum) != bin) {
      for (final p in _s.picks.where((p) => p.waiting)) {
        moving[p.batch] = (moving[p.batch] ?? 0) + p.quantity;
      }
    }
    if (moving.isEmpty) return _lacksStock(line, bin, 0);
    for (final MapEntry(key: batch, value: qty) in moving.entries) {
      final short = await _lacksStock(line, bin, qty, batch: batch);
      if (short != null) return short;
    }
    return null;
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
        // A row was tapped to correct its bin: the bin is for that row only.
        if (_s.pick(_s.binFor) case final row?) return _moveRow(row, code, whs);
        final forNext = _s.binFor == PickingState.nextItem;
        // Old app lock-on: the locked bin scanned again releases it.
        if (_s.sourceBin == code && !forNext) {
          _emit(_s.copyWith(clearSourceBin: true, binConfirmed: false));
          return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': code});
        }
        // With no line selected the bin is locked as the source of the items
        // scanned next, whatever their line (old app). It selects no line:
        // only an item scan does. With a bin already locked, another bin
        // just takes its place, even with a line selected: the item scanned
        // next may be of another line, so the stock is checked against that
        // item at its scan, not against the selected line's item here.
        // The same after a row was removed: the bin is for the item scanned
        // again, not for another one still waiting for its bin.
        if (current == null || forNext || (_s.sourceBin != null && _s.unscannedQty <= 0)) {
          _emit(_s.copyWith(
            picks: PickingState.settled(_s.picks),
            sourceBin: code,
            sourceWarehouse: whs,
            binConfirmed: current == null ? null : false,
            clearBinFor: true,
          ));
          return _say(ScanTone.success, NoticeCode.sourceSet, {'location': code});
        }
        // A line is selected: the bin is for it, and a locked bin follows.
        final locked = _s.sourceBin != null;
        final tone = await _binForLine(current, code, whs);
        if (locked && tone != ScanTone.error && ref.mounted) _emit(_s.copyWith(sourceBin: code, sourceWarehouse: whs));
        return tone;
      case ScanTarget.item:
      case ScanTarget.serial:
        _emit(_s.copyWith(clearBinFor: true));
        return _pickItem(res);
      case ScanTarget.pallet:
        _emit(_s.copyWith(clearBinFor: true));
        return _scanPallet(res);
      case ScanTarget.warehouse:
        return _say(ScanTone.error, NoticeCode.wrongBin, {'expected': current == null ? '-' : binOf(current.lineNum)});
      case ScanTarget.unknown:
        return _say(ScanTone.error, res.unknownNotice, res.unknownArgs);
    }
  }

  /// NVEs taken in on this screen (legacy `_allreadyScannedNves`).
  final _pallets = <String>{};

  /// A pallet is being taken in, all or nothing: kept once it is complete.
  bool _inPallet = false;

  Future<ScanTone> _scanPallet(ScanResolution res) async {
    final sscc = res.pallet!.sscc;
    if (_pallets.contains(sscc)) return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': sscc});
    final before = _s;
    _inPallet = true;
    try {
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
    } finally {
      _inPallet = false;
      if (ref.mounted) unawaited(_keep());
    }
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
    final short = await _binLacksStock(current, code);
    if (short != null) return short;
    // Lock off, item scanned first: the bin scanned next is where those
    // items came from, so they move there.
    if (unscanned) {
      _setBin(current.lineNum, code);
      return ScanTone.success;
    }
    if (own) {
      _emit(_s.copyWith(binConfirmed: true));
      return _say(ScanTone.success, NoticeCode.binConfirmed, {'bin': code});
    }
    // Mid-line, any other bin: the line's next picks come from there; what
    // was picked so far stays on its own bin.
    _setBin(current.lineNum, code);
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
    // Legacy rule: without a scanned bin the item comes from the warehouse's
    // default bin. Only a line of a warehouse without one waits for a bin
    // scan.
    if (bin.isEmpty) {
      return _say(ScanTone.warning, NoticeCode.rowLocationMissing, {'item': item.code});
    }
    // Any batch of the item may be picked (as in the old app), as long as the
    // bin it is picked from holds it; the one scanned is the one saved.
    final batch = item.isBatch ? res.batch : null;
    // As in the old app, every pick of a batch-managed item names its batch:
    // a label without one is refused rather than given a batch at save.
    if (item.isBatch && batch == null) {
      return _say(ScanTone.error, NoticeCode.batchRequired, {'item': item.code});
    }
    if (item.isSerial) {
      final serial = res.serial;
      if (serial == null) return _say(ScanTone.warning, NoticeCode.serialRequired, {'item': item.code});
      if (_s.picks.any((p) => p.serial == serial)) return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
      if (res.serialRecord == null || res.serialRecord!.binCode != bin) {
        return _say(ScanTone.error, NoticeCode.serialNotInSource, {'serial': serial, 'location': bin});
      }
    }
    final qty = item.isSerial ? 1.0 : (res.quantity ?? 1);
    // What this line can't take goes on the item's other lines (old app), all
    // from the same bin and so in the same warehouse.
    final whs = _s.warehouseOf(line.lineNum);
    final lines = [
      line,
      for (final l in _s.pickList.lines)
        if (l.lineNum != line.lineNum && l.itemCode == item.code && _s.warehouseOf(l.lineNum) == whs) l,
    ];
    double openOf(PickLine l) => _s.openOf(l.lineNum);
    final parts = splitOverLines(lines, qty, openOf);
    if (parts.isEmpty) {
      return _say(ScanTone.error, NoticeCode.exceedsOpen,
          {'item': item.code, 'open': Fmt.qty(openInAll(lines, openOf))});
    }
    // The bin must hold this much more, also when it is only the default bin:
    // the pick is saved from there unless another bin is scanned, which is
    // then checked too. A serial was already found in its bin above: its
    // stock is only read to be shown.
    if (item.isSerial) {
      await _readStock(_s.pickList, line, bin);
      if (!ref.mounted) return ScanTone.error;
    } else {
      final short = await _lacksStock(line, bin, qty, batch: batch);
      if (short != null) return short;
    }
    return _addPick(parts, batch: batch, serial: item.isSerial ? res.serial : null, step: res.packQuantity);
  }

  /// Adds the scan: a row of its own on each line it is for, all from the bin
  /// of the first. [step] is the label's own quantity.
  ScanTone _addPick(List<(PickLine, double)> parts, {String? batch, String? serial, double? step}) {
    final bin = binOf(parts.first.$1.lineNum);
    // Lock off and no bin scanned: the pick waits for the bin scanned next.
    // A serial was already checked against its bin, so it never waits.
    final unscanned = !_s.locked && !_s.binConfirmed && serial == null;
    final rows = [
      for (final (line, qty) in parts)
        Pick(
          id: ++_seq,
          lineNum: line.lineNum,
          bin: bin,
          quantity: qty,
          batch: batch,
          serial: serial,
          step: step ?? 1,
          waiting: unscanned,
        ),
    ];
    // The next scans go on with the last line, from the same bin.
    final line = parts.last.$1;
    _emit(_s.copyWith(
      picks: [...unscanned ? _s.picks : PickingState.settled(_s.picks), ...rows],
      selectedPick: rows.last.id,
      bins: {..._s.bins, for (final (l, _) in parts) l.lineNum: bin},
      current: line.lineNum,
    ));
    final ScanTone tone;
    if (!_s.isDone(line)) {
      tone = _say(ScanTone.success, NoticeCode.qtyIncreased,
          {'item': line.itemCode, 'qty': Fmt.qty(_s.scannedOf(line.lineNum))});
    } else if (unscanned) {
      // The line stays selected until its bin is scanned.
      tone = _say(ScanTone.success, NoticeCode.lineComplete, {'item': line.itemCode});
    } else {
      tone = _advance(bin);
    }
    if (parts.length == 1 || _s.notice?.code == NoticeCode.allComplete) return tone;
    final qty = parts.fold(0.0, (s, p) => s + p.$2);
    return _say(ScanTone.success, NoticeCode.scanSplit,
        {'item': line.itemCode, 'qty': Fmt.qty(qty), 'count': '${parts.length}'});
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
    _emit(_s.copyWith(current: lineNum, binConfirmed: keepLock, clearSelectedPick: true, clearBinFor: true));
  }

  /// Selects a scanned row, for "Remove selected row". The line (and bin) the
  /// next scans go to stay as they are.
  void selectPick(int id) => _emit(_s.copyWith(selectedPick: id));

  /// Whether [raw] is a bin, for a scan made while a row's keypad is open.
  Future<bool> isBin(String raw) async {
    final res = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    return res.asLocationScan.target == ScanTarget.bin;
  }

  /// The next bin scanned is for this scanned row, whatever is selected or
  /// waiting for a bin, until something else is scanned or changed.
  void awaitRowBin(int id) {
    final row = _s.pick(id);
    if (row == null || row.saved) return;
    _emit(_s.copyWith(selectedPick: id, binFor: id));
    _say(ScanTone.info, NoticeCode.scanRowBin, {'item': _s.line(row.lineNum).itemCode, 'location': row.bin});
  }

  /// The bin chosen for one scanned row in the bin picker, checked like a
  /// scanned one: a bin that lacks it is refused (the error tone).
  Future<ScanTone?> changeRowBin(int id, String bin) async {
    final row = _s.pick(id);
    if (row == null || row.saved) return null;
    return _moveRow(row, bin, _s.warehouseOf(row.lineNum));
  }

  /// Makes [bin] of warehouse [whs] the bin of [row]. All other rows, and the
  /// bins the next scans come from, stay as they are.
  Future<ScanTone> _moveRow(Pick row, String bin, String whs) async {
    final line = _s.line(row.lineNum);
    final lineWhs = _s.warehouseOf(row.lineNum);
    if (whs != lineWhs) return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': lineWhs});
    // The only row still waiting for its bin: as without a tap, the line's
    // next picks come from that bin too.
    if (row.waiting && row.lineNum == _s.current && _s.picks.where((p) => p.waiting).length == 1) {
      return changeBin(row.lineNum, bin);
    }
    if (row.bin != bin) {
      final short = row.serial == null
          ? await _lacksStock(line, bin, row.quantity, batch: row.batch)
          : await _lacksSerial(line, bin, row.serial!);
      if (short != null) return short;
      // Removed while its stock was looked up.
      if (_s.pick(row.id) == null) return ScanTone.info;
    }
    _emit(_s.copyWith(
      picks: [for (final p in _s.picks) p.id == row.id ? p.copyWith(bin: bin, waiting: false) : p],
      clearBinFor: true,
    ));
    return _say(ScanTone.success, NoticeCode.rowLocationSet, {'item': line.itemCode, 'location': bin});
  }

  /// [_lacksStock] for a serial: [bin] must hold that very one.
  Future<ScanTone?> _lacksSerial(PickLine line, String bin, String serial) async {
    await _readStock(_s.pickList, line, bin);
    if (!ref.mounted) return ScanTone.error;
    if (_holdsSerial(line.itemCode, bin, serial)!) return null;
    _outdated.add((line.itemCode, bin));
    return _say(ScanTone.error, NoticeCode.serialNotInSource, {'serial': serial, 'location': bin});
  }

  /// Whether [bin] holds that very serial, as last looked up; null when it
  /// was not.
  bool? _holdsSerial(String itemCode, String bin, String serial) =>
      _stock[(itemCode, bin)]?.any((r) => r.serial == serial && r.quantity > 0);

  /// Why [pick] can't be saved as it is, by the stock last looked up here;
  /// empty when nothing is known against it.
  List<ScanProblem> problemsOf(Pick pick) => _problemsOf(_s, pick);

  List<ScanProblem> _problemsOf(PickingState s, Pick p) {
    final item = s.line(p.lineNum).itemCode;
    final stock = _onHand(item, p.bin, batch: p.batch);
    final gone = switch (p.serial) {
      null => stock != null && stock <= 1e-9,
      final serial => _holdsSerial(item, p.bin, serial) == false,
    };
    return [
      if (gone)
        ScanProblem.notInBin
      else if (stock != null && s.takenFrom(item, p.bin, batch: p.batch) > stock + 1e-9)
        ScanProblem.binShort,
      if (s.overOf(p.lineNum) > 0) ScanProblem.overLine,
    ];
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

  /// The bin a quantity typed on [line] comes from: the locked one, as for a
  /// scan, else the line's own. Null (and says why) when the locked bin is in
  /// another warehouse than the line.
  String? _entryBin(PickLine line) {
    final whs = _s.warehouseOf(line.lineNum);
    if (_s.sourceBin != null && _s.sourceWarehouse != whs) {
      _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': whs});
      return null;
    }
    return _s.sourceBin ?? binOf(line.lineNum);
  }

  /// The most that can be typed on [lineNum]: what it still needs, and no more
  /// than its bin still holds. Says why when that is nothing.
  Future<double> maxEntry(int lineNum) async {
    final line = _s.line(lineNum);
    final bin = _entryBin(line);
    if (bin == null || await _lacksStock(line, bin, 0) != null) return 0;
    final open = _s.openOf(lineNum);
    final free = _freeIn(line.itemCode, bin);
    if (free == null) return open;
    if (free <= 1e-9) {
      _sayShort(line.itemCode, bin, _onHand(line.itemCode, bin)!);
      return 0;
    }
    return _exact(min(open, free));
  }

  /// A quantity typed on a line is a row of its own, like a scan, up to what
  /// the line still needs. Refused (the error tone) when its bin holds less.
  Future<ScanTone?> addEntered(int lineNum, double qty) async {
    if (needsScan(lineNum)) return null;
    final line = _s.line(lineNum);
    final add = min(qty, _s.openOf(lineNum));
    if (add <= 0) return null;
    final bin = _entryBin(line);
    if (bin == null) return ScanTone.error;
    final short = await _lacksStock(line, bin, add);
    if (short != null) return short;
    final current = lineNum == _s.current;
    final fromLocked = _s.sourceBin == bin;
    final row = Pick(
      id: ++_seq,
      lineNum: lineNum,
      bin: bin,
      quantity: add,
      step: _s.stepOf(lineNum),
      // Lock off and no bin scanned: an entered quantity waits for its bin too.
      waiting: current && !fromLocked && !_s.locked && !_s.binConfirmed,
    );
    _emit(_s.copyWith(
      picks: [..._s.picks, row],
      selectedPick: row.id,
      clearBinFor: true,
      bins: fromLocked ? {..._s.bins, lineNum: bin} : null,
      binConfirmed: fromLocked && current ? true : null,
    ));
    return null;
  }

  /// The most a row may be set to: what it has plus what its line still
  /// needs, and no more than its bin holds. A serial stays 1.
  double maxOf(Pick pick) {
    if (pick.serial != null) return 1;
    final open = _s.openOf(pick.lineNum);
    final free = _freeIn(_s.line(pick.lineNum).itemCode, pick.bin, batch: pick.batch);
    return _exact(pick.quantity + (free == null ? open : min(open, free)));
  }

  /// To the 6 decimals SAP keeps, so sums like 2.4 + 1.2 are still allowed
  /// when exactly 3.6 is left.
  static double _exact(double v) => (v * 1e6).roundToDouble() / 1e6;

  /// Changes one scanned row, up or down. Its bin and batch stay, and so do
  /// all other rows (old app); 0 removes it. Raising it beyond what its bin
  /// holds is refused (the error tone).
  Future<ScanTone?> setPickQty(int id, double qty) async {
    final pick = _s.pick(id);
    if (pick == null || pick.saved) return null;
    if (qty <= 0) {
      removePick(id);
      return null;
    }
    if (pick.serial != null) return null;
    final next = min(qty, pick.quantity + _s.openOf(pick.lineNum));
    if (next > pick.quantity) {
      final short = await _lacksStock(_s.line(pick.lineNum), pick.bin, next - pick.quantity, batch: pick.batch);
      if (short != null) return short;
    }
    _emit(_s.copyWith(
      picks: [for (final p in _s.picks) p.id == id ? p.copyWith(quantity: next) : p],
      selectedPick: id,
      // A quantity was what the row was tapped for.
      clearBinFor: _s.pick(_s.binFor) != null,
    ));
    return null;
  }

  /// Removes one scanned row. The next bin scanned is then for the item
  /// scanned again, unless other rows of its line, or of the scan split over
  /// it, still wait for theirs.
  void removePick(int id) {
    final pick = _s.pick(id);
    if (pick == null || pick.saved) return;
    final waits = _s.picks.any((p) => p.waiting && p.id != id && (pick.waiting || p.lineNum == pick.lineNum));
    _emit(_s.copyWith(
      picks: [for (final p in _s.picks) if (p.id != id) p],
      clearSelectedPick: true,
      binFor: PickingState.nextItem,
      clearBinFor: waits,
      notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _s.line(pick.lineNum).itemCode}),
    ));
  }

  /// The bin chosen in the bin picker, checked like a scanned one: a bin
  /// holding too little is refused (the error tone).
  Future<ScanTone> changeBin(int lineNum, String bin) async {
    final short = await _binLacksStock(_s.line(lineNum), bin);
    if (short != null) return short;
    _setBin(lineNum, bin);
    return ScanTone.success;
  }

  /// Makes [bin] the line's bin (from a bin scan or the bin picker). With
  /// the lock off, what was picked on the line before a bin was scanned
  /// moves to [bin]. The header lock is left as it is.
  void _setBin(int lineNum, String bin) {
    final s = _s;
    final from = binOf(lineNum);
    // Each waiting pick moves with its own batch.
    bool moves(Pick p) => p.waiting && lineNum == s.current && from != bin;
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
      clearBinFor: true,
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
      _emit(_s.copyWith(clearSourceBin: true, binConfirmed: false, clearBinFor: true));
      _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': src});
      return;
    }
    final lock = !_s.locked;
    _emit(_s.copyWith(locked: lock, binConfirmed: lock, picks: PickingState.settled(_s.picks), clearBinFor: true));
  }

  /// Removes every row scanned on the line; what SAP holds stays.
  void resetLine(int lineNum) {
    if (!_s.scannedOn(lineNum)) return;
    _emit(_s.copyWith(
      picks: [for (final p in _s.picks) if (p.saved || p.lineNum != lineNum) p],
      clearSelectedPick: true,
      binFor: PickingState.nextItem,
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
      clearBinFor: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
    ));
  }

  /// Checked before the review. Stock is what was last looked up here: every
  /// pick was already checked against it when it was scanned, so this catches
  /// what no longer fits since ([problemsOf]).
  List<ValidationIssue> validate() {
    final short = <String, double>{};
    for (final p in _s.scans) {
      final item = _s.line(p.lineNum).itemCode;
      final problems = problemsOf(p);
      if (problems.contains(ScanProblem.notInBin)) {
        short[_named(item, p.batch ?? p.serial)] = 0;
      } else if (problems.contains(ScanProblem.binShort)) {
        short[_named(item, p.batch)] = _onHand(item, p.bin, batch: p.batch)!;
      }
    }
    return DocumentValidators.picking(
      _s.pickList,
      _s.picked,
      {for (final l in _s.pickList.lines) l.lineNum: _s.serialsOf(l.lineNum)},
      _s.items,
      short,
      hasBin: _s.scans.every((p) => p.bin.isNotEmpty),
      scanned: {for (final p in _s.scans) p.lineNum},
    );
  }

  /// Sends only what was picked here since the list was opened. It is added
  /// to what SAP holds at that moment, not to what it held when the list was
  /// opened: another device may have picked on it since.
  Future<PostingResult> save() async {
    final added = _s.copyWith(picks: _s.scans);
    final picks = [
      for (final l in added.pickList.lines)
        if (added.scannedOn(l.lineNum))
          PickInput(
            lineNum: l.lineNum,
            pickedQty: added.pickedOf(l.lineNum),
            binCode: added.bins[l.lineNum]!,
            byBin: added.pickedBins(l.lineNum),
            batchesByBin: added.pickedBatches(l.lineNum),
            serials: added.serialsOf(l.lineNum),
          ),
    ];
    final before = _unanswered;
    final PostingResult result;
    try {
      result = await ref.read(pickListRepositoryProvider).savePick(
        absEntry,
        picks,
        user: ref.read(currentUserNameProvider),
        unanswered: before,
        // Kept on the device before it is sent: the app may be closed, or the
        // battery empty, before SAP answers.
        onSend: (attempts) {
          _unanswered = attempts;
          return _keep();
        },
      );
    } on SapException catch (e) {
      // SAP answered that it did not save it.
      if (e.failure == null && !identical(_unanswered, before)) {
        _unanswered = before;
        unawaited(_keep());
      }
      rethrow;
    }
    unawaited(_drafts.remove(_owner, absEntry));
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) ref.invalidateSelf();
    return result;
  }
}

final pickingControllerProvider =
    AsyncNotifierProvider.autoDispose.family<PickingController, PickingState, int>(PickingController.new);

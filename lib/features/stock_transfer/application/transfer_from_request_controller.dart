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
import '../../../shared/transaction/doc_draft.dart';
import '../../../shared/transaction/pallet_scan.dart';
import '../../../shared/validation/validators.dart';

/// Pick lists with goods picked for a transfer request and not transferred yet.
final pickedTransfersProvider = FutureProvider.autoDispose<List<PickList>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(pickedTransferRepositoryProvider).transferable();
});

/// One scan (or one typed or filled quantity) of a pick list line, its own row
/// as in the old app: its batch or serial, the bin it was picked from and the
/// bin it goes to. Changing or removing it never touches another row.
@immutable
class TransferRow implements DocRow<TransferRow> {
  const TransferRow({
    required this.id,
    required this.lineNum,
    required this.quantity,
    required this.fromBin,
    this.to,
    this.batch,
    this.serial,
    this.step = 1,
  });

  /// A row kept on the device ([toJson]).
  TransferRow.fromJson(Map<String, Object?> j)
      : id = j['id'] as int,
        lineNum = j['line'] as int,
        quantity = (j['qty'] as num).toDouble(),
        fromBin = j['from'] as String,
        to = locationFromJson(j['to']),
        batch = j['batch'] as String?,
        serial = j['serial'] as String?,
        step = (j['step'] as num).toDouble();

  @override
  Map<String, Object?> toJson() => {
        'id': id,
        'line': lineNum,
        'qty': quantity,
        'from': fromBin,
        'to': locationToJson(to),
        'batch': batch,
        'serial': serial,
        'step': step,
      };

  @override
  final int id;
  @override
  final int lineNum;
  @override
  final double quantity;
  @override
  String get place => ['$fromBin → ${to?.label ?? '?'}', ?batch, ?serial].join(' · ');
  final String fromBin;

  /// The target the header showed at the scan, else the default of the
  /// warehouse it goes to ([TfrState.defaults]). Null when that has bins but no
  /// default one and none was scanned yet: the next bin scanned fills every row
  /// waiting for it.
  final LocationRef? to;
  final String? batch;
  final String? serial;

  /// What +/− steps by: the scanned label's quantity, else 1.
  final double step;

  /// Whether it was scanned off [pick] of its line.
  bool isOf(SavedPick pick) => pick.bin == fromBin && pick.batch == batch && pick.serial == serial;

  TransferRow copyWith({double? quantity, LocationRef? to}) => TransferRow(
        id: id,
        lineNum: lineNum,
        quantity: quantity ?? this.quantity,
        fromBin: fromBin,
        to: to ?? this.to,
        batch: batch,
        serial: serial,
        step: step,
      );

  @override
  TransferRow? without(TransferRow sent) {
    final left = quantity - sent.quantity;
    return left < 1e-6 ? null : copyWith(quantity: left);
  }
}

/// The signed-in user's pick lists with scans not transferred yet. The drafts
/// of v1 were kept by transfer request, and are not read any more.
final transferDraftsProvider = NotifierProvider<DocDrafts<TransferRow>, Map<int, DocDraft<TransferRow>>>(
    () => DocDrafts('transfer_draft.v2', TransferRow.fromJson));

/// A pick of a pick list line.
typedef LinePick = ({PickLine line, SavedPick pick});

@immutable
class TfrState {
  const TfrState({
    required this.pickList,
    required this.items,
    this.rows = const [],
    required this.stock,
    required this.destination,
    this.defaults = const {},
    this.destinationLocked = false,
    this.selectedRow,
    this.notice,
    this.gone = const [],
    this.unsure = const {},
  });

  /// With its lines of transfer requests only ([PickList.forTransfer]).
  final PickList pickList;
  final Map<String, Item> items;

  /// What is being transferred now, oldest scan first.
  final List<TransferRow> rows;

  /// Stock per item.
  final Map<String, List<StockRecord>> stock;

  /// Target bin of the next scans, shown in the header.
  final LocationRef destination;

  /// Per warehouse the goods go to, where they go while no bin was scanned
  /// ([Warehouse.defaultLocation]). As in the old app no bin is asked for
  /// first; that took the default of the item's own warehouse, though, not of
  /// the one the goods go to.
  final Map<String, LocationRef> defaults;
  final bool destinationLocked;

  /// Row last scanned or tapped; target of "Remove selected row".
  final int? selectedRow;
  final ScanNotice? notice;

  /// Scans of a paused transfer whose line is not on the pick list any more,
  /// with their item: they can't be posted, and are dropped once the user has
  /// seen them.
  final List<({String itemCode, TransferRow row})> gone;

  /// Rows of which only the user can tell whether SAP holds them already
  /// ([UnansweredPost.isIn]).
  final Set<int> unsure;

  /// What was picked and is not scanned yet, as the old app lists it: one per
  /// bin and batch or serial, gone once it is scanned in full.
  List<LinePick> get toScan => [
        for (final line in pickList.lines)
          for (final pick in line.savedPicks)
            if (leftOf((line: line, pick: pick)) > 0) (line: line, pick: pick),
      ];

  PickLine line(int lineNum) => pickList.lines.firstWhere((l) => l.lineNum == lineNum);
  TransferRow? row(int? id) => rows.where((r) => r.id == id).firstOrNull;

  /// Warehouse the rows of [lineNum] go to.
  String targetWarehouse(int lineNum) => line(lineNum).request!.toWarehouse;

  double qtyOf(int lineNum) => rows.where((r) => r.lineNum == lineNum).fold(0, (s, r) => s + r.quantity);

  /// What [line] can still take.
  double openOf(PickLine line) => _positive(line.toTransfer - qtyOf(line.lineNum));

  /// How much too much is on [line], when SAP has less to transfer than was
  /// scanned.
  double overOf(PickLine line) => _positive(qtyOf(line.lineNum) - line.toTransfer);

  double _scannedOf(LinePick p) =>
      rows.where((r) => r.lineNum == p.line.lineNum && r.isOf(p.pick)).fold(0, (s, r) => s + r.quantity);

  /// What of [p] is not scanned yet, no more than its line can still take.
  double leftOf(LinePick p) => _positive(min(p.pick.quantity - _scannedOf(p), openOf(p.line)));

  /// [leftOf] as far as its bin still holds it: somebody may have taken the
  /// goods from there since they were picked.
  double freeOf(LinePick p) {
    final (:line, :pick) = p;
    return _positive(min(
        leftOf(p),
        stockIn(line, pick.bin, batch: pick.batch, serial: pick.serial) -
            takenFrom(line, pick.bin, batch: pick.batch, serial: pick.serial)));
  }

  /// Why [row] can't be posted as it is, by what SAP held when the pick list
  /// was read; empty when nothing is known.
  List<ScanProblem> problemsOf(TransferRow row) {
    final line = this.line(row.lineNum);
    final held = stockIn(line, row.fromBin, batch: row.batch, serial: row.serial);
    return [
      if (_scannedOf((line: line, pick: _pickOf(row))) > pickedOf(row) + 1e-6) ScanProblem.notPicked,
      if (held <= 1e-9)
        ScanProblem.notInBin
      else if (takenFrom(line, row.fromBin, batch: row.batch, serial: row.serial) > held + 1e-9)
        ScanProblem.binShort,
      if (overOf(line) > 0) ScanProblem.overLine,
    ];
  }

  SavedPick _pickOf(TransferRow row) =>
      (bin: row.fromBin, quantity: row.quantity, batch: row.batch, serial: row.serial);

  /// How much SAP holds as picked of what [row] was scanned off.
  double pickedOf(TransferRow row) =>
      line(row.lineNum).savedPicks.where(row.isOf).fold(0, (s, p) => s + p.quantity);

  double get totalNow => rows.fold(0, (s, r) => s + r.quantity);
  int get activeLines => {for (final r in rows) r.lineNum}.length;

  /// Stock of the item of [line] in [bin] of its warehouse, of [batch] or
  /// [serial] only, when given.
  double stockIn(PickLine line, String bin, {String? batch, String? serial}) =>
      (stock[line.itemCode] ?? const <StockRecord>[])
          .where((r) =>
              r.binCode == bin &&
              r.warehouseCode == pickList.warehouseOf(line) &&
              (batch == null || r.batch == batch) &&
              (serial == null || r.serial == serial))
          .fold(0, (s, r) => s + r.quantity);

  /// What the rows here take of that, for whichever line.
  double takenFrom(PickLine line, String bin, {String? batch, String? serial}) => rows
      .where((r) =>
          r.fromBin == bin &&
          (batch == null || r.batch == batch) &&
          (serial == null || r.serial == serial) &&
          this.line(r.lineNum).itemCode == line.itemCode)
      .fold(0, (s, r) => s + r.quantity);

  /// Every row knows its target bin.
  bool get allHaveTargets => rows.every((r) => r.to != null);

  /// The bins this transfer goes to, for display.
  String get destinationLabel {
    final used = {for (final r in rows) ?r.to?.label};
    return used.isEmpty ? destination.label : used.join(', ');
  }

  /// The target of the next scan of [lineNum]: the header's when that is in its
  /// warehouse, else its warehouse's default. Null when that has none.
  LocationRef? targetFor(int lineNum) {
    final whs = targetWarehouse(lineNum);
    return (destination.hasBin || destinationLocked) && destination.warehouseCode == whs ? destination : defaults[whs];
  }

  TfrState copyWith({
    List<TransferRow>? rows,
    LocationRef? destination,
    bool? destinationLocked,
    int? selectedRow,
    bool clearSelectedRow = false,
    ScanNotice? notice,
    List<({String itemCode, TransferRow row})>? gone,
    Set<int>? unsure,
  }) =>
      TfrState(
        pickList: pickList,
        items: items,
        rows: rows ?? this.rows,
        stock: stock,
        destination: destination ?? this.destination,
        defaults: defaults,
        destinationLocked: destinationLocked ?? this.destinationLocked,
        selectedRow: clearSelectedRow ? null : (selectedRow ?? this.selectedRow),
        notice: notice ?? this.notice,
        gone: gone ?? this.gone,
        unsure: unsure ?? this.unsure,
      );

  /// What a [DocDraft] keeps of this.
  Object get _kept => (rows, destination, destinationLocked, selectedRow);
}

double _positive(double v) => v > 1e-9 ? v : 0;

/// Stock transfer of what was picked for a transfer request, as in the old
/// app: the items are scanned again and go to the default bin of the warehouse
/// requested unless another one is scanned, the bin they come from is the one
/// they were picked from.
class TransferFromRequestController extends AsyncNotifier<TfrState> {
  TransferFromRequestController(this.absEntry);

  /// The pick list.
  final int absEntry;
  int _seq = 0;

  /// The last posting, when SAP never answered it.
  UnansweredPost<TransferRow>? _unanswered;

  /// Where the scans are kept on the device, and for whom.
  late DocDrafts<TransferRow> _drafts;
  late String _owner;

  @override
  Future<TfrState> build() {
    _drafts = ref.read(transferDraftsProvider.notifier);
    _owner = ref.read(scanDraftOwnerProvider);
    return _load();
  }

  /// The pick list as SAP holds it now, with the scans kept of it.
  Future<TfrState> _load() async {
    final draft = ref.read(transferDraftsProvider)[absEntry];
    final scanned = {for (final r in draft?.rows ?? const <TransferRow>[]) r.lineNum};
    final repo = ref.read(inventoryRepositoryProvider);
    final pl = (await ref.read(pickListRepositoryProvider).pickList(absEntry)).forTransfer;
    final items = await repo.items(pl.lines.map((l) => l.itemCode));
    final stock = <String, List<StockRecord>>{};
    for (final line in pl.lines.where((l) => l.toTransfer > 0 || scanned.contains(l.lineNum))) {
      stock[line.itemCode] ??= await repo.stockForItem(line.itemCode);
    }
    final defaults = {
      for (final w in await repo.warehouses())
        if (pl.toWarehouses.contains(w.code)) w.code: ?w.defaultLocation,
    };
    final first = pl.toWarehouses.firstOrNull ?? '';
    final s = TfrState(
      pickList: pl,
      items: items,
      stock: stock,
      destination: defaults[first] ?? LocationRef(first),
      defaults: defaults,
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
    if (draft != null) return _resume(draft, s);
    _unanswered = null;
    _pallets.clear();
    return s;
  }

  /// Goes on with a paused transfer, checked against what SAP holds now.
  Future<TfrState> _resume(DocDraft<TransferRow> draft, TfrState s) async {
    final lines = {for (final l in s.pickList.lines) l.lineNum: l};
    final r = draft.resume(
      // By the request, not by the picks: only there is it sure that a
      // transfer shows (see [RequestRow.openQty]).
      open: {for (final l in lines.values) l.lineNum: l.request!.openQty},
      still: (row, item) =>
          lines[row.lineNum]?.itemCode == item &&
          (row.to == null || row.to!.warehouseCode == lines[row.lineNum]!.request!.toWarehouse),
    );
    _unanswered = r.unanswered;
    _seq = draft.rows.fold(_seq, (m, row) => max(m, row.id));
    _pallets.clear();
    var next = s.copyWith(gone: r.gone, unsure: r.unsure);
    if (r.rows.isNotEmpty) {
      final sameTarget = s.pickList.toWarehouses.contains(draft.destination.warehouseCode) &&
          (draft.destination.hasBin || draft.destinationLocked);
      next = next.copyWith(
        // A row still waiting for its target gets the default by now.
        rows: [for (final row in r.rows) row.to == null ? row.copyWith(to: s.targetFor(row.lineNum)) : row],
        destination: sameTarget ? draft.destination : null,
        destinationLocked: sameTarget && draft.destinationLocked,
        selectedRow: r.rows.any((row) => row.id == draft.selectedRow) ? draft.selectedRow : null,
      );
      _pallets.addAll(draft.pallets);
    }
    // Kept as it is until the user has seen what is dropped.
    if (r.gone.isEmpty) await _store(next, draft.changedAt);
    return next.copyWith(
      notice: resumedNotice(
        count: r.rows.length,
        misfits: r.rows.where((row) => next.problemsOf(row).isNotEmpty).length,
        inSap: r.inSap,
        at: draft.changedAt,
      ),
    );
  }

  /// The user has seen the scans that no longer fit ([TfrState.gone]).
  void dropGone() {
    _emit(_s.copyWith(gone: const []));
    unawaited(_keep());
  }

  /// The user's answer about [TfrState.unsure]: SAP holds these rows and they
  /// leave the list, or they are still to be posted.
  void settleUnsure({required bool inSap}) {
    final sent = _unanswered;
    _unanswered = null;
    _emit(_s.copyWith(rows: inSap ? sent?.leftOf(_s.rows) : null, unsure: const {}));
    unawaited(_keep());
  }

  /// Keeps what is scanned on the device, after every change, until it is
  /// posted in SAP or removed: the user can stop at any moment.
  Future<void> _keep() => _inPallet ? Future.value() : _store(_s, DateTime.now());

  Future<void> _store(TfrState s, DateTime changedAt) {
    if (s.rows.isEmpty) return _drafts.remove(_owner, absEntry);
    return _drafts.put(
      _owner,
      DocDraft(
        docEntry: absEntry,
        docNum: absEntry,
        title: s.pickList.title,
        changedAt: changedAt,
        rows: s.rows,
        items: {for (final r in s.rows) r.lineNum: s.line(r.lineNum).itemCode},
        destination: s.destination,
        destinationLocked: s.destinationLocked,
        selectedRow: s.selectedRow,
        pallets: {..._pallets},
        unanswered: _unanswered,
      ),
    );
  }

  TfrState get _s => state.requireValue;
  void _emit(TfrState s) {
    final before = _s._kept;
    state = AsyncData(s);
    if (before != s._kept) unawaited(_keep());
  }

  ScanTone _say(ScanTone tone, NoticeCode code, [Map<String, String> args = const {}]) {
    _emit(_s.copyWith(notice: ScanNotice(tone, code, args)));
    return tone;
  }

  Future<ScanTone> handleScan(String raw) async {
    final scanned = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!ref.mounted) return ScanTone.error;
    // Legacy rule: a warehouse code stands for its default bin.
    if (scanned.lacksDefaultBin) {
      return _say(ScanTone.error, NoticeCode.noDefaultBin, {'warehouse': scanned.warehouse!.code});
    }
    final res = scanned.asLocationScan;
    switch (res.target) {
      case ScanTarget.bin:
        return _scanTarget(LocationRef(res.bin!.warehouseCode, res.bin!.code));
      case ScanTarget.warehouse:
        return _scanTarget(LocationRef(res.warehouse!.code));
      case ScanTarget.item:
      case ScanTarget.serial:
        return _scanItem(res);
      case ScanTarget.pallet:
        return _scanPallet(res);
      case ScanTarget.unknown:
        return _say(ScanTone.error, res.unknownNotice, res.unknownArgs);
    }
  }

  /// Only where the goods go is scanned: they come from where they were picked.
  ScanTone _scanTarget(LocationRef loc) {
    final targets = _s.pickList.toWarehouses;
    if (!targets.contains(loc.warehouseCode)) {
      return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': targets.join(', ')});
    }
    if (_s.destinationLocked && _s.destination == loc) {
      // Scanning the locked bin again releases it, as on the legacy terminal.
      _emit(_s.copyWith(destinationLocked: false, clearSelectedRow: true));
      return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': loc.label});
    }
    // Legacy rule: with no bin locked, a bin is for the selected row (which is
    // then released), unless rows still wait for theirs.
    final row = _s.destinationLocked || !_s.allHaveTargets ? null : _s.row(_s.selectedRow);
    if (row != null) {
      final own = _s.targetWarehouse(row.lineNum);
      if (loc.warehouseCode != own) return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': own});
      _emit(_s.copyWith(rows: _replaced(row.copyWith(to: loc)), clearSelectedRow: true));
      return _say(ScanTone.success, NoticeCode.rowLocationSet,
          {'item': _s.line(row.lineNum).itemCode, 'location': loc.label});
    }
    // Any other bin replaces the locked one and is locked in its place.
    setDestination(loc);
    return ScanTone.success;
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
        scanLine: (line) async => _scanItem(line),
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

  List<TransferRow> _replaced(TransferRow row) => [for (final r in _s.rows) r.id == row.id ? row : r];

  ScanTone _scanItem(ScanResolution res) {
    final item = res.item!;
    final lines = [for (final l in _s.pickList.lines) if (l.itemCode == item.code && l.toTransfer > 0) l];
    if (lines.isEmpty) return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': item.code});
    // As in the old app, each scan names its own batch or serial.
    final batch = item.isBatch ? res.batch : null;
    final serial = item.isSerial ? res.serial : null;
    if (item.isBatch && batch == null) return _say(ScanTone.error, NoticeCode.batchRequired, {'item': item.code});
    if (item.isSerial) {
      if (serial == null) return _say(ScanTone.warning, NoticeCode.serialRequired, {'item': item.code});
      if (_s.rows.any((r) => r.serial == serial && _s.line(r.lineNum).itemCode == item.code)) {
        return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
      }
    }
    final name = [item.code, ?batch, ?serial].join(' · ');
    final picks = [
      for (final line in lines)
        for (final pick in line.savedPicks)
          if (pick.batch == batch && pick.serial == serial) (line: line, pick: pick),
    ];
    if (picks.isEmpty) return _say(ScanTone.error, NoticeCode.notPicked, {'item': name});
    final qty = item.isSerial ? 1.0 : (res.quantity ?? 1);
    final left = _sum(picks, _s.leftOf);
    if (qty > left + 1e-9) return _say(ScanTone.error, NoticeCode.exceedsOpen, {'item': name, 'open': Fmt.qty(left)});
    final (:next, :rest) = _taking(picks, qty, step: res.packQuantity);
    if (rest > 1e-9) {
      final free = _sum(picks, _s.freeOf);
      return free <= 0
          ? _say(ScanTone.error, NoticeCode.notInStock,
              {'item': name, 'location': {for (final p in picks) p.pick.bin}.join(', ')})
          : _say(ScanTone.error, NoticeCode.insufficientStock, {'item': name, 'available': Fmt.qty(free)});
    }
    _emit(next);
    final line = _s.line(_s.rows.last.lineNum);
    if (_s.openOf(line) <= 0) return _say(ScanTone.success, NoticeCode.lineComplete, {'item': item.code});
    return _say(
        ScanTone.success, NoticeCode.qtyIncreased, {'item': item.code, 'qty': Fmt.qty(_s.qtyOf(line.lineNum))});
  }

  /// [of] each of [picks] in all, no more than their lines can still take.
  double _sum(List<LinePick> picks, double Function(LinePick) of) {
    final byLine = <int, double>{};
    for (final p in picks) {
      byLine[p.line.lineNum] = (byLine[p.line.lineNum] ?? 0) + of(p);
    }
    return byLine.entries.fold(0, (s, e) => s + min(e.value, _s.openOf(_s.line(e.key))));
  }

  /// The scans with [qty] of [picks] added: one row when one of them has it
  /// all, else as far as each has it, a row each like the old app. [rest] is
  /// what none of them has.
  ({TfrState next, double rest}) _taking(List<LinePick> picks, double qty, {double? step}) {
    final whole = picks.where((p) => _s.freeOf(p) + 1e-9 >= qty).firstOrNull;
    var next = _s;
    var rest = qty;
    for (final p in whole == null ? picks : [whole]) {
      final take = min(rest, next.freeOf(p));
      if (take <= 1e-9) continue;
      final row = TransferRow(
        id: ++_seq,
        lineNum: p.line.lineNum,
        quantity: take,
        fromBin: p.pick.bin,
        to: next.targetFor(p.line.lineNum),
        batch: p.pick.batch,
        serial: p.pick.serial,
        step: step ?? 1,
      );
      next = next.copyWith(rows: [...next.rows, row], selectedRow: row.id);
      rest -= take;
    }
    return (next: next, rest: rest);
  }

  /// Selects a scanned row, for "Remove selected row" and a bin scanned for it.
  void selectRow(int id) => _emit(_s.copyWith(selectedRow: id));

  /// Every row of a batch- or serial-managed item names its batch or serial,
  /// so it is scanned (or filled in), not typed.
  bool needsScan(int lineNum) {
    final item = _s.items[_s.line(lineNum).itemCode];
    return item != null && (item.isBatch || item.isSerial);
  }

  void sayScanRequired(int lineNum) {
    final code = _s.line(lineNum).itemCode;
    final serial = _s.items[code]?.isSerial ?? false;
    _say(ScanTone.warning, serial ? NoticeCode.serialRequired : NoticeCode.batchRequired, {'item': code});
  }

  /// A quantity typed on a pick is a row of its own, like a scan.
  void addEntered(LinePick p, double qty) {
    if (needsScan(p.line.lineNum)) return;
    _emit(_taking([p], qty).next);
  }

  /// The most a row may be set to: what it has plus what is left of the pick
  /// it was scanned off. A serial stays 1.
  double maxOf(TransferRow row) {
    if (row.serial != null) return 1;
    final line = _s.line(row.lineNum);
    final pick = line.savedPicks.where(row.isOf).firstOrNull;
    return row.quantity + (pick == null ? 0 : _s.freeOf((line: line, pick: pick)));
  }

  /// Changes one row, up or down; all other rows stay. 0 removes it.
  void setRowQty(int id, double qty) {
    final row = _s.row(id);
    if (row == null) return;
    if (qty <= 0) return removeRow(id);
    if (row.serial != null) return;
    _emit(_s.copyWith(rows: _replaced(row.copyWith(quantity: min(qty, maxOf(row)))), selectedRow: id));
  }

  void removeRow(int id) {
    final row = _s.row(id);
    if (row == null) return;
    _emit(_s.copyWith(
      rows: [for (final r in _s.rows) if (r.id != id) r],
      clearSelectedRow: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _s.line(row.lineNum).itemCode}),
    ));
  }

  /// Locks [loc] as the target of the next scans. Rows still waiting for a
  /// target in its warehouse get it; the others keep theirs.
  void setDestination(LocationRef loc) {
    bool waits(TransferRow r) => r.to == null && _s.targetWarehouse(r.lineNum) == loc.warehouseCode;
    final waiting = _s.rows.where(waits).length;
    _emit(_s.copyWith(
      rows: [for (final r in _s.rows) waits(r) ? r.copyWith(to: loc) : r],
      destination: loc,
      destinationLocked: true,
    ));
    waiting == 0
        ? _say(ScanTone.success, NoticeCode.targetSet, {'location': loc.label})
        : _say(ScanTone.success, NoticeCode.rowsTargetSet, {'location': loc.label, 'count': '$waiting'});
  }

  /// Unlocking releases the selected row too, so the next bin scanned does
  /// not move a row that already has its bin. There is nothing to lock while
  /// the header shows no bin.
  void toggleLock() {
    if (!_s.destinationLocked && !_s.destination.hasBin) {
      _say(ScanTone.warning, NoticeCode.scanTargetFirst);
      return;
    }
    _emit(_s.copyWith(destinationLocked: !_s.destinationLocked, clearSelectedRow: _s.destinationLocked));
  }

  /// "Remove all": discards every row.
  void clearAll() {
    _pallets.clear();
    _emit(_s.copyWith(
      rows: const [],
      clearSelectedRow: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
    ));
  }

  /// "Fill available": adds all that was picked and is not scanned yet, as far
  /// as its bin still holds it.
  void fillAll() {
    for (final p in _s.toScan) {
      _emit(_taking([p], _s.leftOf(p)).next);
    }
    _emit(_s.copyWith(clearSelectedRow: true));
  }

  List<ValidationIssue> validate() {
    final short = <String, double>{}, notPicked = <String, double>{};
    for (final r in _s.rows) {
      final line = _s.line(r.lineNum);
      for (final p in _s.problemsOf(r)) {
        switch (p) {
          case ScanProblem.notInBin:
            short[line.itemCode] = 0;
          case ScanProblem.binShort:
            short[line.itemCode] = _s.stockIn(line, r.fromBin, batch: r.batch, serial: r.serial);
          case ScanProblem.notPicked:
            notPicked[[line.itemCode, ?r.batch, ?r.serial].join(' · ')] = _s.pickedOf(r);
          case ScanProblem.overLine:
        }
      }
    }
    return DocumentValidators.pickedTransfer(
      _s.pickList,
      {for (final l in _s.pickList.lines) l.lineNum: _s.qtyOf(l.lineNum)},
      short: short,
      notPicked: notPicked,
      hasBin: _s.allHaveTargets,
    );
  }

  Future<PostingResult> post() async {
    // SAP may hold the last one after all: the same goods must not be moved
    // twice.
    if (_unanswered != null) {
      state = AsyncData(await _load());
      if (_s.gone.isNotEmpty || _s.unsure.isNotEmpty) throw const SapException(unansweredChanged);
      if (_s.rows.isEmpty) return _posted(alreadyIn(SapObject.stockTransfer));
    }
    final s = _s;
    final inputs = [
      for (final r in s.rows)
        PickedTransferInput(
          lineNum: r.lineNum,
          quantity: r.quantity,
          fromBin: r.fromBin,
          toBin: r.to!.binCode,
          batch: r.batch,
          serial: r.serial,
        ),
    ];
    try {
      return _posted(await ref.read(pickedTransferRepositoryProvider).postTransfer(
        absEntry,
        inputs,
        user: ref.read(currentUserNameProvider),
        // Kept on the device before it is sent: the app may be closed, or the
        // battery empty, before SAP answers.
        onSend: (open) {
          _unanswered = UnansweredPost(open: open, rows: s.rows);
          return _keep();
        },
      ));
    } on SapException catch (e) {
      // SAP answered that it did not save it.
      if (e.failure == null && _unanswered != null) {
        _unanswered = null;
        unawaited(_keep());
      }
      rethrow;
    }
  }

  PostingResult _posted(PostingResult result) {
    unawaited(_drafts.remove(_owner, absEntry));
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) ref.invalidateSelf();
    return result;
  }
}

final transferFromRequestProvider = AsyncNotifierProvider.autoDispose
    .family<TransferFromRequestController, TfrState, int>(TransferFromRequestController.new);

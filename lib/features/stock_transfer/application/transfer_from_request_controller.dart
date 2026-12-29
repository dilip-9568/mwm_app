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

final openTransferRequestsProvider = FutureProvider.autoDispose<List<TransferRequest>>((ref) async {
  ref.watch(dataRevisionProvider);
  final all = await ref.watch(transferRequestRepositoryProvider).requests();
  return all.where((r) => r.status != RequestStatus.closed).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));
});

/// One scan (or one typed or filled quantity) of a request line, its own row
/// as in the old app: its batch or serial, the bin it is taken from and the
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
    this.assumedBin = false,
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
        step = (j['step'] as num).toDouble(),
        assumedBin = j['assumed'] as bool;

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
        'assumed': assumedBin,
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

  /// The target bin the header showed at the scan. Null while none was
  /// scanned yet: the next one fills every row waiting for it.
  final LocationRef? to;
  final String? batch;
  final String? serial;

  /// What +/− steps by: the scanned label's quantity, else 1.
  final double step;

  /// [fromBin] was taken from SAP's stock, not scanned or chosen: a source
  /// bin scanned right after this row is where it really came from.
  final bool assumedBin;

  TransferRow copyWith({double? quantity, String? fromBin, LocationRef? to, bool? assumedBin}) => TransferRow(
        id: id,
        lineNum: lineNum,
        quantity: quantity ?? this.quantity,
        fromBin: fromBin ?? this.fromBin,
        to: to ?? this.to,
        batch: batch,
        serial: serial,
        step: step,
        assumedBin: assumedBin ?? this.assumedBin,
      );

  @override
  TransferRow? without(TransferRow sent) {
    final left = quantity - sent.quantity;
    return left < 1e-6 ? null : copyWith(quantity: left);
  }
}

/// The signed-in user's transfer requests with scans not posted yet.
final transferDraftsProvider = NotifierProvider<DocDrafts<TransferRow>, Map<int, DocDraft<TransferRow>>>(
    () => DocDrafts('transfer_draft.v1', TransferRow.fromJson));

@immutable
class TfrState {
  const TfrState({
    required this.request,
    required this.items,
    this.rows = const [],
    required this.stock,
    required this.sourceBins,
    this.chosenBins = const {},
    required this.destination,
    this.destinationLocked = false,
    this.selected,
    this.selectedRow,
    this.notice,
    this.gone = const [],
    this.unsure = const {},
  });

  final TransferRequest request;
  final Map<String, Item> items;

  /// What is being transferred now, oldest scan first.
  final List<TransferRow> rows;

  /// Stock per item in the request's source warehouse.
  final Map<String, List<StockRecord>> stock;

  /// Bin the next scans of each line are taken from; [chosenBin] when shown.
  final Map<int, String> sourceBins;

  /// Lines whose source bin was scanned or chosen: their items come from it
  /// only. Otherwise a batch is looked for in every bin.
  final Set<int> chosenBins;

  /// The source bin scanned or chosen for [lineNum]; null while the app
  /// still finds one itself, so only the warehouse is shown.
  String? chosenBin(int? lineNum) => chosenBins.contains(lineNum) ? sourceBins[lineNum] : null;

  /// Target bin of the next scans, shown in the header.
  final LocationRef destination;
  final bool destinationLocked;
  final int? selected;

  /// Row last scanned or tapped; target of "Remove selected row".
  final int? selectedRow;
  final ScanNotice? notice;

  /// Scans of a paused transfer whose line is not on the request any more,
  /// with their item: they can't be posted, and are dropped once the user has
  /// seen them.
  final List<({String itemCode, TransferRow row})> gone;

  /// Rows of which only the user can tell whether SAP holds them already
  /// ([UnansweredPost.isIn]).
  final Set<int> unsure;

  List<TransferRequestLine> get openLines => request.lines.where((l) => l.openQty > 0).toList();

  /// Lines listed on the scan screen: open, and not yet scanned in full.
  List<TransferRequestLine> get toScanLines => [for (final l in request.lines) if (openOf(l) > 0) l];

  TransferRequestLine line(int lineNum) => request.lines.firstWhere((l) => l.lineNum == lineNum);
  Iterable<TransferRow> rowsOf(int lineNum) => rows.where((r) => r.lineNum == lineNum);
  TransferRow? row(int? id) => rows.where((r) => r.id == id).firstOrNull;

  double qtyOf(int lineNum) => rowsOf(lineNum).fold(0, (s, r) => s + r.quantity);

  /// What [line] can still take.
  double openOf(TransferRequestLine line) {
    final open = line.openQty - qtyOf(line.lineNum);
    return open > 1e-9 ? open : 0;
  }

  /// How much too much is on [line], when SAP has less open than was scanned.
  double overOf(TransferRequestLine line) {
    final over = qtyOf(line.lineNum) - line.openQty;
    return over > 1e-9 ? over : 0;
  }

  /// Why [row] can't be posted as it is, by the stock last looked up here;
  /// empty when nothing is known.
  List<ScanProblem> problemsOf(TransferRow row) {
    final line = this.line(row.lineNum);
    final held = row.serial == null
        ? stockIn(line.itemCode, row.fromBin, batch: row.batch)
        : (stock[line.itemCode] ?? const <StockRecord>[])
            .where((r) => r.serial == row.serial && r.binCode == row.fromBin)
            .fold(0.0, (s, r) => s + r.quantity);
    return [
      if (held <= 1e-9)
        ScanProblem.notInBin
      else if (row.serial == null && takenFrom(line.itemCode, row.fromBin, batch: row.batch) > held + 1e-9)
        ScanProblem.binShort,
      if (overOf(line) > 0) ScanProblem.overLine,
    ];
  }

  double get totalNow => rows.fold(0, (s, r) => s + r.quantity);
  int get activeLines => {for (final r in rows) r.lineNum}.length;

  /// Stock of [itemCode] in [bin] (of [batch] only, when given).
  double stockIn(String itemCode, String bin, {String? batch}) => (stock[itemCode] ?? const <StockRecord>[])
      .where((r) => r.binCode == bin && (batch == null || r.batch == batch))
      .fold(0, (s, r) => s + r.quantity);

  /// Stock of [itemCode] in the whole source warehouse.
  double stockOf(String itemCode) =>
      (stock[itemCode] ?? const <StockRecord>[]).fold(0, (s, r) => s + r.quantity);

  /// What the rows here take of [itemCode] (of [batch], when given) in [bin].
  double takenFrom(String itemCode, String bin, {String? batch}) => rows
      .where((r) => r.fromBin == bin && (batch == null || r.batch == batch) && line(r.lineNum).itemCode == itemCode)
      .fold(0, (s, r) => s + r.quantity);

  /// [stockIn] less what the rows here already take.
  double freeIn(String itemCode, String bin, {String? batch}) {
    final free = stockIn(itemCode, bin, batch: batch) - takenFrom(itemCode, bin, batch: batch);
    return free > 1e-9 ? free : 0;
  }

  /// Every row knows its target bin.
  bool get allHaveTargets => rows.every((r) => r.to != null);

  /// The bins this transfer goes to, for display.
  String get destinationLabel {
    final used = {for (final r in rows) ?r.to?.label};
    return used.isEmpty ? destination.label : used.join(', ');
  }

  TfrState copyWith({
    List<TransferRow>? rows,
    Map<String, List<StockRecord>>? stock,
    Map<int, String>? sourceBins,
    Set<int>? chosenBins,
    LocationRef? destination,
    bool? destinationLocked,
    int? selected,
    int? selectedRow,
    bool clearSelectedRow = false,
    ScanNotice? notice,
    List<({String itemCode, TransferRow row})>? gone,
    Set<int>? unsure,
  }) =>
      TfrState(
        request: request,
        items: items,
        rows: rows ?? this.rows,
        stock: stock ?? this.stock,
        sourceBins: sourceBins ?? this.sourceBins,
        chosenBins: chosenBins ?? this.chosenBins,
        destination: destination ?? this.destination,
        destinationLocked: destinationLocked ?? this.destinationLocked,
        selected: selected ?? this.selected,
        selectedRow: clearSelectedRow ? null : (selectedRow ?? this.selectedRow),
        notice: notice ?? this.notice,
        gone: gone ?? this.gone,
        unsure: unsure ?? this.unsure,
      );

  /// What a [DocDraft] keeps of this.
  Object get _kept => (rows, sourceBins, chosenBins, destination, destinationLocked, selected, selectedRow);
}

class TransferFromRequestController extends AsyncNotifier<TfrState> {
  TransferFromRequestController(this.docEntry);
  final int docEntry;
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

  /// The request as SAP holds it now, with the scans kept of it.
  Future<TfrState> _load() async {
    final draft = ref.read(transferDraftsProvider)[docEntry];
    final scanned = {for (final r in draft?.rows ?? const <TransferRow>[]) r.lineNum};
    final repo = ref.read(inventoryRepositoryProvider);
    final req = await ref.read(transferRequestRepositoryProvider).request(docEntry);
    final items = await repo.items(req.lines.map((l) => l.itemCode));
    final stock = <String, List<StockRecord>>{};
    final bins = <int, String>{};
    for (final line in req.lines.where((l) => l.openQty > 0 || scanned.contains(l.lineNum))) {
      final rows = stock[line.itemCode] ??= await _stockOf(line.itemCode, req.fromWarehouse);
      final byBin = <String, double>{};
      for (final r in rows) {
        byBin[r.binCode] = (byBin[r.binCode] ?? 0) + r.quantity;
      }
      if (byBin.isEmpty) continue;
      bins[line.lineNum] = byBin.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    }
    final s = TfrState(
      request: req,
      items: items,
      stock: stock,
      sourceBins: bins,
      destination: LocationRef(req.toWarehouse),
      // No line is selected until the user taps one or scans an item.
      selected: null,
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
    if (draft != null) return _resume(draft, s);
    _unanswered = null;
    _pallets.clear();
    return s;
  }

  /// Goes on with a paused transfer, checked against what SAP holds now.
  Future<TfrState> _resume(DocDraft<TransferRow> draft, TfrState s) async {
    final req = s.request;
    final r = draft.resume(
      open: {for (final l in req.lines) l.lineNum: l.openQty},
      still: (row, item) =>
          req.lines.any((l) => l.lineNum == row.lineNum && l.itemCode == item) &&
          (row.to == null || row.to!.warehouseCode == req.toWarehouse),
    );
    _unanswered = r.unanswered;
    _seq = draft.rows.fold(_seq, (m, row) => max(m, row.id));
    _pallets.clear();
    var next = s.copyWith(gone: r.gone, unsure: r.unsure);
    if (r.rows.isNotEmpty) {
      final lines = {for (final l in req.lines) l.lineNum};
      final chosen = {
        for (final MapEntry(:key, value: bin) in draft.bins.entries)
          if (lines.contains(int.parse(key))) int.parse(key): bin,
      };
      final sameTarget = draft.destination.warehouseCode == req.toWarehouse;
      next = next.copyWith(
        rows: r.rows,
        sourceBins: {...s.sourceBins, ...chosen},
        chosenBins: {...chosen.keys},
        destination: sameTarget ? draft.destination : null,
        destinationLocked: sameTarget && draft.destinationLocked,
        selected: lines.contains(draft.selected) ? draft.selected : null,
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
    if (s.rows.isEmpty) return _drafts.remove(_owner, docEntry);
    return _drafts.put(
      _owner,
      DocDraft(
        docEntry: docEntry,
        docNum: s.request.docNum,
        title: '${s.request.fromWarehouse} → ${s.request.toWarehouse}',
        changedAt: changedAt,
        rows: s.rows,
        items: {for (final r in s.rows) r.lineNum: s.line(r.lineNum).itemCode},
        destination: s.destination,
        destinationLocked: s.destinationLocked,
        bins: {for (final n in s.chosenBins) '$n': ?s.sourceBins[n]},
        selected: s.selected,
        selectedRow: s.selectedRow,
        pallets: {..._pallets},
        unanswered: _unanswered,
      ),
    );
  }

  Future<List<StockRecord>> _stockOf(String itemCode, String whs) async => [
        for (final r in await ref.read(inventoryRepositoryProvider).stockForItem(itemCode))
          if (r.warehouseCode == whs && r.quantity > 0) r,
      ];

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
    final req = _s.request;
    switch (res.target) {
      case ScanTarget.bin:
        final bin = res.bin!;
        if (bin.warehouseCode == req.toWarehouse) {
          final loc = LocationRef(bin.warehouseCode, bin.code);
          if (_s.destinationLocked && _s.destination == loc) {
            // Scanning the locked bin again releases it, as on the legacy terminal.
            _emit(_s.copyWith(destinationLocked: false, clearSelectedRow: true));
            return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': loc.label});
          }
          // Legacy rule: with no bin locked, a bin is for the selected row
          // (which is then released), unless rows still wait for theirs.
          final row = _s.destinationLocked || !_s.allHaveTargets ? null : _s.row(_s.selectedRow);
          if (row != null) {
            _emit(_s.copyWith(rows: _replaced(row.copyWith(to: loc)), clearSelectedRow: true));
            return _say(ScanTone.success, NoticeCode.rowLocationSet,
                {'item': _s.line(row.lineNum).itemCode, 'location': loc.label});
          }
          // Any other bin replaces the locked one and is locked in its place.
          setDestination(loc);
          return ScanTone.success;
        }
        if (bin.warehouseCode == req.fromWarehouse && _s.selected != null) {
          return setSourceBin(_s.selected!, bin.code);
        }
        return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': req.toWarehouse});
      case ScanTarget.item:
      case ScanTarget.serial:
        return _scanItem(res);
      case ScanTarget.pallet:
        return _scanPallet(res);
      case ScanTarget.warehouse:
        return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': res.code});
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
    final lines = _s.openLines.where((l) => l.itemCode == item.code).toList();
    if (lines.isEmpty) return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': item.code});
    final line = lines.firstWhere((l) => _s.openOf(l) > 0, orElse: () => lines.first);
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
    final qty = item.isSerial ? 1.0 : (res.quantity ?? 1);
    if (qty > _s.openOf(line) + 1e-9) {
      return _say(ScanTone.error, NoticeCode.exceedsOpen, {'item': item.code, 'open': Fmt.qty(line.openQty)});
    }
    final String bin;
    if (serial != null) {
      final at = _s.stock[item.code]?.where((r) => r.serial == serial).firstOrNull?.binCode;
      final chosen = _s.chosenBins.contains(line.lineNum) ? _s.sourceBins[line.lineNum] : null;
      if (at == null || (chosen != null && at != chosen)) {
        return _say(ScanTone.error, NoticeCode.serialNotInSource,
            {'serial': serial, 'location': chosen ?? _s.request.fromWarehouse});
      }
      bin = at;
    } else {
      final found = _binHolding(line, qty, batch);
      if (found == null) return ScanTone.error;
      bin = found;
    }
    _addRow(line, qty, bin,
        batch: batch,
        serial: serial,
        step: res.packQuantity,
        assumedBin: serial == null && !_s.chosenBins.contains(line.lineNum));
    if (_s.openOf(line) <= 0) return _say(ScanTone.success, NoticeCode.lineComplete, {'item': item.code});
    return _say(
        ScanTone.success, NoticeCode.qtyIncreased, {'item': item.code, 'qty': Fmt.qty(_s.qtyOf(line.lineNum))});
  }

  /// The bin [qty] of [line]'s item (in [batch]) is taken from: the line's
  /// source bin, or, when that one was not scanned or chosen and holds too
  /// little, the bin holding most. Says why and returns null when there is
  /// not enough.
  String? _binHolding(TransferRequestLine line, double qty, String? batch) {
    final code = line.itemCode;
    double free(String bin) => _s.freeIn(code, bin, batch: batch);
    final current = _s.sourceBins[line.lineNum];
    if (current != null && free(current) + 1e-9 >= qty) return current;
    final chosen = current != null && _s.chosenBins.contains(line.lineNum);
    final bins = chosen ? {current} : {for (final r in _s.stock[code] ?? const <StockRecord>[]) r.binCode};
    final best = bins.isEmpty ? null : bins.reduce((a, b) => free(a) >= free(b) ? a : b);
    final most = best == null ? 0.0 : free(best);
    if (most > 0 && most + 1e-9 >= qty) return best;
    if (most <= 0) {
      _say(ScanTone.error, NoticeCode.notInStock, {
        'item': batch == null ? code : '$code · $batch',
        'location': chosen ? current : _s.request.fromWarehouse,
      });
    } else {
      _say(ScanTone.error, NoticeCode.insufficientStock, {'item': code, 'available': Fmt.qty(most)});
    }
    return null;
  }

  void _addRow(TransferRequestLine line, double qty, String bin,
      {String? batch, String? serial, double? step, bool assumedBin = false}) {
    final row = TransferRow(
      id: ++_seq,
      lineNum: line.lineNum,
      quantity: qty,
      fromBin: bin,
      to: _s.destination.hasBin ? _s.destination : null,
      batch: batch,
      serial: serial,
      step: step ?? 1,
      assumedBin: assumedBin,
    );
    _emit(_s.copyWith(rows: [..._s.rows, row], selected: line.lineNum, selectedRow: row.id));
  }

  void select(int lineNum) => _emit(_s.copyWith(selected: lineNum, clearSelectedRow: true));

  /// Selects a scanned row, for "Remove selected row" and a bin scanned for it.
  void selectRow(int id) => _emit(_s.copyWith(selected: _s.row(id)?.lineNum, selectedRow: id));

  /// Every row of a batch- or serial-managed item names its batch or serial,
  /// so it is scanned (or filled from stock), not typed.
  bool needsScan(int lineNum) {
    final item = _s.items[_s.line(lineNum).itemCode];
    return item != null && (item.isBatch || item.isSerial);
  }

  void sayScanRequired(int lineNum) {
    final code = _s.line(lineNum).itemCode;
    final serial = _s.items[code]?.isSerial ?? false;
    _say(ScanTone.warning, serial ? NoticeCode.serialRequired : NoticeCode.batchRequired, {'item': code});
  }

  /// The most that can still be typed on [lineNum]: what it can take, and
  /// what its source bin holds.
  double maxEntry(int lineNum) {
    final line = _s.line(lineNum);
    final bin = _s.sourceBins[lineNum];
    return bin == null ? 0 : min(_s.openOf(line), _s.freeIn(line.itemCode, bin));
  }

  /// A quantity typed on a line is a row of its own, like a scan.
  void addEntered(int lineNum, double qty) {
    if (needsScan(lineNum)) return;
    final add = min(qty, maxEntry(lineNum));
    if (add <= 0) return;
    _addRow(_s.line(lineNum), add, _s.sourceBins[lineNum]!, assumedBin: !_s.chosenBins.contains(lineNum));
  }

  /// The most a row may be set to: what it has plus what its line can still
  /// take and its bin still holds. A serial stays 1.
  double maxOf(TransferRow row) {
    if (row.serial != null) return 1;
    final line = _s.line(row.lineNum);
    return row.quantity + min(_s.openOf(line), _s.freeIn(line.itemCode, row.fromBin, batch: row.batch));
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

  /// Removes every row of the line.
  void clearLine(int lineNum) => _emit(_s.copyWith(
        rows: [for (final r in _s.rows) if (r.lineNum != lineNum) r],
        clearSelectedRow: true,
        notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _s.line(lineNum).itemCode}),
      ));

  /// Makes [bin] the source of the line's next scans. The row just scanned
  /// moves there too when its bin was only assumed and [bin] holds it.
  Future<ScanTone> setSourceBin(int lineNum, String bin) async {
    final line = _s.line(lineNum);
    final fresh = await _stockOf(line.itemCode, _s.request.fromWarehouse);
    if (!ref.mounted) return ScanTone.error;
    _emit(_s.copyWith(
      stock: {..._s.stock, line.itemCode: fresh},
      sourceBins: {..._s.sourceBins, lineNum: bin},
      chosenBins: {..._s.chosenBins, lineNum},
      selected: lineNum,
    ));
    final row = _s.row(_s.selectedRow);
    if (row != null &&
        row.lineNum == lineNum &&
        row.assumedBin &&
        (row.fromBin == bin || _s.freeIn(line.itemCode, bin, batch: row.batch) + 1e-9 >= row.quantity)) {
      _emit(_s.copyWith(rows: _replaced(row.copyWith(fromBin: bin, assumedBin: false))));
      return _say(ScanTone.success, NoticeCode.rowLocationSet, {'item': line.itemCode, 'location': bin});
    }
    return _say(ScanTone.success, NoticeCode.sourceSet, {'location': bin});
  }

  /// Locks [loc] as the target of the next scans. Rows still waiting for a
  /// target get it; the others keep theirs.
  void setDestination(LocationRef loc) {
    final waiting = _s.rows.where((r) => r.to == null).length;
    _emit(_s.copyWith(
      rows: [for (final r in _s.rows) r.to == null ? r.copyWith(to: loc) : r],
      destination: loc,
      destinationLocked: true,
    ));
    waiting == 0
        ? _say(ScanTone.success, NoticeCode.targetSet, {'location': loc.label})
        : _say(ScanTone.success, NoticeCode.rowsTargetSet, {'location': loc.label, 'count': '$waiting'});
  }

  /// Unlocking releases the selected row too, so the next bin scanned does
  /// not move a row that already has its bin.
  void toggleLock() => _emit(_s.copyWith(
        destinationLocked: !_s.destinationLocked,
        clearSelectedRow: _s.destinationLocked,
      ));

  /// "Remove all": discards every row.
  void clearAll() {
    _pallets.clear();
    _emit(_s.copyWith(
      rows: const [],
      clearSelectedRow: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
    ));
  }

  /// "Fill available": adds what each line still needs from its source bin,
  /// as far as the bin holds it, with the batches expiring first or the
  /// serials found there.
  void fillAll() {
    for (final line in _s.toScanLines) {
      final bin = _s.sourceBins[line.lineNum];
      final item = _s.items[line.itemCode];
      if (bin == null) continue;
      if (item == null || (!item.isBatch && !item.isSerial)) {
        addEntered(line.lineNum, _s.openOf(line));
        continue;
      }
      final stock = [
        for (final r in _s.stock[line.itemCode] ?? const <StockRecord>[])
          if (r.binCode == bin) r,
      ]..sort((a, b) => (a.expiry ?? DateTime(2100)).compareTo(b.expiry ?? DateTime(2100)));
      for (final r in stock) {
        final open = _s.openOf(line);
        if (open <= 0) break;
        if (item.isSerial) {
          if (r.serial == null || open < 1 || _s.rows.any((x) => x.serial == r.serial)) continue;
          _addRow(line, 1, bin, serial: r.serial);
        } else if (r.batch != null) {
          final take = min(open, _s.freeIn(line.itemCode, bin, batch: r.batch));
          if (take > 0) _addRow(line, take, bin, batch: r.batch);
        }
      }
    }
    _emit(_s.copyWith(clearSelectedRow: true));
  }

  List<ValidationIssue> validate() => DocumentValidators.transferFromRequest(
        _s.request,
        {for (final l in _s.request.lines) l.lineNum: _s.qtyOf(l.lineNum)},
        // Stock taken twice: rows of one item, bin and batch count together.
        {
          for (final r in _s.rows)
            for (final p in _s.problemsOf(r))
              if (p != ScanProblem.overLine)
                _s.line(r.lineNum).itemCode: p == ScanProblem.notInBin
                    ? 0
                    : _s.stockIn(_s.line(r.lineNum).itemCode, r.fromBin, batch: r.batch),
        },
        hasBin: _s.allHaveTargets,
      );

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
        RequestTransferInput(
          lineNum: r.lineNum,
          quantity: r.quantity,
          fromBin: r.fromBin,
          toBin: r.to!.binCode,
          batch: r.batch,
          serial: r.serial,
        ),
    ];
    try {
      return _posted(await ref.read(transferRequestRepositoryProvider).transferFromRequest(
        docEntry,
        s.destination.binCode ?? '',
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
    unawaited(_drafts.remove(_owner, docEntry));
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) ref.invalidateSelf();
    return result;
  }
}

final transferFromRequestProvider = AsyncNotifierProvider.autoDispose
    .family<TransferFromRequestController, TfrState, int>(TransferFromRequestController.new);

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
import '../../../shared/transaction/split_scan.dart';
import '../../../shared/validation/validators.dart';

final openPurchaseOrdersProvider = FutureProvider.autoDispose<List<PurchaseOrder>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(purchaseOrderRepositoryProvider).openOrders();
});

/// One scan (or one typed receipt) of a PO line, its own row as in the old
/// app: changing or removing it never touches another scan, and one line can
/// be received in several batches and into several bins. A scan that is more
/// than its line has open is a row on each line it fills ([scan]).
@immutable
class ReceiptRow implements DocRow<ReceiptRow> {
  const ReceiptRow({required this.id, int? scan, required this.lineNum, required this.draft, this.to})
      : scan = scan ?? id;

  /// A row kept on the device ([toJson]).
  ReceiptRow.fromJson(Map<String, Object?> j)
      : id = j['id'] as int,
        scan = j['scan'] as int? ?? j['id'] as int,
        lineNum = j['line'] as int,
        draft = ReceiptLineDraft(
          quantity: (j['qty'] as num).toDouble(),
          batch: j['batch'] as String?,
          serials: (j['serials'] as List).cast<String>(),
          expiry: switch (j['expiry']) { final String d => DateTime.parse(d), _ => null },
          step: (j['step'] as num).toDouble(),
        ),
        to = locationFromJson(j['to']);

  @override
  Map<String, Object?> toJson() => {
        'id': id,
        'scan': scan,
        'line': lineNum,
        'qty': draft.quantity,
        'batch': draft.batch,
        'serials': draft.serials,
        'expiry': draft.expiry?.toIso8601String(),
        'step': draft.step,
        'to': locationToJson(to),
      };

  @override
  final int id;

  /// The first row of the scan this is a part of. One scan is one container,
  /// so all its rows go into the same bin.
  final int scan;
  @override
  final int lineNum;
  final ReceiptLineDraft draft;
  @override
  double get quantity => draft.quantity;
  @override
  String get place => [?to?.label, ?draft.batch, ...draft.serials].join(' · ');

  /// The bin the header showed at the scan; another bin scanned later is for
  /// the next scans. Null while the line's warehouse had no bin yet: the next
  /// bin set there fills it.
  final LocationRef? to;

  ReceiptRow copyWith({ReceiptLineDraft? draft, LocationRef? to}) =>
      ReceiptRow(id: id, scan: scan, lineNum: lineNum, draft: draft ?? this.draft, to: to ?? this.to);

  @override
  ReceiptRow? without(ReceiptRow sent) {
    final serials = [for (final s in draft.serials) if (!sent.draft.serials.contains(s)) s];
    final left = draft.serials.isEmpty ? quantity - sent.quantity : serials.length.toDouble();
    return left < 1e-6 ? null : copyWith(draft: draft.copyWith(quantity: left, serials: serials));
  }
}

/// The signed-in user's purchase orders with scans not posted yet.
final receiptDraftsProvider = NotifierProvider<DocDrafts<ReceiptRow>, Map<int, DocDraft<ReceiptRow>>>(
    () => DocDrafts('receipt_draft.v1', ReceiptRow.fromJson));

@immutable
class GrpoState {
  const GrpoState({
    required this.po,
    required this.items,
    this.rows = const [],
    required this.destination,
    this.destinations = const {},
    this.chosen = const {},
    this.destinationLocked = false,
    this.selected,
    this.selectedRow,
    this.notice,
    this.scannedCodes = const {},
    this.gone = const [],
    this.unsure = const {},
  });

  final PurchaseOrder po;
  final Map<String, Item> items;

  /// What is being received now, oldest scan first.
  final List<ReceiptRow> rows;

  /// Bin shown in the header: the one the last scan or selected line uses.
  final LocationRef destination;

  /// Receiving bin per warehouse. A PO may have lines in several warehouses
  /// (MGS and FGS), as in the old app: each line is received into the bin of
  /// its own warehouse, and a scanned bin becomes its warehouse's bin.
  final Map<String, LocationRef> destinations;

  /// Warehouses whose bin was scanned or chosen here. The others still
  /// receive into their default bin, which is not shown before a scan.
  final Set<String> chosen;

  /// Set by scanning (or choosing) a bin, as in the old app. While it is off,
  /// a scanned bin goes to the selected row only.
  final bool destinationLocked;
  final int? selected;

  /// Row last scanned or tapped; target of "Remove selected row".
  final int? selectedRow;
  final ScanNotice? notice;
  final Set<String> scannedCodes;

  /// Scans of a paused receipt whose line is not on the order any more, with
  /// their item: they can't be posted, and are dropped once the user has seen
  /// them.
  final List<({String itemCode, ReceiptRow row})> gone;

  /// Rows of which only the user can tell whether SAP holds them already
  /// ([UnansweredPost.isIn]).
  final Set<int> unsure;

  Iterable<ReceiptRow> rowsOf(int lineNum) => rows.where((r) => r.lineNum == lineNum);
  ReceiptRow? row(int? id) => rows.where((r) => r.id == id).firstOrNull;

  /// Quantity of [lineNum] being received now, over all its rows.
  double quantityOf(int lineNum) => rowsOf(lineNum).fold(0, (s, r) => s + r.draft.quantity);

  /// What [line] can still take.
  double openOf(PoLine line) {
    final open = line.openQty - quantityOf(line.lineNum);
    return open > 1e-9 ? open : 0;
  }

  /// How much too much is on [line], when SAP has less open than was scanned.
  double overOf(PoLine line) {
    final over = quantityOf(line.lineNum) - line.openQty;
    return over > 1e-9 ? over : 0;
  }

  /// Why [row] can't be posted as it is; empty when nothing is known.
  List<ScanProblem> problemsOf(ReceiptRow row) => [if (overOf(line(row.lineNum)) > 0) ScanProblem.overLine];

  /// Lines listed on the scan screen: open, and not yet scanned in full.
  List<PoLine> get toScanLines =>
      [for (final l in po.lines) if (openOf(l) > 0) l];

  PoLine line(int lineNum) => po.lines.firstWhere((l) => l.lineNum == lineNum);

  /// Bin the next scan of [line] is received into.
  LocationRef destinationFor(PoLine line) => destinations[po.warehouseOf(line)] ?? destination;

  /// [loc] as shown before anything is scanned into it: as in the old app
  /// only the warehouse, until a bin of it is scanned or chosen.
  LocationRef shown(LocationRef loc) =>
      chosen.contains(loc.warehouseCode) ? loc : LocationRef(loc.warehouseCode);

  /// Bin [row] is received into.
  LocationRef destinationOf(ReceiptRow row) => row.to ?? destinationFor(line(row.lineNum));

  /// Lines being received now (quantity > 0).
  Iterable<PoLine> get activePoLines => po.lines.where((l) => quantityOf(l.lineNum) > 0);

  /// The bins this receipt goes to, for display ("MGS-REC, FGS-90-9-9").
  String get destinationLabel {
    final used = {for (final r in rows) destinationOf(r).label};
    return used.isEmpty ? destination.label : used.join(', ');
  }

  /// Every row has a bin where its warehouse needs one.
  bool get allHaveBins => rows.every((r) => destinationOf(r).hasBin);
  double get totalNow => rows.fold(0, (s, r) => s + r.draft.quantity);
  int get activeLines => activePoLines.length;
  int get serialCount => rows.fold(0, (s, r) => s + r.draft.serials.length);

  GrpoState copyWith({
    List<ReceiptRow>? rows,
    LocationRef? destination,
    Map<String, LocationRef>? destinations,
    Set<String>? chosen,
    bool? destinationLocked,
    int? selected,
    int? selectedRow,
    bool clearSelectedRow = false,
    ScanNotice? notice,
    Set<String>? scannedCodes,
    List<({String itemCode, ReceiptRow row})>? gone,
    Set<int>? unsure,
  }) =>
      GrpoState(
        po: po,
        items: items,
        rows: rows ?? this.rows,
        destination: destination ?? this.destination,
        destinations: destinations ?? this.destinations,
        chosen: chosen ?? this.chosen,
        destinationLocked: destinationLocked ?? this.destinationLocked,
        selected: selected ?? this.selected,
        selectedRow: clearSelectedRow ? null : (selectedRow ?? this.selectedRow),
        notice: notice ?? this.notice,
        scannedCodes: scannedCodes ?? this.scannedCodes,
        gone: gone ?? this.gone,
        unsure: unsure ?? this.unsure,
      );

  /// What a [DocDraft] keeps of this.
  Object get _kept =>
      (rows, destination, destinations, chosen, destinationLocked, selected, selectedRow, scannedCodes);
}

class GrpoController extends AsyncNotifier<GrpoState> {
  GrpoController(this.docEntry);
  final int docEntry;
  int _seq = 0;

  /// The last posting, when SAP never answered it.
  UnansweredPost<ReceiptRow>? _unanswered;

  /// Where the scans are kept on the device, and for whom.
  late DocDrafts<ReceiptRow> _drafts;
  late String _owner;

  @override
  Future<GrpoState> build() {
    _drafts = ref.read(receiptDraftsProvider.notifier);
    _owner = ref.read(scanDraftOwnerProvider);
    return _load();
  }

  /// The order as SAP holds it now, with the scans kept of it.
  Future<GrpoState> _load() async {
    final draft = ref.read(receiptDraftsProvider)[docEntry];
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
    final s = GrpoState(
      po: po,
      items: items,
      destination: destinations[po.warehouseCode]!,
      destinations: destinations,
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
    if (draft != null) return _resume(draft, s);
    _unanswered = null;
    return s;
  }

  /// Goes on with a paused receipt, checked against what SAP holds now.
  Future<GrpoState> _resume(DocDraft<ReceiptRow> draft, GrpoState s) async {
    final r = draft.resume(
      open: {for (final l in s.po.lines) l.lineNum: l.openQty},
      still: (row, item) => s.po.lines.any((l) =>
          l.lineNum == row.lineNum &&
          l.itemCode == item &&
          (row.to == null || row.to!.warehouseCode == s.po.warehouseOf(l))),
    );
    _unanswered = r.unanswered;
    _seq = draft.rows.fold(_seq, (m, row) => max(m, row.id));
    var next = s.copyWith(gone: r.gone, unsure: r.unsure);
    if (r.rows.isNotEmpty) {
      final chosen = {
        for (final MapEntry(key: whs, value: bin) in draft.bins.entries)
          if (s.destinations.containsKey(whs)) whs: LocationRef(whs, bin),
      };
      final destinations = {...s.destinations, ...chosen};
      final destination = destinations[draft.destination.warehouseCode];
      next = next.copyWith(
        rows: r.rows,
        destination: destination,
        destinations: destinations,
        chosen: {...chosen.keys},
        destinationLocked: draft.destinationLocked && destination != null,
        selected: s.po.lines.any((l) => l.lineNum == draft.selected) ? draft.selected : null,
        selectedRow: r.rows.any((row) => row.id == draft.selectedRow) ? draft.selectedRow : null,
        scannedCodes: draft.pallets,
      );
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

  /// The user has seen the scans that no longer fit ([GrpoState.gone]).
  void dropGone() {
    _emit(_s.copyWith(gone: const []));
    unawaited(_keep());
  }

  /// The user's answer about [GrpoState.unsure]: SAP holds these rows and they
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

  Future<void> _store(GrpoState s, DateTime changedAt) {
    if (s.rows.isEmpty) return _drafts.remove(_owner, docEntry);
    return _drafts.put(
      _owner,
      DocDraft(
        docEntry: docEntry,
        docNum: s.po.docNum,
        title: s.po.vendor.name,
        changedAt: changedAt,
        rows: s.rows,
        items: {for (final r in s.rows) r.lineNum: s.line(r.lineNum).itemCode},
        destination: s.destination,
        destinationLocked: s.destinationLocked,
        bins: {for (final w in s.chosen) w: ?s.destinations[w]?.binCode},
        selected: s.selected,
        selectedRow: s.selectedRow,
        pallets: s.scannedCodes,
        unanswered: _unanswered,
      ),
    );
  }

  GrpoState get _s => state.requireValue;
  void _emit(GrpoState s) {
    final before = _s._kept;
    state = AsyncData(s);
    if (before != s._kept) unawaited(_keep());
  }

  ScanTone _say(ScanTone tone, NoticeCode code, [Map<String, String> args = const {}]) {
    _emit(_s.copyWith(notice: ScanNotice(tone, code, args)));
    return tone;
  }

  /// Adds [d] as a row of its own on [lineNum], in the line's current bin.
  void addRow(int lineNum, ReceiptLineDraft d) => _addScan([(_s.line(lineNum), d)]);

  /// Adds one scan: a row on each line it is for, in the line's current bin.
  void _addScan(List<(PoLine, ReceiptLineDraft)> parts) {
    final scan = _seq + 1;
    final rows = <ReceiptRow>[];
    for (final (line, d) in parts) {
      if (d.quantity <= 0) continue;
      final to = _s.destinationFor(line);
      rows.add(ReceiptRow(id: ++_seq, scan: scan, lineNum: line.lineNum, draft: d, to: to.hasBin ? to : null));
    }
    if (rows.isEmpty) return;
    _emit(_s.copyWith(rows: [..._s.rows, ...rows], selected: rows.last.lineNum, selectedRow: rows.last.id));
  }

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
          _emit(s.copyWith(destinationLocked: false, clearSelectedRow: true));
          return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': bin.label});
        }
        // Legacy rule: with no bin locked and a scanned row selected (the last
        // scan, or one tapped), the bin is for that row, which is then
        // released so that the next bin is locked in the header.
        final row = s.destinationLocked ? null : s.row(s.selectedRow);
        if (row != null && s.po.warehouseOf(s.line(row.lineNum)) == bin.warehouseCode) {
          _emit(s.copyWith(
            rows: [for (final r in s.rows) r.scan == row.scan ? r.copyWith(to: bin) : r],
            clearSelectedRow: true,
          ));
          return _say(ScanTone.success, NoticeCode.rowLocationSet,
              {'item': _itemCode(row.lineNum), 'location': bin.label});
        }
        // Any other bin replaces the locked one and is locked in its place.
        _lockBin(bin);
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

  /// The PO lines a scan of [qty] of [itemCode] is received on
  /// ([splitOverLines]); none when it is more than they have [open]. Its lines
  /// may be in several warehouses, and one container goes into one of them:
  /// the first that has enough open.
  ({List<(PoLine, double)> parts, double open}) _linesFor(String itemCode, double qty) {
    final byWarehouse = <String, List<PoLine>>{};
    for (final l in _s.po.lines) {
      if (l.itemCode == itemCode) byWarehouse.putIfAbsent(_s.po.warehouseOf(l), () => []).add(l);
    }
    var most = 0.0;
    for (final lines in byWarehouse.values) {
      final open = openInAll(lines, _s.openOf);
      final parts = splitOverLines(lines, qty, _s.openOf);
      if (parts.isNotEmpty) return (parts: parts, open: open);
      most = max(most, open);
    }
    return (parts: const [], open: most);
  }

  Future<ScanTone> _receiveItem(ScanResolution res) async {
    final item = res.item!;
    if (!_s.po.lines.any((l) => l.itemCode == item.code)) {
      return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': item.code});
    }
    final qty = item.isSerial ? 1.0 : (res.quantity ?? 1);
    var (:parts, :open) = _linesFor(item.code, qty);
    final checked = <int>{};
    while (parts.isNotEmpty) {
      final line = parts.map((p) => p.$1).where((l) => !checked.contains(l.lineNum)).firstOrNull;
      if (line == null) break;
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
      checked.add(line.lineNum);
      // A quantity may have been changed during the look-up.
      (:parts, :open) = _linesFor(item.code, qty);
    }
    if (parts.isEmpty) {
      return _say(ScanTone.error, NoticeCode.exceedsOpen, {'item': item.code, 'open': Fmt.qty(open)});
    }
    // The header shows where this scan goes.
    _emit(_s.copyWith(destination: _s.destinationFor(parts.first.$1)));

    if (item.isSerial) {
      final serial = res.serial;
      if (serial == null) return _say(ScanTone.warning, NoticeCode.serialRequired, {'item': item.code});
      final allSerials = _s.rows.expand((r) => r.draft.serials);
      if (allSerials.contains(serial) || res.serialRecord != null) {
        return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
      }
      final line = parts.first.$1;
      addRow(line.lineNum, ReceiptLineDraft(quantity: 1, serials: [serial]));
      return _progressNotice(line, item);
    }

    // A label's batch and expiry are kept only for a batch-managed item. The
    // rows of a line may hold different batches (old app).
    _addScan([
      for (final (line, part) in parts)
        (
          line,
          ReceiptLineDraft(
            quantity: part,
            batch: item.isBatch ? res.batch : null,
            expiry: item.isBatch ? res.expiry : null,
            step: res.packQuantity ?? 1,
          ),
        ),
    ]);
    if (item.isBatch && res.batch == null) {
      return _say(ScanTone.warning, NoticeCode.batchRequired, {'item': item.code});
    }
    if (parts.length > 1) {
      return _say(ScanTone.success, NoticeCode.scanSplit,
          {'item': item.code, 'qty': Fmt.qty(qty), 'count': '${parts.length}'});
    }
    return _progressNotice(parts.single.$1, item);
  }

  ScanTone _progressNotice(PoLine line, Item item) {
    final now = _s.quantityOf(line.lineNum);
    if (_s.openOf(line) <= 0) return _say(ScanTone.success, NoticeCode.lineComplete, {'item': item.code});
    return _say(ScanTone.success, NoticeCode.qtyIncreased, {'item': item.code, 'qty': Fmt.qty(now)});
  }

  /// A pallet is being taken in, all or nothing: kept once it is complete.
  bool _inPallet = false;

  /// Each NVE row is received as a scan of its item, into the receiving
  /// bin of its PO line (legacy: template rows matched per NVE row).
  Future<ScanTone> _receivePallet(ScanResolution res) async {
    final pallet = res.pallet!;
    if (_s.scannedCodes.contains(pallet.sscc)) {
      return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': pallet.sscc});
    }
    final before = _s;
    _inPallet = true;
    try {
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
    } finally {
      _inPallet = false;
      if (ref.mounted) unawaited(_keep());
    }
  }

  void select(int lineNum) => _emit(_s.copyWith(
        selected: lineNum,
        clearSelectedRow: true,
        destination: _s.destinationFor(_s.line(lineNum)),
      ));

  /// Tab: the next listed line (still to scan).
  void selectNext() {
    final lines = _s.toScanLines;
    if (lines.isEmpty) return;
    final idx = lines.indexWhere((l) => l.lineNum == _s.selected);
    select(lines[(idx + 1) % lines.length].lineNum);
  }

  /// Selects a scanned row, for "Remove selected row".
  void selectRow(int id) => _emit(_s.copyWith(selectedRow: id));

  /// The most a row may be set to: what it has plus what its line can take.
  double maxOf(ReceiptRow row) =>
      row.draft.quantity + _s.openOf(_s.line(row.lineNum));

  /// Changes one row, up or down; all other rows stay. 0 removes it.
  void updateRow(int id, ReceiptLineDraft d) {
    final row = _s.row(id);
    if (row == null) return;
    if (d.quantity <= 0) return removeRow(id);
    final max = maxOf(row);
    final next = row.copyWith(draft: d.quantity > max ? d.copyWith(quantity: max) : d);
    _emit(_s.copyWith(rows: [for (final r in _s.rows) r.id == id ? next : r], selectedRow: id));
  }

  void removeRow(int id) {
    final row = _s.row(id);
    if (row == null) return;
    _emit(_s.copyWith(
      rows: [for (final r in _s.rows) if (r.id != id) r],
      clearSelectedRow: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _itemCode(row.lineNum)}),
    ));
  }

  /// Removes every row of the line.
  void clearLine(int lineNum) {
    final next = [for (final r in _s.rows) if (r.lineNum != lineNum) r];
    _emit(_s.copyWith(rows: next, clearSelectedRow: true, notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _itemCode(lineNum)})));
  }

  /// "Remove all": discards everything received on this screen.
  void clearAll() => _emit(_s.copyWith(
        rows: const [],
        clearSelectedRow: true,
        scannedCodes: const {},
        notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
      ));

  String _itemCode(int lineNum) => _s.line(lineNum).itemCode;

  /// Locks [loc] in the header for the next scans in its warehouse. Rows
  /// already scanned keep their own bin; those without one get it.
  void _lockBin(LocationRef loc) => _emit(_s.copyWith(
        rows: [
          for (final r in _s.rows)
            r.to == null && _s.po.warehouseOf(_s.line(r.lineNum)) == loc.warehouseCode ? r.copyWith(to: loc) : r,
        ],
        destination: loc,
        destinations: {..._s.destinations, loc.warehouseCode: loc},
        chosen: {..._s.chosen, loc.warehouseCode},
        destinationLocked: true,
      ));

  void setDestination(LocationRef loc) {
    _lockBin(loc);
    _say(ScanTone.success, NoticeCode.targetSet, {'location': loc.label});
  }

  /// Unlocking releases the selected row too, so the next bin scanned does
  /// not move a row that already has its bin. Locking chooses the header's
  /// bin, so it is shown.
  void toggleLock() => _emit(_s.copyWith(
        chosen: _s.destinationLocked ? null : {..._s.chosen, _s.destination.warehouseCode},
        destinationLocked: !_s.destinationLocked,
        clearSelectedRow: _s.destinationLocked,
      ));

  List<ValidationIssue> validate() =>
      DocumentValidators.goodsReceiptPo(
      _s.po, [for (final r in _s.rows) (r.lineNum, r.draft)], _s.items, hasBin: _s.allHaveBins);

  Future<PostingResult> post() async {
    // SAP may hold the last one after all: it must not get the same goods
    // twice.
    if (_unanswered != null) {
      state = AsyncData(await _load());
      if (_s.gone.isNotEmpty || _s.unsure.isNotEmpty) throw const SapException(unansweredChanged);
      if (_s.rows.isEmpty) return _posted(alreadyIn(SapObject.goodsReceiptPo));
    }
    final s = _s;
    final inputs = [
      for (final r in s.rows)
        ReceiptLineInput(
          lineNum: r.lineNum,
          quantity: r.draft.quantity,
          batch: r.draft.batch,
          serials: r.draft.serials,
          expiry: r.draft.expiry,
          to: s.destinationOf(r),
        ),
    ];
    try {
      return _posted(await ref.read(purchaseOrderRepositoryProvider).postReceipt(
        docEntry,
        s.destination,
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

final grpoControllerProvider =
    AsyncNotifierProvider.autoDispose.family<GrpoController, GrpoState, int>(GrpoController.new);

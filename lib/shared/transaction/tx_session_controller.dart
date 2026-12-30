import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/scanner/scan_notice.dart';
import '../../core/utilities/formatters.dart';
import '../models/item.dart';
import '../models/location.dart';
import '../models/scan_resolution.dart';
import '../models/transaction.dart';
import '../repositories/document_repositories.dart';
import '../repositories/providers.dart';
import '../repositories/service_layer/service_layer_client.dart';
import '../state/data_providers.dart';
import '../state/session_controller.dart';
import '../state/settings_controller.dart';
import '../validation/validators.dart';
import 'pallet_scan.dart';

@immutable
class TxSessionState {
  const TxSessionState({
    required this.kind,
    this.from,
    this.to,
    this.fromLocked = false,
    this.toLocked = false,
    this.lines = const [],
    this.selectedId,
    this.notice,
    this.reference = '',
    this.remarks = '',
    this.reason,
    this.dueDate,
    this.scannedCodes = const {},
    this.available = const {},
  });

  final TxKind kind;
  final LocationRef? from;
  final LocationRef? to;
  final bool fromLocked;
  final bool toLocked;
  final List<TxLine> lines;
  final String? selectedId;
  final ScanNotice? notice;
  final String reference;
  final String remarks;
  final String? reason;
  final DateTime? dueDate;

  /// Unique codes (pallets) already scanned in this session.
  final Set<String> scannedCodes;

  /// Line id → quantity available at the source (stock-checked kinds).
  final Map<String, double> available;

  double get totalQty => lines.fold(0, (s, l) => s + l.quantity);

  /// The most [line] may hold: the stock at its source less what the other
  /// rows take of it (every scan is its own row). Null when not checked.
  double? roomFor(TxLine line) {
    final stock = available[line.id];
    if (stock == null) return null;
    final others = lines.where((l) => l.id != line.id && l.sameStock(line)).fold<double>(0, (s, l) => s + l.quantity);
    return others >= stock ? 0 : stock - others;
  }
  TxLine? get selected => lines.where((l) => l.id == selectedId).firstOrNull;

  /// Header lock: any location this workflow uses is locked.
  bool get locked => (kind.usesSource && fromLocked && from != null) || (kind.usesTarget && toLocked && to != null);

  /// Which side the next location scan fills: true = source.
  bool? get nextLocationSide {
    if (kind.usesSource && !fromLocked) return true;
    if (kind.usesTarget && !toLocked) return false;
    return null;
  }

  TxDraft get draft => TxDraft(
        kind: kind,
        from: from,
        to: to,
        lines: lines,
        reference: reference,
        remarks: remarks,
        reason: reason,
        dueDate: dueDate,
      );

  TxSessionState copyWith({
    LocationRef? from,
    LocationRef? to,
    bool clearLocations = false,
    bool? fromLocked,
    bool? toLocked,
    List<TxLine>? lines,
    String? selectedId,
    bool clearSelection = false,
    ScanNotice? notice,
    String? reference,
    String? remarks,
    String? reason,
    DateTime? dueDate,
    Set<String>? scannedCodes,
    Map<String, double>? available,
  }) =>
      TxSessionState(
        kind: kind,
        from: clearLocations ? null : from ?? this.from,
        to: clearLocations ? null : to ?? this.to,
        fromLocked: fromLocked ?? this.fromLocked,
        toLocked: toLocked ?? this.toLocked,
        lines: lines ?? this.lines,
        selectedId: clearSelection ? null : (selectedId ?? this.selectedId),
        notice: notice ?? this.notice,
        reference: reference ?? this.reference,
        remarks: remarks ?? this.remarks,
        reason: reason ?? this.reason,
        dueDate: dueDate ?? this.dueDate,
        scannedCodes: scannedCodes ?? this.scannedCodes,
        available: available ?? this.available,
      );
}

/// Scan-driven builder for free-entry transactions (GR, GI, ST, STR).
///
/// All business rules live here and in [TxValidator]; the page only renders
/// state and forwards user intents.
class TxSessionController extends Notifier<TxSessionState> {
  TxSessionController(this.kind);

  final TxKind kind;

  /// Counts on over all lists while the app runs, so that a row sent from one
  /// list is never taken for a row of the next ([PostedBeforeException.rows]).
  static int _seq = 0;

  @override
  TxSessionState build() {
    final now = DateTime.now();
    return TxSessionState(
      kind: kind,
      from: _startFrom,
      dueDate: kind == TxKind.transferRequest ? DateTime(now.year, now.month, now.day + 1) : null,
      notice: _ready,
    );
  }

  ScanNotice get _ready => ScanNotice.ready(canReadStock: !kind.checksStock || ref.read(canReadStockProvider));

  /// A request starts from the user's default warehouse, not locked (user
  /// request 2026-12-15): scanned rows take it, and a warehouse scanned
  /// before any row replaces it. Other pages start with no location, as
  /// does a request when the user may not read SAP's General Settings.
  LocationRef? get _startFrom {
    if (kind != TxKind.transferRequest) return null;
    final whs = ref.read(sessionProvider)?.user.defaultWarehouse ?? '01';
    return whs.isEmpty ? null : LocationRef(whs);
  }

  ScanTone _say(ScanTone tone, NoticeCode code, [Map<String, String> args = const {}]) {
    state = state.copyWith(notice: ScanNotice(tone, code, args));
    return tone;
  }

  String _newId() => 'L${++_seq}';

  // ---------------------------------------------------------------------------
  // Locations
  // ---------------------------------------------------------------------------

  Future<void> setFrom(LocationRef loc, {bool lock = true}) async {
    state = state.copyWith(from: loc, fromLocked: lock, notice: ScanNotice(ScanTone.success, NoticeCode.sourceSet, {'location': loc.label}));
    await _refreshAvailability();
  }

  void setTo(LocationRef loc, {bool lock = true}) => state =
      state.copyWith(to: loc, toLocked: lock, notice: ScanNotice(ScanTone.success, NoticeCode.targetSet, {'location': loc.label}));

  /// Run when Save is pressed, before the review opens: rows still without
  /// their ⊖ or ⊕ location (row location, else the header's) keep the
  /// operator on the scan screen with an error alert that names the side
  /// (bin, or warehouse on a transfer request), instead of a vague "Select a
  /// destination." on the review. The first such row is selected, so the
  /// next location scan fills it (in the two-sided flow, every waiting row).
  /// Returns whether the review may open.
  bool checkBeforeReview() {
    if (state.lines.isEmpty) return true;
    final noSource = kind.usesSource ? state.lines.where((l) => (l.from ?? state.from) == null).toList() : <TxLine>[];
    final noTarget = kind.usesTarget ? state.lines.where((l) => (l.to ?? state.to) == null).toList() : <TxLine>[];
    final (missing, code) = noSource.isNotEmpty
        ? (noSource, kind.binLevel ? NoticeCode.saveSourceBinMissing : NoticeCode.saveSourceWhsMissing)
        : (noTarget, kind.binLevel ? NoticeCode.saveTargetBinMissing : NoticeCode.saveTargetWhsMissing);
    if (missing.isNotEmpty) return _refuseSave(missing, code);
    // Batch-managed rows without a batch, likewise kept on the scan screen
    // (user request 2026-12-16) instead of an error list on the review.
    // Transfer requests are planned per item, without batches.
    if (kind == TxKind.transferRequest) return true;
    final noBatch = state.lines.where((l) => l.item.isBatch && (l.batch ?? '').isEmpty).toList();
    return noBatch.isEmpty || _refuseSave(noBatch, NoticeCode.saveBatchMissing);
  }

  /// Selects the oldest of [missing] (lines are newest first) and says
  /// [code]: one row is named by its item, several as a count only.
  bool _refuseSave(List<TxLine> missing, NoticeCode code) {
    state = state.copyWith(selectedId: missing.last.id);
    _say(ScanTone.error, code, {'count': '${missing.length}', 'items': missing.last.item.code});
    return false;
  }

  /// Header lock: releases every lock, or locks every location already set.
  void toggleLock() => state = state.locked
      ? state.copyWith(fromLocked: false, toLocked: false)
      : state.copyWith(fromLocked: state.from != null, toLocked: state.to != null);

  // ---------------------------------------------------------------------------
  // Scanning
  // ---------------------------------------------------------------------------

  Future<ScanTone> handleScan(String raw) async {
    final scanned = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!ref.mounted) return ScanTone.error;
    // Legacy rule on bin-level documents: a warehouse code stands for its
    // default bin. Warehouse-level documents keep the plain warehouse.
    if (kind.binLevel && scanned.lacksDefaultBin) {
      return _say(ScanTone.error, NoticeCode.noDefaultBin, {'warehouse': scanned.warehouse!.code});
    }
    final res = kind.binLevel ? scanned.asLocationScan : scanned;

    return switch (res.target) {
      ScanTarget.warehouse => await _scanLocation(LocationRef(res.warehouse!.code)),
      ScanTarget.bin => await _scanLocation(
          kind.binLevel ? LocationRef(res.bin!.warehouseCode, res.bin!.code) : LocationRef(res.bin!.warehouseCode)),
      ScanTarget.item || ScanTarget.serial => await _scanItem(res),
      ScanTarget.pallet => await _scanPallet(res),
      ScanTarget.unknown => _say(ScanTone.error, res.unknownNotice, res.unknownArgs),
    };
  }

  Future<ScanTone> _scanLocation(LocationRef loc) async {
    // Scanning a locked location again releases it, as on the legacy terminal.
    if (kind.usesSource && state.fromLocked && state.from == loc) {
      state = state.copyWith(fromLocked: false);
      return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': loc.label});
    }
    if (kind.usesTarget && state.toLocked && state.to == loc) {
      state = state.copyWith(toLocked: false);
      return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': loc.label});
    }
    // Legacy two-sided flow: lock ⊖, scan items, then the ⊕ bin fills every
    // row still waiting for it and releases both locks (CITContentPage
    // `RequiredLocation.Both`).
    final waiting = _waitingForTarget;
    if (waiting.isNotEmpty) return _fillTargets(waiting, loc);
    // Legacy rule: a bin scanned while a row without a location is selected
    // goes to that row, not to the header.
    final selected = state.selected;
    if (selected != null && selected.missingLocation(kind)) return _assignLocation(selected, loc);
    // With every side locked, a new bin replaces the locked one: ⊕ To when
    // the workflow has one (the side set last), else ⊖ From.
    switch (state.nextLocationSide ?? !kind.usesTarget) {
      case true:
        await setFrom(loc);
        return ScanTone.success;
      case false:
        setTo(loc);
        return ScanTone.success;
    }
  }

  /// Rows of a two-sided page (Stock Transfer, Transfer Request) that have
  /// their ⊖ and wait for ⊕, while no ⊕ is locked. Whether ⊖ is still
  /// locked does not matter: the operator may have released it.
  List<TxLine> get _waitingForTarget => kind.usesSource && kind.usesTarget && !state.toLocked
      ? state.lines.where((l) => l.from != null && l.to == null).toList()
      : const [];

  /// The ⊕ scan ends the move: the waiting rows get [loc]. On a Stock
  /// Transfer ⊖ and ⊕ are then cleared from the header, as the legacy
  /// terminal does (`AppShell.SetLockOn(true, "", "")`); each row keeps its
  /// own bins. A Transfer Request goes from one warehouse to one other, so
  /// there ⊕ stays locked and items scanned after it get it at once.
  ScanTone _fillTargets(List<TxLine> waiting, LocationRef loc) {
    final ids = {for (final l in waiting) l.id};
    final lines = [for (final l in state.lines) ids.contains(l.id) ? l.copyWith(to: loc) : l];
    state = kind.binLevel
        ? state.copyWith(lines: lines, clearLocations: true, fromLocked: false, toLocked: false, clearSelection: true)
        : state.copyWith(lines: lines, to: loc, toLocked: true, clearSelection: true);
    return _say(ScanTone.success, NoticeCode.rowsTargetSet, {'location': loc.label, 'count': '${waiting.length}'});
  }

  /// Fills the missing ⊖ (first) or ⊕ side of [line] with [loc].
  Future<ScanTone> _assignLocation(TxLine line, LocationRef loc) async {
    final fillSource = kind.usesSource && line.from == null;
    // The row's warehouse is known only now: refuse a bin where it has no cost.
    if (await _lacksCost(line.item, loc)) return ScanTone.error;
    var updated = fillSource ? line.copyWith(from: loc) : line.copyWith(to: loc);
    if (fillSource && kind.checksStock && updated.item.isBatch && updated.batch == null) {
      final batch = await _suggestBatch(updated.item, loc);
      if (!ref.mounted) return ScanTone.error;
      if (batch != null) updated = updated.copyWith(batch: batch);
    }
    _replaceLine(updated);
    // A complete row is released so the next bin scan locks the header again.
    if (!updated.missingLocation(kind)) state = state.copyWith(clearSelection: true);
    await _refreshAvailability();
    return _say(ScanTone.success, NoticeCode.rowLocationSet, {'item': line.item.code, 'location': loc.label});
  }

  /// Legacy price rule (CIT_EWS AddGoodsReceipt, which refused to post a
  /// line whose item cost OITW.AvgPrice was zero or less with perpetual
  /// inventory), applied at the scan on Goods Receipt and Goods Issue
  /// (user decision 2026-12-16). Says the error and returns true when [item]
  /// has no cost in the warehouse of [loc]; a row without a location yet is
  /// checked when it gets one.
  Future<bool> _lacksCost(Item item, LocationRef? loc) async {
    if (loc == null || (kind != TxKind.goodsReceipt && kind != TxKind.goodsIssue)) return false;
    final cost = await ref.read(inventoryRepositoryProvider).warehouseCost(item.code, loc.warehouseCode);
    if (!ref.mounted) return true;
    if (cost == null || cost > 0) return false;
    _say(ScanTone.error, NoticeCode.noItemCost, {'item': item.code, 'warehouse': loc.warehouseCode});
    return true;
  }

  LocationRef? get _rowFrom => kind.usesSource ? state.from : null;
  LocationRef? get _rowTo => kind.usesTarget ? state.to : null;

  /// Locations a newly scanned item row gets, as on the legacy terminal: a
  /// locked header location; with none locked, the default bin of the
  /// item's default warehouse on ⊖ (source and two-sided pages) or ⊕
  /// (target-only pages). A side left empty makes the row ⚠.
  Future<({LocationRef? from, LocationRef? to})> _rowLocations(Item item) async {
    if (!kind.binLevel) return (from: _rowFrom, to: _rowTo);
    final from = kind.usesSource && state.fromLocked ? state.from : null;
    final to = kind.usesTarget && state.toLocked ? state.to : null;
    final fillFrom = kind.usesSource && from == null;
    final fillTo = !kind.usesSource && to == null;
    if (!fillFrom && !fillTo) return (from: from, to: to);
    final def = await _defaultLocation(item);
    return (from: fillFrom ? def : from, to: fillTo ? def : to);
  }

  /// Default bin of [item]'s default warehouse (the warehouse itself when it
  /// has no bins), or null when the item or warehouse has none.
  Future<LocationRef?> _defaultLocation(Item item) async {
    final code = item.defaultWarehouse;
    if (code == null || code.isEmpty) return null;
    final whs = (await ref.read(inventoryRepositoryProvider).warehouses()).where((w) => w.code == code).firstOrNull;
    if (whs == null) return null;
    if (!whs.binManaged) return LocationRef(whs.code);
    final bin = whs.defaultBin;
    return bin == null ? null : LocationRef(whs.code, bin);
  }

  Future<ScanTone> _scanItem(ScanResolution res) async {
    // Client rule (2026-12-14), stricter than the legacy default-bin fill:
    // on a Stock Transfer the source bin is scanned before any item. An item
    // scanned with no ⊖ bin locked is refused with the error alert. After
    // the ⊕ scan releases both locks, the next move starts with a bin again.
    if (kind == TxKind.stockTransfer && !(state.fromLocked && state.from != null)) {
      return _say(ScanTone.error, NoticeCode.scanBinFirst, {'item': res.item?.code ?? res.code});
    }
    // Legacy rule: with no bin locked, the selected ⚠ row must get its bin
    // before the next item is scanned.
    final pending = state.selected;
    if (kind.binLevel && !state.locked && pending != null && pending.missingLocation(kind)) {
      return _say(ScanTone.error, NoticeCode.rowLocationMissing, {'item': pending.item.code});
    }
    // A row added without its bin gets no warning at the scan (user request
    // 2026-12-16; two-sided flow since 2026-12-15): it shows ⚠ in the list,
    // and Save reports it (checkBeforeReview).
    return _scanItemInner(res);
  }

  Future<ScanTone> _scanItemInner(ScanResolution res) async {
    final item = res.item!;
    final qty = res.quantity ?? 1;
    final loc = await _rowLocations(item);
    if (!ref.mounted) return ScanTone.error;
    if (await _lacksCost(item, kind.usesSource ? loc.from : loc.to)) return ScanTone.error;

    // Transfer requests are item-level: no batch/serial handling.
    if (kind == TxKind.transferRequest) {
      return _addRow(item, qty, from: loc.from, to: loc.to, step: res.packQuantity);
    }

    if (item.isSerial || res.serial != null) {
      final serial = res.serial;
      if (serial == null) {
        _addLine(TxLine(id: _newId(), item: item, quantity: 1, from: loc.from, to: loc.to));
        return _say(ScanTone.warning, NoticeCode.serialRequired, {'item': item.code});
      }
      return _assignSerial(item, serial, res, loc);
    }

    // A label's batch (and its expiry) only counts for a batch-managed item.
    var batch = item.isBatch ? res.batch : null;
    final expiry = item.isBatch ? res.expiry : null;
    final from = loc.from;
    // Without a source yet, stock is checked once the row gets its bin.
    if (kind.checksStock && from != null) {
      if (item.isBatch && batch == null) {
        batch = await _suggestBatch(item, from);
        if (batch == null) {
          return _say(ScanTone.error, NoticeCode.notInStock, {'item': item.code, 'location': from.label});
        }
      }
      final avail = await _availableFor(item, from, batch: batch);
      final already = state.lines
          .where((l) => l.item.code == item.code && l.batch == batch && l.from == from)
          .fold<double>(0, (s, l) => s + l.quantity);
      if (avail <= 0) {
        return _say(ScanTone.error, NoticeCode.notInStock, {'item': item.code, 'location': from.label});
      }
      if (already + qty > avail) {
        return _say(ScanTone.error, NoticeCode.insufficientStock, {'item': item.code, 'available': Fmt.qty(avail)});
      }
      final tone = _addRow(item, qty, from: from, to: loc.to, batch: batch, expiry: expiry, step: res.packQuantity);
      await _refreshAvailability();
      // A batch picked for the operator (first expiry) is shown on the row's
      // chip only, with no separate notice (client request 2026-12-15).
      return tone;
    }

    final tone = _addRow(item, qty, from: from, to: loc.to, batch: batch, expiry: expiry, step: res.packQuantity);
    if (item.isBatch && batch == null) return _say(ScanTone.warning, NoticeCode.batchRequired, {'item': item.code});
    return tone;
  }

  Future<ScanTone> _assignSerial(
    Item item,
    String serial,
    ScanResolution res,
    ({LocationRef? from, LocationRef? to}) loc,
  ) async {
    if (state.lines.any((l) => l.serial == serial)) {
      return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
    }
    final inStock = res.serialRecord;
    if (kind == TxKind.goodsReceipt && inStock != null) {
      // Receiving a serial that already exists in stock is a duplicate.
      return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
    }
    if (kind.checksStock && loc.from != null) {
      final from = loc.from!;
      final here = inStock != null &&
          inStock.warehouseCode == from.warehouseCode &&
          (from.binCode == null || inStock.binCode == from.binCode);
      if (!here) return _say(ScanTone.error, NoticeCode.serialNotInSource, {'serial': serial, 'location': from.label});
    }
    final placeholder = state.lines.where((l) => l.item.code == item.code && l.serial == null).firstOrNull;
    if (placeholder != null) {
      _replaceLine(placeholder.copyWith(serial: serial, quantity: 1));
      state = state.copyWith(selectedId: placeholder.id);
      await _refreshAvailability();
      return _say(ScanTone.success, NoticeCode.serialAssigned, {'serial': serial});
    }
    _addLine(TxLine(id: _newId(), item: item, quantity: 1, serial: serial, from: loc.from, to: loc.to));
    await _refreshAvailability();
    return _say(ScanTone.success, NoticeCode.itemAdded, {'item': item.code});
  }

  /// The NVE table holds no location, so the pallet's rows go to the
  /// locked bin, as on the legacy terminal (which kept an NVE row until a
  /// bin was scanned): on bin-level pages the ⊖ bin (⊕ on receipts) is
  /// scanned first. A Transfer Request uses its header warehouses.
  Future<ScanTone> _scanPallet(ScanResolution res) async {
    final pallet = res.pallet!;
    if (state.scannedCodes.contains(pallet.sscc)) {
      return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': pallet.sscc});
    }
    if (kind.binLevel) {
      final source = kind.usesSource;
      final locked = source ? state.fromLocked && state.from != null : state.toLocked && state.to != null;
      if (!locked) return _say(ScanTone.error, source ? NoticeCode.scanSourceFirst : NoticeCode.scanTargetFirst);
    }
    final before = state;
    final tone = await scanPalletContents(
      res,
      scanLine: _scanItem,
      notice: () => state.notice,
      rollback: (keep) => state = before.copyWith(notice: keep),
      say: _say,
      mounted: () => ref.mounted,
    );
    if (tone != ScanTone.error && ref.mounted) state = state.copyWith(scannedCodes: {...state.scannedCodes, pallet.sscc});
    return tone;
  }

  /// Every scan is its own row, as in the old app, also for the same item,
  /// batch and bin: changing one row's quantity never touches another scan.
  /// [step] is the scanned label's own quantity.
  ScanTone _addRow(
    Item item,
    double qty, {
    LocationRef? from,
    LocationRef? to,
    String? batch,
    DateTime? expiry,
    double? step,
  }) {
    _addLine(TxLine(
      id: _newId(),
      item: item,
      quantity: qty,
      batch: batch,
      expiry: expiry,
      from: from,
      to: to,
      step: step ?? 1,
    ));
    return _say(ScanTone.success, NoticeCode.itemAdded, {'item': item.code});
  }

  void _addLine(TxLine line) => state = state.copyWith(lines: [line, ...state.lines], selectedId: line.id);

  void _replaceLine(TxLine line) =>
      state = state.copyWith(lines: [for (final l in state.lines) l.id == line.id ? line : l]);

  Future<String?> _suggestBatch(Item item, LocationRef from) async {
    final records = await ref.read(inventoryRepositoryProvider).stockInLocation(from.warehouseCode, from.binCode);
    final batches = records.where((r) => r.itemCode == item.code && r.batch != null && r.quantity > 0).toList()
      ..sort((a, b) => (a.expiry ?? DateTime(2100)).compareTo(b.expiry ?? DateTime(2100)));
    return batches.firstOrNull?.batch;
  }

  Future<double> _availableFor(Item item, LocationRef from, {String? batch}) =>
      ref.read(inventoryRepositoryProvider).available(item.code, from, batch: batch);

  Future<void> _refreshAvailability() async {
    if (!kind.checksStock) return;
    final map = <String, double>{};
    // Rows of the same stock share one lookup.
    final known = <(String, LocationRef, String?, String?), double>{};
    for (final l in state.lines) {
      final from = l.from;
      if (from == null) continue;
      map[l.id] = known[(l.item.code, from, l.batch, l.serial)] ??= await ref
          .read(inventoryRepositoryProvider)
          .available(l.item.code, from, batch: l.batch, serial: l.serial);
    }
    if (ref.mounted) state = state.copyWith(available: map);
  }

  // ---------------------------------------------------------------------------
  // Line editing
  // ---------------------------------------------------------------------------

  void select(String id) => state = state.copyWith(selectedId: id);

  void selectNext() {
    if (state.lines.isEmpty) return;
    final idx = state.lines.indexWhere((l) => l.id == state.selectedId);
    state = state.copyWith(selectedId: state.lines[(idx + 1) % state.lines.length].id);
  }

  void updateQty(String id, double qty) {
    final line = state.lines.firstWhere((l) => l.id == id);
    if (line.item.isSerial && line.serial != null) return;
    _replaceLine(line.copyWith(quantity: qty < 0 ? 0 : qty));
  }

  Future<void> updateLine(TxLine line) async {
    _replaceLine(line);
    await _refreshAvailability();
  }

  void remove(String id) {
    final line = state.lines.where((l) => l.id == id).firstOrNull;
    if (line == null) return;
    state = state.copyWith(
      lines: state.lines.where((l) => l.id != id).toList(),
      clearSelection: state.selectedId == id,
      notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': line.item.code}),
    );
  }

  void removeSelected() {
    final id = state.selectedId;
    if (id != null) remove(id);
  }

  void clear() => state = state.copyWith(
        lines: const [],
        clearSelection: true,
        scannedCodes: const {},
        available: const {},
        notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
      );

  void setReference(String v) => state = state.copyWith(reference: v);
  void setRemarks(String v) => state = state.copyWith(remarks: v);
  void setReason(String v) => state = state.copyWith(reason: v);
  void setDueDate(DateTime v) => state = state.copyWith(dueDate: v);

  // ---------------------------------------------------------------------------
  // Validation and posting
  // ---------------------------------------------------------------------------

  List<ValidationIssue> validate() => TxValidator.validate(state.draft, available: state.available);

  Future<PostingResult> post() async {
    final user = ref.read(currentUserNameProvider);
    final draft = state.draft;
    final PostingResult result;
    try {
      result = kind == TxKind.transferRequest
          ? await ref.read(transferRequestRepositoryProvider).create(draft, user: user)
          : await ref.read(transactionRepositoryProvider).post(draft, user: user);
    } on PostedBeforeException catch (e) {
      ref.read(dataRevisionProvider.notifier).bump();
      if (ref.mounted) await _takeOff(e.rows);
      rethrow;
    }
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) _startOver();
    return result;
  }

  /// After Save the locked bins are released and cleared too (user request
  /// 2026-12-16): the next document starts with a bin scan.
  void _startOver() {
    state = state.copyWith(
      lines: const [],
      clearLocations: true,
      fromLocked: false,
      toLocked: false,
      clearSelection: true,
      scannedCodes: const {},
      available: const {},
      reference: '',
      remarks: '',
      notice: _ready,
    );
    if (_startFrom case final from?) state = state.copyWith(from: from);
  }

  /// Takes the rows SAP holds already ([posted]) off the list. What was added
  /// to one of them since stays.
  Future<void> _takeOff(List<TxLine> posted) async {
    final sent = {for (final l in posted) l.id: l.quantity};
    final left = [
      for (final l in state.lines)
        if (sent[l.id] case final q?) ...[
          if (l.quantity - q > 1e-6) l.copyWith(quantity: l.quantity - q),
        ] else
          l,
    ];
    if (left.isEmpty) return _startOver();
    state = state.copyWith(lines: left, clearSelection: true, notice: _ready);
    try {
      await _refreshAvailability();
    } on SapException {
      // Read again with the next scan.
    }
  }
}

final txSessionProvider =
    NotifierProvider.autoDispose.family<TxSessionController, TxSessionState, TxKind>(TxSessionController.new);

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/scanner/scan_notice.dart';
import '../../core/utilities/formatters.dart';
import '../models/item.dart';
import '../models/location.dart';
import '../models/scan_resolution.dart';
import '../models/transaction.dart';
import '../repositories/providers.dart';
import '../state/data_providers.dart';
import '../state/session_controller.dart';
import '../state/settings_controller.dart';
import '../validation/validators.dart';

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
    this.infoMode = false,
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
  final bool infoMode;
  final String reference;
  final String remarks;
  final String? reason;
  final DateTime? dueDate;

  /// Unique codes (pallets) already scanned in this session.
  final Set<String> scannedCodes;

  /// Line id → quantity available at the source (stock-checked kinds).
  final Map<String, double> available;

  double get totalQty => lines.fold(0, (s, l) => s + l.quantity);
  TxLine? get selected => lines.where((l) => l.id == selectedId).firstOrNull;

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
    bool? fromLocked,
    bool? toLocked,
    List<TxLine>? lines,
    String? selectedId,
    bool clearSelection = false,
    ScanNotice? notice,
    bool? infoMode,
    String? reference,
    String? remarks,
    String? reason,
    DateTime? dueDate,
    Set<String>? scannedCodes,
    Map<String, double>? available,
  }) =>
      TxSessionState(
        kind: kind,
        from: from ?? this.from,
        to: to ?? this.to,
        fromLocked: fromLocked ?? this.fromLocked,
        toLocked: toLocked ?? this.toLocked,
        lines: lines ?? this.lines,
        selectedId: clearSelection ? null : (selectedId ?? this.selectedId),
        notice: notice ?? this.notice,
        infoMode: infoMode ?? this.infoMode,
        reference: reference ?? this.reference,
        remarks: remarks ?? this.remarks,
        reason: reason ?? this.reason,
        dueDate: dueDate ?? this.dueDate,
        scannedCodes: scannedCodes ?? this.scannedCodes,
        available: available ?? this.available,
      );
}

/// Result of processing one scan.
@immutable
class ScanOutcome {
  const ScanOutcome(this.tone, [this.info]);
  final ScanTone tone;

  /// Set in information-only mode so the UI can show details.
  final ScanResolution? info;
}

/// Scan-driven builder for free-entry transactions (GR, GI, ST, STR).
///
/// All business rules live here and in [TxValidator]; the page only renders
/// state and forwards user intents.
class TxSessionController extends Notifier<TxSessionState> {
  TxSessionController(this.kind);

  final TxKind kind;
  int _seq = 0;

  @override
  TxSessionState build() {
    final whs = ref.read(sessionProvider)?.user.defaultWarehouse ?? '01';
    final now = DateTime.now();
    return TxSessionState(
      kind: kind,
      to: kind == TxKind.goodsReceipt ? LocationRef(whs, '$whs-RECV') : null,
      toLocked: kind == TxKind.goodsReceipt,
      from: kind == TxKind.transferRequest ? LocationRef(whs) : null,
      fromLocked: kind == TxKind.transferRequest,
      dueDate: kind == TxKind.transferRequest ? DateTime(now.year, now.month, now.day + 1) : null,
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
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

  void toggleFromLock() => state = state.copyWith(fromLocked: !state.fromLocked);
  void toggleToLock() => state = state.copyWith(toLocked: !state.toLocked);

  // ---------------------------------------------------------------------------
  // Scanning
  // ---------------------------------------------------------------------------

  Future<ScanOutcome> handleScan(String raw) async {
    final res = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!ref.mounted) return const ScanOutcome(ScanTone.error);

    if (state.infoMode) {
      if (res.target == ScanTarget.unknown) {
        return ScanOutcome(_say(ScanTone.error, NoticeCode.unknownBarcode, {'code': res.code}));
      }
      return ScanOutcome(_say(ScanTone.info, NoticeCode.infoResult, {'kind': res.target.name}), res);
    }

    return ScanOutcome(switch (res.target) {
      ScanTarget.warehouse => await _scanLocation(LocationRef(res.warehouse!.code)),
      ScanTarget.bin => await _scanLocation(
          kind.binLevel ? LocationRef(res.bin!.warehouseCode, res.bin!.code) : LocationRef(res.bin!.warehouseCode)),
      ScanTarget.item || ScanTarget.serial => await _scanItem(res),
      ScanTarget.pallet => await _scanPallet(res),
      ScanTarget.unknown => _say(ScanTone.error, NoticeCode.unknownBarcode, {'code': res.code}),
    });
  }

  Future<ScanTone> _scanLocation(LocationRef loc) async {
    switch (state.nextLocationSide) {
      case true:
        await setFrom(loc);
        return ScanTone.success;
      case false:
        setTo(loc);
        return ScanTone.success;
      case null:
        return _say(ScanTone.warning, NoticeCode.locationsLocked);
    }
  }

  Future<ScanTone> _scanItem(ScanResolution res) async {
    final item = res.item!;
    if (kind.usesSource && state.from == null) return _say(ScanTone.warning, NoticeCode.scanSourceFirst);
    if (!kind.usesSource && state.to == null) return _say(ScanTone.warning, NoticeCode.scanTargetFirst);

    final qty = res.quantity ?? 1;

    // Transfer requests are item-level: no batch/serial handling.
    if (kind == TxKind.transferRequest) return _addOrMerge(item, qty);

    if (item.isSerial || res.serial != null) {
      final serial = res.serial;
      if (serial == null) {
        _addLine(TxLine(id: _newId(), item: item, quantity: 1));
        return _say(ScanTone.warning, NoticeCode.serialRequired, {'item': item.code});
      }
      return _assignSerial(item, serial, res);
    }

    var batch = res.batch;
    if (kind.checksStock) {
      if (item.isBatch && batch == null) {
        batch = await _suggestBatch(item);
        if (batch == null) {
          return _say(ScanTone.error, NoticeCode.notInStock, {'item': item.code, 'location': state.from!.label});
        }
      }
      final avail = await _availableFor(item, batch: batch);
      final already = state.lines
          .where((l) => l.item.code == item.code && l.batch == batch)
          .fold<double>(0, (s, l) => s + l.quantity);
      if (avail <= 0) {
        return _say(ScanTone.error, NoticeCode.notInStock, {'item': item.code, 'location': state.from!.label});
      }
      if (already + qty > avail) {
        return _say(ScanTone.error, NoticeCode.insufficientStock, {'item': item.code, 'available': Fmt.qty(avail)});
      }
      final tone = _addOrMerge(item, qty, batch: batch, expiry: res.expiry);
      await _refreshAvailability();
      if (res.batch == null && item.isBatch) return _say(ScanTone.info, NoticeCode.batchSuggested, {'batch': batch!});
      return tone;
    }

    final tone = _addOrMerge(item, qty, batch: batch, expiry: res.expiry);
    if (item.isBatch && batch == null) return _say(ScanTone.warning, NoticeCode.batchRequired, {'item': item.code});
    return tone;
  }

  Future<ScanTone> _assignSerial(Item item, String serial, ScanResolution res) async {
    if (state.lines.any((l) => l.serial == serial)) {
      return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
    }
    final inStock = res.serialRecord;
    if (kind == TxKind.goodsReceipt && inStock != null) {
      // Receiving a serial that already exists in stock is a duplicate.
      return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
    }
    if (kind.checksStock) {
      final from = state.from!;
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
    _addLine(TxLine(id: _newId(), item: item, quantity: 1, serial: serial));
    await _refreshAvailability();
    return _say(ScanTone.success, NoticeCode.itemAdded, {'item': item.code});
  }

  Future<ScanTone> _scanPallet(ScanResolution res) async {
    final pallet = res.pallet!;
    if (state.scannedCodes.contains(pallet.sscc)) {
      return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': pallet.sscc});
    }
    if (kind.usesSource) {
      final palletLoc = kind.binLevel ? LocationRef(pallet.warehouseCode, pallet.binCode) : LocationRef(pallet.warehouseCode);
      if (state.from == null && !state.fromLocked) {
        state = state.copyWith(from: palletLoc, fromLocked: true);
      } else if (state.from != palletLoc && state.from?.label != pallet.warehouseCode) {
        return _say(ScanTone.error, NoticeCode.wrongBin, {'expected': palletLoc.label});
      }
    } else if (state.to == null) {
      return _say(ScanTone.warning, NoticeCode.scanTargetFirst);
    }
    final catalog = await ref.read(itemCatalogProvider.future);
    if (!ref.mounted) return ScanTone.error;
    for (final pl in pallet.lines) {
      final item = catalog[pl.itemCode];
      if (item == null) continue;
      _addOrMerge(item, pl.quantity, batch: kind == TxKind.transferRequest ? null : pl.batch);
    }
    state = state.copyWith(scannedCodes: {...state.scannedCodes, pallet.sscc});
    await _refreshAvailability();
    return _say(ScanTone.success, NoticeCode.palletAdded, {'sscc': pallet.sscc, 'lines': '${pallet.lines.length}'});
  }

  ScanTone _addOrMerge(Item item, double qty, {String? batch, DateTime? expiry}) {
    final existing = state.lines.where((l) => l.item.code == item.code && l.batch == batch && l.serial == null).firstOrNull;
    if (existing != null && !item.isSerial) {
      final next = existing.quantity + qty;
      _replaceLine(existing.copyWith(quantity: next));
      state = state.copyWith(selectedId: existing.id);
      return _say(ScanTone.success, NoticeCode.qtyIncreased, {'item': item.code, 'qty': Fmt.qty(next)});
    }
    _addLine(TxLine(id: _newId(), item: item, quantity: qty, batch: batch, expiry: expiry));
    return _say(ScanTone.success, NoticeCode.itemAdded, {'item': item.code});
  }

  void _addLine(TxLine line) => state = state.copyWith(lines: [line, ...state.lines], selectedId: line.id);

  void _replaceLine(TxLine line) =>
      state = state.copyWith(lines: [for (final l in state.lines) l.id == line.id ? line : l]);

  Future<String?> _suggestBatch(Item item) async {
    final from = state.from!;
    final records = await ref.read(inventoryRepositoryProvider).stockInLocation(from.warehouseCode, from.binCode);
    final batches = records.where((r) => r.itemCode == item.code && r.batch != null && r.quantity > 0).toList()
      ..sort((a, b) => (a.expiry ?? DateTime(2100)).compareTo(b.expiry ?? DateTime(2100)));
    return batches.firstOrNull?.batch;
  }

  Future<double> _availableFor(Item item, {String? batch, String? serial}) =>
      ref.read(inventoryRepositoryProvider).available(item.code, state.from!, batch: batch, serial: serial);

  Future<void> _refreshAvailability() async {
    if (!kind.checksStock || state.from == null) return;
    final map = <String, double>{};
    for (final l in state.lines) {
      map[l.id] = await _availableFor(l.item, batch: l.batch, serial: l.serial);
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

  void setInfoMode(bool v) => state = state.copyWith(infoMode: v);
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
    final result = kind == TxKind.transferRequest
        ? await ref.read(transferRequestRepositoryProvider).create(draft, user: user)
        : await ref.read(transactionRepositoryProvider).post(draft, user: user);
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) {
      state = state.copyWith(
        lines: const [],
        clearSelection: true,
        scannedCodes: const {},
        available: const {},
        reference: '',
        remarks: '',
        notice: ScanNotice(ScanTone.info, NoticeCode.ready),
      );
    }
    return result;
  }
}

final txSessionProvider =
    NotifierProvider.autoDispose.family<TxSessionController, TxSessionState, TxKind>(TxSessionController.new);

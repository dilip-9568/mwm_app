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
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/transaction/pallet_scan.dart';
import '../../../shared/validation/validators.dart';

final openTransferRequestsProvider = FutureProvider.autoDispose<List<TransferRequest>>((ref) async {
  ref.watch(dataRevisionProvider);
  final all = await ref.watch(transferRequestRepositoryProvider).requests();
  return all.where((r) => r.status != RequestStatus.closed).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));
});

@immutable
class TfrState {
  const TfrState({
    required this.request,
    required this.items,
    required this.qty,
    required this.sourceBins,
    required this.available,
    required this.destination,
    this.destinationLocked = false,
    this.selected,
    this.notice,
    this.steps = const {},
  });

  final TransferRequest request;
  final Map<String, Item> items;
  final Map<int, double> qty;
  final Map<int, String> sourceBins;
  final Map<int, double> available;
  final LocationRef destination;
  final bool destinationLocked;
  final int? selected;
  final ScanNotice? notice;

  /// Line → the quantity on its last scanned label, which +/− steps by.
  final Map<int, double> steps;
  double stepOf(int lineNum) => steps[lineNum] ?? 1;

  List<TransferRequestLine> get openLines => request.lines.where((l) => l.openQty > 0).toList();
  double qtyOf(int lineNum) => qty[lineNum] ?? 0;
  double get totalNow => qty.values.fold(0, (s, q) => s + q);
  int get activeLines => qty.values.where((q) => q > 0).length;

  TfrState copyWith({
    Map<int, double>? qty,
    Map<int, String>? sourceBins,
    Map<int, double>? available,
    LocationRef? destination,
    bool? destinationLocked,
    int? selected,
    ScanNotice? notice,
    Map<int, double>? steps,
  }) =>
      TfrState(
        request: request,
        items: items,
        qty: qty ?? this.qty,
        sourceBins: sourceBins ?? this.sourceBins,
        available: available ?? this.available,
        destination: destination ?? this.destination,
        destinationLocked: destinationLocked ?? this.destinationLocked,
        selected: selected ?? this.selected,
        notice: notice ?? this.notice,
        steps: steps ?? this.steps,
      );
}

class TransferFromRequestController extends AsyncNotifier<TfrState> {
  TransferFromRequestController(this.docEntry);
  final int docEntry;

  @override
  Future<TfrState> build() async {
    _pallets.clear();
    final repo = ref.read(inventoryRepositoryProvider);
    final req = await ref.read(transferRequestRepositoryProvider).request(docEntry);
    final items = await repo.items(req.lines.map((l) => l.itemCode));
    final bins = <int, String>{};
    final avail = <int, double>{};
    for (final line in req.lines.where((l) => l.openQty > 0)) {
      final stock = (await repo.stockForItem(line.itemCode)).where((r) => r.warehouseCode == req.fromWarehouse);
      final byBin = <String, double>{};
      for (final r in stock) {
        byBin[r.binCode] = (byBin[r.binCode] ?? 0) + r.quantity;
      }
      if (byBin.isEmpty) continue;
      final best = byBin.entries.reduce((a, b) => a.value >= b.value ? a : b);
      bins[line.lineNum] = best.key;
      avail[line.lineNum] = best.value;
    }
    return TfrState(
      request: req,
      items: items,
      qty: const {},
      sourceBins: bins,
      available: avail,
      destination: LocationRef(req.toWarehouse),
      // No line is selected until the user taps one or scans an item.
      selected: null,
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
  }

  TfrState get _s => state.requireValue;
  void _emit(TfrState s) => state = AsyncData(s);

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
            _emit(_s.copyWith(destinationLocked: false));
            return _say(ScanTone.info, NoticeCode.locationUnlocked, {'location': loc.label});
          }
          // Any other bin replaces the locked one and is locked in its place.
          setDestination(loc);
          return ScanTone.success;
        }
        if (bin.warehouseCode == req.fromWarehouse && _s.selected != null) {
          await setSourceBin(_s.selected!, bin.code);
          return _say(ScanTone.success, NoticeCode.sourceSet, {'location': bin.code});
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

  Future<ScanTone> _scanPallet(ScanResolution res) async {
    final sscc = res.pallet!.sscc;
    if (_pallets.contains(sscc)) return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': sscc});
    final before = _s;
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
  }

  ScanTone _scanItem(ScanResolution res) {
    final item = res.item!;
    final lines = _s.openLines.where((l) => l.itemCode == item.code).toList();
    if (lines.isEmpty) return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': item.code});
    final line = lines.firstWhere((l) => _s.qtyOf(l.lineNum) < l.openQty, orElse: () => lines.first);
    final add = res.quantity ?? 1;
    final next = _s.qtyOf(line.lineNum) + add;
    if (next > line.openQty) {
      return _say(ScanTone.error, NoticeCode.exceedsOpen, {'item': item.code, 'open': Fmt.qty(line.openQty)});
    }
    final avail = _s.available[line.lineNum] ?? 0;
    if (next > avail) {
      return _say(ScanTone.error, NoticeCode.insufficientStock, {'item': item.code, 'available': Fmt.qty(avail)});
    }
    final pack = res.packQuantity;
    _emit(_s.copyWith(
      qty: {..._s.qty, line.lineNum: next},
      selected: line.lineNum,
      steps: pack == null ? null : {..._s.steps, line.lineNum: pack},
    ));
    if (next >= line.openQty) return _say(ScanTone.success, NoticeCode.lineComplete, {'item': item.code});
    return _say(ScanTone.success, NoticeCode.qtyIncreased, {'item': item.code, 'qty': Fmt.qty(next)});
  }

  void select(int lineNum) => _emit(_s.copyWith(selected: lineNum));

  void setQty(int lineNum, double q) {
    final line = _s.request.lines.firstWhere((l) => l.lineNum == lineNum);
    final cap = min(line.openQty, _s.available[lineNum] ?? 0);
    _emit(_s.copyWith(qty: {..._s.qty, lineNum: q.clamp(0, cap).toDouble()}, selected: lineNum));
  }

  Future<void> setSourceBin(int lineNum, String bin) async {
    final line = _s.request.lines.firstWhere((l) => l.lineNum == lineNum);
    final avail = await ref
        .read(inventoryRepositoryProvider)
        .available(line.itemCode, LocationRef(_s.request.fromWarehouse, bin));
    if (!ref.mounted) return;
    _emit(_s.copyWith(
      sourceBins: {..._s.sourceBins, lineNum: bin},
      available: {..._s.available, lineNum: avail},
      selected: lineNum,
    ));
  }

  void setDestination(LocationRef loc) => _emit(_s.copyWith(
        destination: loc,
        destinationLocked: true,
        notice: ScanNotice(ScanTone.success, NoticeCode.targetSet, {'location': loc.label}),
      ));

  void toggleLock() => _emit(_s.copyWith(destinationLocked: !_s.destinationLocked));

  /// "Remove all": resets every transfer quantity to zero.
  void clearAll() {
    _pallets.clear();
    _emit(_s.copyWith(qty: const {}, notice: ScanNotice(ScanTone.info, NoticeCode.listCleared)));
  }

  void fillAll() {
    final q = <int, double>{};
    for (final l in _s.openLines) {
      q[l.lineNum] = min(l.openQty, _s.available[l.lineNum] ?? 0);
    }
    _emit(_s.copyWith(qty: q));
  }

  List<ValidationIssue> validate() => DocumentValidators.transferFromRequest(
        _s.request,
        _s.qty,
        _s.available,
        hasBin: _s.destination.hasBin,
      );

  Future<PostingResult> post() async {
    final s = _s;
    final inputs = [
      for (final e in s.qty.entries.where((e) => e.value > 0))
        RequestTransferInput(lineNum: e.key, quantity: e.value, fromBin: s.sourceBins[e.key]!),
    ];
    final result = await ref.read(transferRequestRepositoryProvider).transferFromRequest(
          docEntry,
          s.destination.binCode!,
          inputs,
          user: ref.read(currentUserNameProvider),
        );
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) ref.invalidateSelf();
    return result;
  }
}

final transferFromRequestProvider = AsyncNotifierProvider.autoDispose
    .family<TransferFromRequestController, TfrState, int>(TransferFromRequestController.new);

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/scanner/scan_notice.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/transaction/pallet_scan.dart';
import '../../../shared/validation/validators.dart';

final deliverablePickListsProvider = FutureProvider.autoDispose<List<PickList>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(deliveryRepositoryProvider).deliverable();
});

@immutable
class DeliveryState {
  const DeliveryState({required this.pickList, required this.items, this.verified = const {}, this.selected, this.notice});

  final PickList pickList;
  final Map<String, Item> items;

  /// Line numbers checked by the user (tap or scan).
  final Set<int> verified;

  /// Line last verified or tapped; target of "Remove selected row".
  final int? selected;
  final ScanNotice? notice;

  List<PickLine> get deliverLines => pickList.lines.where((l) => l.pickedQty > 0).toList();

  /// The rows shown: one per saved pick with its own bin, batch or serial
  /// (old app). The rows of one line are checked together.
  List<(PickLine, SavedPick)> get rows => [
        for (final l in deliverLines)
          for (final p in l.savedPicks) (l, p),
      ];
  int get verifiedRows => rows.where((r) => verified.contains(r.$1.lineNum)).length;
  bool get allVerified => deliverLines.every((l) => verified.contains(l.lineNum));
  double get quantity => deliverLines.fold(0, (s, l) => s + l.pickedQty);

  DeliveryState copyWith({Set<int>? verified, int? selected, bool clearSelection = false, ScanNotice? notice}) =>
      DeliveryState(
        pickList: pickList,
        items: items,
        verified: verified ?? this.verified,
        selected: clearSelection ? null : (selected ?? this.selected),
        notice: notice ?? this.notice,
      );
}

class DeliveryController extends AsyncNotifier<DeliveryState> {
  DeliveryController(this.absEntry);
  final int absEntry;

  @override
  Future<DeliveryState> build() async {
    _pallets.clear();
    final pl = (await ref.read(pickListRepositoryProvider).pickList(absEntry)).forDelivery;
    final items = await ref.read(inventoryRepositoryProvider).items(pl.lines.map((l) => l.itemCode));
    return DeliveryState(pickList: pl, items: items, notice: ScanNotice(ScanTone.info, NoticeCode.ready));
  }

  DeliveryState get _s => state.requireValue;
  void _emit(DeliveryState s) => state = AsyncData(s);

  ScanTone _say(ScanTone tone, NoticeCode code, [Map<String, String> args = const {}]) {
    _emit(_s.copyWith(notice: ScanNotice(tone, code, args)));
    return tone;
  }

  Future<ScanTone> handleScan(String raw) async {
    final res = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!ref.mounted) return ScanTone.error;
    if (res.target == ScanTarget.unknown) return _say(ScanTone.error, res.unknownNotice, res.unknownArgs);
    if (res.target == ScanTarget.pallet) return _scanPallet(res);
    if (res.item == null) return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': res.code});
    return _verify(res);
  }

  /// NVEs taken in on this screen (legacy `_allreadyScannedNves`).
  final _pallets = <String>{};

  Future<ScanTone> _scanPallet(ScanResolution res) async {
    final sscc = res.pallet!.sscc;
    if (_pallets.contains(sscc)) return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': sscc});
    final before = _s;
    final tone = await scanPalletContents(
      res,
      scanLine: (line) async => _verify(line),
      notice: () => _s.notice,
      rollback: (keep) => _emit(before.copyWith(notice: keep)),
      say: _say,
      mounted: () => ref.mounted,
    );
    if (tone != ScanTone.error) _pallets.add(sscc);
    return tone;
  }

  /// An item scan: verifies the next unverified line of its item.
  ScanTone _verify(ScanResolution res) {
    final item = res.item!;
    final lines = _s.deliverLines.where((l) => l.itemCode == item.code).toList();
    if (lines.isEmpty) return _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': item.code});
    if (res.serial != null && !lines.any((l) => l.serials.contains(res.serial))) {
      return _say(ScanTone.error, NoticeCode.serialNotInSource, {'serial': res.serial!, 'location': 'OPKL $absEntry'});
    }
    // A line may hold several batches: any of them verifies it.
    if (res.batch != null && lines.every((l) => l.batches.isNotEmpty && !l.batches.contains(res.batch))) {
      return _say(ScanTone.error, NoticeCode.wrongBatch, {'expected': lines.expand((l) => l.batches).toSet().join(', ')});
    }
    final pending = lines.where((l) => !_s.verified.contains(l.lineNum)).firstOrNull;
    if (pending == null) return _say(ScanTone.info, NoticeCode.alreadyVerified, {'item': item.code});
    _emit(_s.copyWith(verified: {..._s.verified, pending.lineNum}, selected: pending.lineNum));
    if (_s.allVerified) return _say(ScanTone.success, NoticeCode.allComplete);
    return _say(ScanTone.success, NoticeCode.lineVerified, {'item': item.code});
  }

  void toggle(int lineNum) {
    final v = {..._s.verified};
    final adding = !v.contains(lineNum);
    adding ? v.add(lineNum) : v.remove(lineNum);
    _emit(_s.copyWith(verified: v, selected: adding ? lineNum : null, clearSelection: !adding && _s.selected == lineNum));
  }

  void verifyAll() => _emit(_s.copyWith(verified: {for (final l in _s.deliverLines) l.lineNum}));

  /// "Remove all": un-checks every verified line.
  void unverifyAll() {
    _pallets.clear();
    _emit(_s.copyWith(verified: const {}, clearSelection: true, notice: ScanNotice(ScanTone.info, NoticeCode.listCleared)));
  }

  /// "Remove selected row": un-checks the selected line.
  void unverify(int lineNum) {
    final line = _s.pickList.lines.firstWhere((l) => l.lineNum == lineNum);
    _emit(_s.copyWith(
      verified: {..._s.verified}..remove(lineNum),
      clearSelection: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': line.itemCode}),
    ));
  }

  List<ValidationIssue> validate() => DocumentValidators.delivery(_s.pickList, _s.verified);

  Future<PostingResult> post() async {
    final result = await ref.read(deliveryRepositoryProvider).postDelivery(absEntry, user: ref.read(currentUserNameProvider));
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) ref.invalidateSelf();
    return result;
  }
}

final deliveryControllerProvider =
    AsyncNotifierProvider.autoDispose.family<DeliveryController, DeliveryState, int>(DeliveryController.new);

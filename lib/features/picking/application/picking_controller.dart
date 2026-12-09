import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/scanner/scan_notice.dart';
import '../../../core/utilities/formatters.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/repositories/document_repositories.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';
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
    required this.serials,
    required this.bins,
    required this.current,
    this.binConfirmed = false,
    this.locked = false,
    this.unscannedQty = 0,
    this.notice,
  });

  final PickList pickList;
  final Map<String, Item> items;

  /// Quantity picked per line and source bin. A line can be picked from
  /// several bins: scanning another bin mid-line moves its next picks there.
  final Map<int, Map<String, double>> pickedByBin;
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
  final ScanNotice? notice;

  PickLine line(int lineNum) => pickList.lines.firstWhere((l) => l.lineNum == lineNum);
  PickLine? get currentLine => current == null ? null : line(current!);
  double pickedOf(int lineNum) => (pickedByBin[lineNum] ?? const {}).values.fold(0, (s, q) => s + q);

  /// Bins [lineNum] was picked from (quantity > 0), in scan order.
  Map<String, double> pickedBins(int lineNum) => {
        for (final e in (pickedByBin[lineNum] ?? const <String, double>{}).entries)
          if (e.value > 0) e.key: e.value,
      };
  bool isDone(PickLine l) => pickedOf(l.lineNum) >= l.requiredQty;
  int get doneLines => pickList.lines.where(isDone).length;
  double get progress => pickList.lines.isEmpty ? 0 : doneLines / pickList.lines.length;
  double get pickedTotal => picked.values.fold(0, (s, q) => s + q);
  bool get changed => pickList.lines.any((l) =>
      pickedOf(l.lineNum) != l.pickedQty || bins[l.lineNum] != l.binCode || pickedBins(l.lineNum).length > 1);

  PickingState copyWith({
    Map<int, Map<String, double>>? pickedByBin,
    Map<int, List<String>>? serials,
    Map<int, String>? bins,
    int? current,
    bool clearCurrent = false,
    bool? binConfirmed,
    bool? locked,
    double? unscannedQty,
    ScanNotice? notice,
  }) {
    final next = clearCurrent ? null : (current ?? this.current);
    return PickingState(
      pickList: pickList,
      items: items,
      pickedByBin: pickedByBin ?? this.pickedByBin,
      serials: serials ?? this.serials,
      bins: bins ?? this.bins,
      current: next,
      binConfirmed: binConfirmed ?? this.binConfirmed,
      locked: locked ?? this.locked,
      // Unscanned picks belong to the current line: another line starts at 0.
      unscannedQty: unscannedQty ?? (next == this.current ? this.unscannedQty : 0),
      notice: notice ?? this.notice,
    );
  }
}

class PickingController extends AsyncNotifier<PickingState> {
  PickingController(this.absEntry);
  final int absEntry;

  @override
  Future<PickingState> build() async {
    final pl = await ref.read(pickListRepositoryProvider).pickList(absEntry);
    final items = await ref.read(itemCatalogProvider.future);
    return PickingState(
      pickList: pl,
      items: items,
      pickedByBin: {for (final l in pl.lines) l.lineNum: {if (l.pickedQty > 0) l.binCode: l.pickedQty}},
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
        if (res.bin!.warehouseCode != _s.pickList.warehouseCode) {
          return _say(ScanTone.error, NoticeCode.wrongWarehouse, {'warehouse': _s.pickList.warehouseCode});
        }
        // Lock off, item scanned first: the bin scanned next is where those
        // items came from, so they move there.
        if (current != null && _s.unscannedQty > 0) {
          changeBin(current.lineNum, code);
          return ScanTone.success;
        }
        if (current != null && binOf(current.lineNum) == code) {
          _emit(_s.copyWith(binConfirmed: true));
          return _say(ScanTone.success, NoticeCode.binConfirmed, {'bin': code});
        }
        final other = _s.pickList.lines
            .where((l) => l.lineNum != current?.lineNum && !_s.isDone(l) && binOf(l.lineNum) == code)
            .firstOrNull;
        final midLine = current != null && !_s.isDone(current) && _s.pickedOf(current.lineNum) > 0;
        // A bin planned for another open line selects that line, unless the
        // picker is part-way through the current one.
        if (other != null && !midLine) {
          _emit(_s.copyWith(current: other.lineNum, binConfirmed: true));
          return _say(ScanTone.success, NoticeCode.binConfirmed, {'bin': code});
        }
        // Any other bin of the warehouse: the current line's next picks come
        // from there; what was picked so far stays on its own bin.
        if (current != null && !_s.isDone(current)) {
          changeBin(current.lineNum, code);
          return ScanTone.success;
        }
        if (other != null) {
          _emit(_s.copyWith(current: other.lineNum, binConfirmed: true));
          return _say(ScanTone.success, NoticeCode.binConfirmed, {'bin': code});
        }
        return _say(ScanTone.error, NoticeCode.wrongBin, {'expected': '-'});
      case ScanTarget.item:
      case ScanTarget.serial:
        return _pickItem(res);
      case ScanTarget.warehouse:
      case ScanTarget.pallet:
        return _say(ScanTone.error, NoticeCode.wrongBin, {'expected': current == null ? '-' : binOf(current.lineNum)});
      case ScanTarget.unknown:
        return _say(ScanTone.error, res.unknownNotice, {'code': res.code});
    }
  }

  ScanTone _pickItem(ScanResolution res) {
    final item = res.item!;
    var line = _s.currentLine;
    if (line == null || line.itemCode != item.code || _s.isDone(line)) {
      final match = _s.pickList.lines.where((l) => l.itemCode == item.code && !_s.isDone(l)).firstOrNull;
      if (match == null) {
        final any = _s.pickList.lines.any((l) => l.itemCode == item.code);
        return any
            ? _say(ScanTone.warning, NoticeCode.lineComplete, {'item': item.code})
            : _say(ScanTone.error, NoticeCode.itemNotOnDocument, {'item': item.code});
      }
      _emit(_s.copyWith(current: match.lineNum, binConfirmed: false));
      line = match;
    }
    final bin = binOf(line.lineNum);
    // Legacy rule: without a scanned bin the item comes from the line's
    // planned bin (SAP allocation, else the warehouse default bin). Only a
    // line with no bin at all waits for a bin scan.
    if (!_s.binConfirmed && bin.isEmpty) {
      return _say(ScanTone.warning, NoticeCode.rowLocationMissing, {'item': item.code});
    }
    if (line.batch != null && res.batch != null && res.batch != line.batch) {
      return _say(ScanTone.error, NoticeCode.wrongBatch, {'expected': line.batch!});
    }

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
    return _addPicked(line, qty);
  }

  ScanTone _addPicked(PickLine line, double qty) {
    final next = _s.pickedOf(line.lineNum) + qty;
    final bin = binOf(line.lineNum);
    final byBin = {...?_s.pickedByBin[line.lineNum]};
    byBin[bin] = (byBin[bin] ?? 0) + qty;
    // Lock off and no bin scanned: the pick waits for the bin scanned next.
    // A serial was already checked against its bin, so it never waits.
    final unscanned = !_s.locked && !_s.binConfirmed && !(_s.items[line.itemCode]?.isSerial ?? false);
    _emit(_s.copyWith(
      pickedByBin: {..._s.pickedByBin, line.lineNum: byBin},
      unscannedQty: unscanned ? _s.unscannedQty + qty : 0,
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

  /// Sets the line's total; the difference goes to (or comes off) its
  /// current bin, and other bins are cleared only if that is not enough.
  void setPicked(int lineNum, double qty) {
    final line = _s.line(lineNum);
    final clamped = qty.clamp(0, line.requiredQty).toDouble();
    final bin = binOf(lineNum);
    final others = {..._s.pickedBins(lineNum)}..remove(bin);
    final otherQty = others.values.fold(0.0, (s, q) => s + q);
    final byBin = clamped >= otherQty ? {...others, bin: clamped - otherQty} : {bin: clamped};
    // Lock off and no bin scanned: an entered quantity waits for its bin too.
    final waits = lineNum == _s.current && !_s.locked && !_s.binConfirmed;
    final unscanned = math.min(math.max(0.0, _s.unscannedQty + clamped - _s.pickedOf(lineNum)), byBin[bin] ?? 0.0);
    _emit(_s.copyWith(pickedByBin: {..._s.pickedByBin, lineNum: byBin}, unscannedQty: waits ? unscanned : null));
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
    final line = s.line(lineNum);
    _emit(s.copyWith(
      bins: {...s.bins, lineNum: bin},
      pickedByBin: {...s.pickedByBin, lineNum: byBin},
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
    final lock = !_s.locked;
    _emit(_s.copyWith(locked: lock, binConfirmed: lock, unscannedQty: 0));
  }

  void resetLine(int lineNum) => _emit(_s.copyWith(
        pickedByBin: {..._s.pickedByBin, lineNum: const {}},
        serials: {..._s.serials, lineNum: const []},
        unscannedQty: lineNum == _s.current ? 0 : null,
        notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': _s.line(lineNum).itemCode}),
      ));

  /// "Remove all": clears every picked quantity and serial on this list.
  void resetAll() => _emit(_s.copyWith(
        pickedByBin: {for (final l in _s.pickList.lines) l.lineNum: const {}},
        serials: {for (final l in _s.pickList.lines) l.lineNum: const []},
        unscannedQty: 0,
        notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
      ));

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
          serials: s.serials[l.lineNum] ?? const [],
        ),
    ];
    final result = await ref.read(pickListRepositoryProvider).savePick(absEntry, picks, user: ref.read(currentUserNameProvider));
    ref.read(dataRevisionProvider.notifier).bump();
    if (ref.mounted) ref.invalidateSelf();
    return result;
  }
}

final pickingControllerProvider =
    AsyncNotifierProvider.autoDispose.family<PickingController, PickingState, int>(PickingController.new);

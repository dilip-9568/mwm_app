import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/scanner/scan_notice.dart';
import '../../../core/utilities/formatters.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';

final countingsProvider = FutureProvider.autoDispose<List<InventoryCounting>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(countingRepositoryProvider).countings();
});

final countingProvider = FutureProvider.autoDispose.family<InventoryCounting, int>((ref, docEntry) {
  ref.watch(dataRevisionProvider);
  return ref.watch(countingRepositoryProvider).counting(docEntry);
});

/// Closes a counting document (posts differences).
Future<PostingResult> completeCounting(WidgetRef ref, int docEntry) async {
  final result =
      await ref.read(countingRepositoryProvider).complete(docEntry, user: ref.read(currentUserNameProvider));
  ref.read(dataRevisionProvider.notifier).bump();
  return result;
}

@immutable
class BinCountState {
  const BinCountState({
    required this.counting,
    required this.bin,
    required this.items,
    required this.lines,
    required this.counts,
    this.unexpected = const [],
    this.blind = false,
    this.notice,
  });

  final InventoryCounting counting;
  final String bin;
  final Map<String, Item> items;

  /// Expected lines in this bin.
  final List<CountLine> lines;

  /// Line number → counted quantity (null = not counted yet).
  final Map<int, double?> counts;

  /// Items found in the bin that were not expected.
  final List<CountLine> unexpected;

  /// Hide expected quantities to avoid biased counting.
  final bool blind;
  final ScanNotice? notice;

  int get countedLines => counts.values.where((c) => c != null).length + unexpected.length;
  int get totalLines => lines.length + unexpected.length;

  BinCountState copyWith({
    Map<int, double?>? counts,
    List<CountLine>? unexpected,
    bool? blind,
    ScanNotice? notice,
  }) =>
      BinCountState(
        counting: counting,
        bin: bin,
        items: items,
        lines: lines,
        counts: counts ?? this.counts,
        unexpected: unexpected ?? this.unexpected,
        blind: blind ?? this.blind,
        notice: notice ?? this.notice,
      );
}

class BinCountController extends AsyncNotifier<BinCountState> {
  BinCountController(this.arg);
  final (int, String) arg;

  @override
  Future<BinCountState> build() async {
    final (docEntry, bin) = arg;
    final counting = await ref.read(countingRepositoryProvider).counting(docEntry);
    final items = await ref.read(itemCatalogProvider.future);
    final lines = counting.lines.where((l) => l.binCode == bin && !l.unexpected).toList();
    return BinCountState(
      counting: counting,
      bin: bin,
      items: items,
      lines: lines,
      counts: {for (final l in lines) l.lineNum: l.countedQty},
      unexpected: counting.lines.where((l) => l.binCode == bin && l.unexpected).toList(),
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
  }

  BinCountState get _s => state.requireValue;
  void _emit(BinCountState s) => state = AsyncData(s);

  ScanTone _say(ScanTone tone, NoticeCode code, [Map<String, String> args = const {}]) {
    _emit(_s.copyWith(notice: ScanNotice(tone, code, args)));
    return tone;
  }

  Future<ScanTone> handleScan(String raw) async {
    final res = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!ref.mounted) return ScanTone.error;
    switch (res.target) {
      case ScanTarget.bin:
        if (res.bin!.code == _s.bin) return _say(ScanTone.info, NoticeCode.binConfirmed, {'bin': _s.bin});
        return _say(ScanTone.error, NoticeCode.wrongBin, {'expected': _s.bin});
      case ScanTarget.item:
      case ScanTarget.serial:
        return _count(res);
      case ScanTarget.warehouse:
      case ScanTarget.pallet:
        return _say(ScanTone.error, NoticeCode.wrongBin, {'expected': _s.bin});
      case ScanTarget.unknown:
        return _say(ScanTone.error, NoticeCode.unknownBarcode, {'code': res.code});
    }
  }

  ScanTone _count(ScanResolution res) {
    final item = res.item!;
    final qty = res.quantity ?? 1;
    final match = _s.lines
        .where((l) => l.itemCode == item.code && (res.batch == null || l.batch == null || l.batch == res.batch))
        .firstOrNull;
    if (match != null) {
      final next = (_s.counts[match.lineNum] ?? 0) + qty;
      _emit(_s.copyWith(counts: {..._s.counts, match.lineNum: next}));
      return _say(ScanTone.success, NoticeCode.counted, {'item': item.code, 'qty': Fmt.qty(next)});
    }
    final existing = _s.unexpected.indexWhere((l) => l.itemCode == item.code && l.batch == res.batch);
    if (existing >= 0) {
      final u = _s.unexpected[existing];
      final next = (u.countedQty ?? 0) + qty;
      final list = [..._s.unexpected]..[existing] = u.copyWith(countedQty: next);
      _emit(_s.copyWith(unexpected: list));
      return _say(ScanTone.warning, NoticeCode.counted, {'item': item.code, 'qty': Fmt.qty(next)});
    }
    _emit(_s.copyWith(unexpected: [
      ..._s.unexpected,
      CountLine(
        lineNum: -(_s.unexpected.length + 1),
        itemCode: item.code,
        binCode: _s.bin,
        expectedQty: 0,
        countedQty: qty,
        batch: res.batch,
        unexpected: true,
      ),
    ]));
    return _say(ScanTone.warning, NoticeCode.unexpectedItem, {'item': item.code});
  }

  void setCount(int lineNum, double qty) {
    if (lineNum < 0) {
      final list = [
        for (final u in _s.unexpected) u.lineNum == lineNum ? u.copyWith(countedQty: qty) : u,
      ];
      _emit(_s.copyWith(unexpected: list));
    } else {
      _emit(_s.copyWith(counts: {..._s.counts, lineNum: qty}));
    }
  }

  void clearCount(int lineNum) {
    if (lineNum < 0) {
      _emit(_s.copyWith(unexpected: _s.unexpected.where((u) => u.lineNum != lineNum).toList()));
    } else {
      _emit(_s.copyWith(counts: {..._s.counts, lineNum: null}));
    }
  }

  void toggleBlind() => _emit(_s.copyWith(blind: !_s.blind));

  /// Saves the bin; uncounted lines are recorded as zero.
  Future<void> save() async {
    final s = _s;
    final counts = {for (final l in s.lines) l.lineNum: s.counts[l.lineNum] ?? 0.0};
    final newUnexpected = s.unexpected.where((u) => u.lineNum < 0).toList();
    await ref.read(countingRepositoryProvider).saveBinCount(s.counting.docEntry, s.bin, counts, newUnexpected);
    ref.read(dataRevisionProvider.notifier).bump();
  }
}

final binCountProvider =
    AsyncNotifierProvider.autoDispose.family<BinCountController, BinCountState, (int, String)>(BinCountController.new);

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/scanner/scan_notice.dart';
import '../../../core/utilities/formatters.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/repositories/document_repositories.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/transaction/pallet_scan.dart';

final countingsProvider = FutureProvider.autoDispose<List<InventoryCounting>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(countingRepositoryProvider).countings();
});

final countingProvider = FutureProvider.autoDispose.family<InventoryCounting, int>((ref, docEntry) {
  ref.watch(dataRevisionProvider);
  return ref.watch(countingRepositoryProvider).counting(docEntry);
});

/// Whether [bin] is locked in SAP now. It may have been set to zero there, to
/// be counted again, since [known] was read.
Future<bool> isStillLocked(CountingRepository repository, InventoryCounting known, String bin) async {
  if (!known.isLocked(bin)) return false;
  try {
    return (await repository.counting(known.docEntry)).isLocked(bin);
  } catch (_) {
    return true;
  }
}

/// Quantities added up per unit, e.g. "60 Kg · 3 Each".
String totalByUnit(Iterable<(String itemCode, double quantity)> counts, Map<String, Item> items) {
  final totals = <String, double>{};
  for (final (code, qty) in counts) {
    final uom = items[code]?.uom ?? '';
    totals[uom] = (totals[uom] ?? 0) + qty;
  }
  if (totals.isEmpty) return '0';
  return [for (final e in totals.entries) '${Fmt.qty(e.value)} ${e.key}'.trim()].join(' · ');
}

/// Where a row comes from. Only a scan stands for one container.
enum CountSource { saved, scanned, typed }

/// One scan (or one typed count), its own row as in the old app: its batch or
/// serial and quantity. Changing or removing it never touches another row.
@immutable
class CountRow {
  const CountRow({
    required this.id,
    required this.lineNum,
    required this.itemCode,
    required this.quantity,
    this.batch,
    this.serial,
    this.expiry,
    this.step = 1,
    this.source = CountSource.scanned,
  });

  final int id;

  /// The counting line it belongs to; negative for an item the document does
  /// not list (all rows of that item share the number).
  final int lineNum;
  final String itemCode;
  final double quantity;
  final String? batch;
  final String? serial;
  final DateTime? expiry;

  /// What +/− steps by: the scanned label's quantity, else 1.
  final double step;
  final CountSource source;

  CountRow withQuantity(double quantity) => CountRow(
        id: id,
        lineNum: lineNum,
        itemCode: itemCode,
        quantity: quantity,
        batch: batch,
        serial: serial,
        expiry: expiry,
        step: step,
        source: source,
      );
}

/// The rows of one item and batch (or serial), shown as one card:
/// "60 Kg (3)" for three containers.
@immutable
class CountGroup {
  const CountGroup(this.rows);

  /// Never empty, oldest first.
  final List<CountRow> rows;

  int get lineNum => rows.first.lineNum;
  String get itemCode => rows.first.itemCode;
  String? get batch => rows.first.batch;
  String? get serial => rows.first.serial;
  DateTime? get expiry => rows.map((r) => r.expiry).nonNulls.firstOrNull;
  double get quantity => rows.fold(0, (s, r) => s + r.quantity);
  String get id => '$lineNum/${batch ?? ''}/${serial ?? ''}';

  /// What − takes off: a container, or what is left of the latest one.
  double get step => rows.last.quantity < rows.last.step ? rows.last.quantity : rows.last.step;

  /// Containers scanned. Null when part of the quantity was saved earlier or
  /// typed: SAP holds the quantity only, not from how many containers.
  int? get containers => rows.every((r) => r.source == CountSource.scanned) ? rows.length : null;
}

@immutable
class BinCountState {
  const BinCountState({
    required this.counting,
    required this.bin,
    required this.items,
    required this.lines,
    this.rows = const [],
    this.zeros = const {},
    this.binConfirmed = false,
    this.fromZero = false,
    this.blind = false,
    this.selected,
    this.selectedRow,
    this.notice,
  });

  final InventoryCounting counting;
  final String bin;
  final Map<String, Item> items;

  /// The document's lines in this bin.
  final List<CountLine> lines;

  /// Everything counted in this bin, oldest first: what SAP already holds,
  /// then the scans.
  final List<CountRow> rows;

  /// Lines counted as 0, which have no row.
  final Set<int> zeros;

  /// The bin's label was scanned. Until then nothing is counted.
  final bool binConfirmed;

  /// SAP holds only zeros for this bin (see [InventoryCounting.isZero]):
  /// it is counted like a new one, and [lines] do not carry the zeros.
  final bool fromZero;

  /// Hide expected quantities to avoid biased counting.
  final bool blind;

  /// Line last counted or tapped.
  final int? selected;

  /// Row last scanned or tapped; target of "Remove selected row".
  final int? selectedRow;
  final ScanNotice? notice;

  Iterable<CountRow> rowsOf(int lineNum) => rows.where((r) => r.lineNum == lineNum);
  CountRow? row(int? id) => rows.where((r) => r.id == id).firstOrNull;

  /// Counted quantity of a line over all its rows; null = not counted yet.
  double? countedOf(int lineNum) {
    final own = rowsOf(lineNum);
    if (own.isEmpty) return zeros.contains(lineNum) ? 0 : null;
    return own.fold<double>(0, (s, r) => s + r.quantity);
  }

  /// Items found in the bin that the document does not list, one per item.
  List<CountLine> get found => [
        for (final n in {for (final r in rows) if (r.lineNum < 0) r.lineNum})
          CountLine(
            lineNum: n,
            itemCode: rowsOf(n).first.itemCode,
            binCode: bin,
            expectedQty: 0,
            countedQty: countedOf(n),
            unexpected: true,
          ),
      ];

  int get unexpectedCount => lines.where((l) => l.unexpected).length + found.length;
  int get countedLines => lines.where((l) => countedOf(l.lineNum) != null).length + found.length;
  int get totalLines => lines.length + found.length;

  /// [rows] by item and batch, the one scanned last at the end.
  List<CountGroup> get groups {
    final byKey = <(int, String?, String?), List<CountRow>>{};
    for (final r in rows) {
      final key = (r.lineNum, r.batch, r.serial);
      byKey[key] = [...?byKey.remove(key), r];
    }
    return [for (final g in byKey.values) CountGroup(g)];
  }

  /// Everything counted in this bin, per unit.
  String get total => totalByUnit(rows.map((r) => (r.itemCode, r.quantity)), items);

  /// Counted already: nothing of it is shown or changed here.
  bool get locked => counting.isLocked(bin);

  /// SAP already holds a count of part of this bin; new scans are added.
  bool get partCounted => !locked && lines.any((l) => l.isCounted);

  /// Saved like this, the bin is locked.
  bool get locksOnSave => rows.isNotEmpty && lines.every((l) => countedOf(l.lineNum) != null);

  /// The count differs from what SAP holds, so leaving would lose it.
  bool get dirty {
    for (final l in lines) {
      final now = countedOf(l.lineNum);
      if ((now == null) != (l.countedQty == null) || !_near(now ?? 0, l.countedQty ?? 0)) return true;
      final batches = <String, double>{};
      final serials = <String>{};
      for (final r in rowsOf(l.lineNum)) {
        if (r.batch case final b?) batches[b] = (batches[b] ?? 0) + r.quantity;
        if (r.serial case final n?) serials.add(n);
      }
      if (!setEquals(serials, l.serials.toSet())) return true;
      if ({...batches.keys, ...l.batches.keys}.any((b) => !_near(batches[b] ?? 0, l.batches[b] ?? 0))) return true;
    }
    return rows.any((r) => r.lineNum < 0);
  }

  static bool _near(double a, double b) => (a - b).abs() < 1e-6;

  /// Something is counted, or a count SAP holds was removed.
  bool get canSave => countedLines > 0 || lines.any((l) => l.isCounted);

  BinCountState copyWith({
    Map<String, Item>? items,
    List<CountRow>? rows,
    Set<int>? zeros,
    bool? binConfirmed,
    bool? blind,
    int? selected,
    int? selectedRow,
    bool clearSelection = false,
    bool clearSelectedRow = false,
    ScanNotice? notice,
  }) =>
      BinCountState(
        counting: counting,
        bin: bin,
        items: items ?? this.items,
        lines: lines,
        rows: rows ?? this.rows,
        zeros: zeros ?? this.zeros,
        binConfirmed: binConfirmed ?? this.binConfirmed,
        fromZero: fromZero,
        blind: blind ?? this.blind,
        selected: clearSelection ? null : (selected ?? this.selected),
        selectedRow: clearSelection || clearSelectedRow ? null : (selectedRow ?? this.selectedRow),
        notice: notice ?? this.notice,
      );
}

class BinCountController extends AsyncNotifier<BinCountState> {
  BinCountController(this.arg);
  final (int, String) arg;
  int _seq = 0;

  /// The bin's label was scanned, here or to open this screen.
  bool _confirmed = false;

  /// A save failed. SAP may hold part of it, or all.
  bool _failed = false;

  /// Another bin of the document, scanned here: the page moves on to it.
  String? _nextBin;

  String? takeNextBin() {
    final next = _nextBin;
    _nextBin = null;
    return next;
  }

  void confirmBin() {
    _confirmed = true;
    if (state.hasValue) _emit(_s.copyWith(binConfirmed: true));
  }

  @override
  Future<BinCountState> build() async {
    _pallets.clear();
    final (docEntry, bin) = arg;
    final counting = await ref.read(countingRepositoryProvider).counting(docEntry);
    final items = await ref.read(inventoryRepositoryProvider).items(counting.lines.map((l) => l.itemCode));
    final fromZero = counting.isZero(bin);
    final lines = [
      for (final l in counting.lines)
        if (l.binCode == bin)
          fromZero
              ? CountLine(lineNum: l.lineNum, itemCode: l.itemCode, binCode: bin, expectedQty: l.expectedQty)
              : l,
    ];
    return BinCountState(
      counting: counting,
      bin: bin,
      items: items,
      lines: lines,
      rows: [for (final l in lines) ..._savedRows(l)],
      zeros: {for (final l in lines) if (l.countedQty == 0) l.lineNum},
      // A warehouse without bins has no bin label to scan.
      binConfirmed: _confirmed || bin == counting.warehouseCode,
      fromZero: fromZero,
      notice: ScanNotice(ScanTone.info, NoticeCode.ready),
    );
  }

  /// What SAP already holds for [l], as in the old app: one row per batch or
  /// serial, and one for a quantity saved without either.
  List<CountRow> _savedRows(CountLine l) {
    CountRow row(double qty, {String? batch, String? serial}) => CountRow(
        id: ++_seq,
        lineNum: l.lineNum,
        itemCode: l.itemCode,
        quantity: qty,
        batch: batch,
        serial: serial,
        source: CountSource.saved);
    if (l.countedQty == null) return const [];
    final out = [
      for (final s in l.serials) row(1, serial: s),
      for (final b in l.batches.entries) row(b.value, batch: b.key),
    ];
    final left = l.countedQty! - out.fold<double>(0, (s, r) => s + r.quantity);
    return [...out, if (left > 1e-9) row(left)];
  }

  BinCountState get _s => state.requireValue;
  void _emit(BinCountState s) => state = AsyncData(s);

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
    // A warehouse without bins is counted under its own code.
    final location = res.bin?.code ?? (res.target == ScanTarget.warehouse ? res.warehouse?.code : null);
    switch (res.target) {
      case ScanTarget.bin:
      case ScanTarget.warehouse:
        if (location == _s.bin) {
          confirmBin();
          return _say(ScanTone.success, NoticeCode.binConfirmed, {'bin': _s.bin});
        }
        final locked =
            location != null && await isStillLocked(ref.read(countingRepositoryProvider), _s.counting, location);
        if (!ref.mounted) return ScanTone.error;
        if (locked) {
          return _say(ScanTone.error, NoticeCode.binCounted, {'bin': location});
        }
        if (_s.counting.bins.contains(location)) {
          _nextBin = location;
          return ScanTone.info;
        }
        return _say(ScanTone.error, NoticeCode.wrongBin, {'expected': _s.bin});
      case ScanTarget.item:
      case ScanTarget.serial:
      case ScanTarget.pallet:
        if (!_s.binConfirmed) return sayBinFirst(res.item?.code ?? res.code);
        return res.target == ScanTarget.pallet ? _scanPallet(res) : _count(res);
      case ScanTarget.unknown:
        return _say(ScanTone.error, res.unknownNotice, res.unknownArgs);
    }
  }

  ScanTone sayBinFirst(String itemCode) => _say(ScanTone.error, NoticeCode.scanBinFirst, {'item': itemCode});

  /// NVEs taken in on this screen (legacy `_allreadyScannedNves`) and their
  /// rows. Once all of them are removed, the NVE can be scanned again.
  final _pallets = <String, Set<int>>{};

  Future<ScanTone> _scanPallet(ScanResolution res) async {
    final sscc = res.pallet!.sscc;
    if (_pallets[sscc]?.any((id) => _s.row(id) != null) ?? false) return _say(ScanTone.warning, NoticeCode.duplicateBarcode, {'code': sscc});
    final before = _s;
    final tone = await scanPalletContents(
      res,
      scanLine: (line) async => _count(line),
      notice: () => _s.notice,
      rollback: (keep) => _emit(before.copyWith(notice: keep)),
      say: _say,
      mounted: () => ref.mounted,
    );
    if (tone != ScanTone.error) {
      final known = {for (final r in before.rows) r.id};
      _pallets[sscc] = {for (final r in _s.rows) if (!known.contains(r.id)) r.id};
    }
    return tone;
  }

  ScanTone _count(ScanResolution res) {
    final item = res.item!;
    // As in the old app, each scan names its own batch or serial.
    final batch = item.isBatch ? res.batch : null;
    final serial = item.isSerial ? res.serial : null;
    if (item.isBatch && batch == null) return _say(ScanTone.error, NoticeCode.batchRequired, {'item': item.code});
    if (item.isSerial) {
      if (serial == null) return _say(ScanTone.warning, NoticeCode.serialRequired, {'item': item.code});
      if (_s.rows.any((r) => r.itemCode == item.code && r.serial == serial)) {
        return _say(ScanTone.error, NoticeCode.duplicateSerial, {'serial': serial});
      }
    }
    final own = _s.lines.where((l) => l.itemCode == item.code);
    final line = own.where((l) => _s.rowsOf(l.lineNum).any((r) => r.batch == batch)).firstOrNull ?? own.firstOrNull;
    final earlier = _s.rows.where((r) => r.lineNum < 0 && r.itemCode == item.code).firstOrNull;
    final lineNum = line?.lineNum ?? earlier?.lineNum ?? _nextFound();
    _addRow(CountRow(
      id: ++_seq,
      lineNum: lineNum,
      itemCode: item.code,
      quantity: item.isSerial ? 1 : (res.quantity ?? 1),
      batch: batch,
      serial: serial,
      expiry: batch == null ? null : res.expiry,
      step: res.packQuantity ?? 1,
    ));
    _emit(_s.copyWith(items: {..._s.items, item.code: item}));
    if (line == null && earlier == null) {
      return _say(ScanTone.warning, NoticeCode.unexpectedItem, {'item': item.code});
    }
    return _say(line == null ? ScanTone.warning : ScanTone.success, NoticeCode.counted,
        {'item': item.code, 'qty': Fmt.qty(_s.countedOf(lineNum)!)});
  }

  /// Number for the next item the document does not list.
  int _nextFound() => _s.rows.fold(0, (m, r) => r.lineNum < m ? r.lineNum : m) - 1;

  void _addRow(CountRow row) => _emit(_s.copyWith(
        rows: [..._s.rows, row],
        zeros: {..._s.zeros}..remove(row.lineNum),
        selected: row.lineNum,
        selectedRow: row.id,
      ));

  /// Every row of a batch- or serial-managed item names its batch or serial,
  /// so it is scanned, not typed; its rows can be changed.
  bool needsScan(String itemCode) {
    final item = _s.items[itemCode];
    return item != null && (item.isBatch || item.isSerial);
  }

  void sayScanRequired(String itemCode) {
    final serial = _s.items[itemCode]?.isSerial ?? false;
    _say(ScanTone.warning, serial ? NoticeCode.serialRequired : NoticeCode.batchRequired, {'item': itemCode});
  }

  /// The count typed on a line not counted yet: a row of its own, or a count
  /// of 0.
  void addEntered(int lineNum, double qty) {
    final line = _s.lines.where((l) => l.lineNum == lineNum).firstOrNull;
    if (line == null || _s.rowsOf(lineNum).isNotEmpty) return;
    if (qty <= 0) {
      _emit(_s.copyWith(zeros: {..._s.zeros, lineNum}, selected: lineNum, clearSelectedRow: true));
    } else if (!needsScan(line.itemCode)) {
      _addRow(CountRow(id: ++_seq, lineNum: lineNum, itemCode: line.itemCode, quantity: qty, source: CountSource.typed));
    }
  }

  /// Changes one row, up or down; all other rows stay. 0 removes it.
  void setRowQty(int id, double qty) {
    final row = _s.row(id);
    if (row == null) return;
    if (qty <= 0) return removeRow(id);
    if (row.serial != null) return;
    _emit(_s.copyWith(
      rows: [for (final r in _s.rows) r.id == id ? row.withQuantity(qty) : r],
      selected: row.lineNum,
      selectedRow: id,
    ));
  }

  /// + on a card: one more container like the latest scan. A quantity that was
  /// typed, or saved earlier, is raised instead. The card keeps its place.
  void addOne(CountGroup g) {
    final last = g.rows.last;
    if (last.serial != null) return;
    if (last.source != CountSource.scanned || last.quantity > last.step + 1e-9) {
      return setRowQty(last.id, _round(last.quantity + last.step));
    }
    final row = CountRow(
      id: ++_seq,
      lineNum: last.lineNum,
      itemCode: last.itemCode,
      quantity: last.step,
      batch: last.batch,
      expiry: last.expiry,
      step: last.step,
    );
    _emit(_s.copyWith(
      rows: [for (final r in _s.rows) ...[r, if (r.id == last.id) row]],
      selected: row.lineNum,
      selectedRow: row.id,
    ));
  }

  /// − on a card: the latest container goes, the scans before it stay. The
  /// only one left is not taken away; that is what removing the card is for.
  void takeOne(CountGroup g) {
    final last = g.rows.last;
    if (last.serial != null) return;
    if (last.quantity > last.step + 1e-9) return setRowQty(last.id, _round(last.quantity - last.step));
    if (g.rows.length < 2) return;
    // The scan before it moves up to its place, and so the card stays there.
    final before = g.rows[g.rows.length - 2];
    _emit(_s.copyWith(
      rows: [
        for (final r in _s.rows)
          if (r.id != before.id) r.id == last.id ? before : r,
      ],
      selected: before.lineNum,
      selectedRow: before.id,
    ));
  }

  /// To the 3 decimals quantities have, so 0.1 + 0.2 lands on 0.3.
  static double _round(double v) => (v * 1000).roundToDouble() / 1000;

  void removeRow(int id) => removeRows([id]);

  void removeRows(Iterable<int> ids) {
    final gone = ids.toSet();
    final row = _s.rows.where((r) => gone.contains(r.id)).firstOrNull;
    if (row == null) return;
    _emit(_s.copyWith(
      rows: [for (final r in _s.rows) if (!gone.contains(r.id)) r],
      clearSelection: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.lineRemoved, {'item': row.itemCode}),
    ));
  }

  /// Makes a line not counted again: removes every row of it.
  void clearCount(int lineNum) => _emit(_s.copyWith(
        rows: [for (final r in _s.rows) if (r.lineNum != lineNum) r],
        zeros: {..._s.zeros}..remove(lineNum),
        clearSelection: true,
      ));

  void select(int lineNum) => _emit(_s.copyWith(selected: lineNum, clearSelectedRow: true));
  void selectRow(int id) => _emit(_s.copyWith(selected: _s.row(id)?.lineNum, selectedRow: id));

  /// "Remove all": discards every count of this bin.
  void clearAll() {
    _pallets.clear();
    _emit(_s.copyWith(
      rows: const [],
      zeros: const {},
      clearSelection: true,
      notice: ScanNotice(ScanTone.info, NoticeCode.listCleared),
    ));
  }

  void toggleBlind() => _emit(_s.copyWith(blind: !_s.blind));

  /// Saves the bin: one count per line with the quantity of each batch, and
  /// a new line per item the document does not list. Lines not counted are
  /// left out: saved as 0 they would read as counted, and posting would write
  /// their stock off. One whose saved count was removed is taken back, and so
  /// is a zero that was not counted again.
  Future<void> save() async {
    final s = _s;
    CountInput input(CountLine l) {
      final batches = <String, double>{};
      final expiry = <String, DateTime>{};
      for (final r in s.rowsOf(l.lineNum)) {
        if (r.batch case final b?) {
          batches[b] = (batches[b] ?? 0) + r.quantity;
          if (r.expiry != null) expiry[b] ??= r.expiry!;
        }
      }
      return CountInput(
        lineNum: l.lineNum < 0 ? null : l.lineNum,
        itemCode: l.itemCode,
        quantity: s.countedOf(l.lineNum),
        batches: batches,
        expiry: expiry,
        serials: [for (final r in s.rowsOf(l.lineNum)) ?r.serial],
      );
    }

    final counts = [
      for (final l in [...s.lines, ...s.found])
        if (s.countedOf(l.lineNum) != null || l.isCounted || s.fromZero) input(l),
    ];
    try {
      await ref.read(countingRepositoryProvider).saveBinCount(s.counting.docEntry, s.bin, counts, retry: _failed);
    } on BinCountedException {
      rethrow;
    } catch (_) {
      _failed = true;
      rethrow;
    }
    ref.read(dataRevisionProvider.notifier).bump();
  }
}

final binCountProvider =
    AsyncNotifierProvider.autoDispose.family<BinCountController, BinCountState, (int, String)>(BinCountController.new);

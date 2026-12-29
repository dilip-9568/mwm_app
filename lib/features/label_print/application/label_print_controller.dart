import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/printing/item_label.dart';
import '../../../core/printing/label_drawing.dart';
import '../../../core/scanner/barcode_parser.dart';
import '../../../core/scanner/scan_notice.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/label_printing.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/models/stock.dart';
import '../../../shared/repositories/label_print_repository.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';

/// Form of the label printing screen, mirroring the SAP B1 "Select Params"
/// dialog: Item · Batch · Quantity · Expiry YYMMDD.
@immutable
class LabelPrintState {
  const LabelPrintState({
    this.item,
    this.batch = '',
    this.qtyText = '1',
    this.expiryText = '',
    this.copies = 1,
    this.notice,
    this.printing = false,
    this.lastJob,
    this.revision = 0,
  });

  final Item? item;
  final String batch;

  /// As typed; `,` is accepted as decimal separator.
  final String qtyText;

  /// `YYMMDD` as typed, empty for no expiry.
  final String expiryText;
  final int copies;
  final ScanNotice? notice;
  final bool printing;
  final PrintJobResult? lastJob;

  /// Bumped whenever the fields are filled from outside the text fields
  /// (scan, batch master, clear), so the page rewrites its controllers.
  final int revision;

  double get quantity => double.tryParse(qtyText.trim().replaceAll(',', '.')) ?? 0;

  /// Parsed expiry; null when empty or invalid.
  DateTime? get expiry => parseYymmdd(expiryText);

  bool get expiryInvalid => expiryText.trim().isNotEmpty && expiry == null;

  ItemLabel? get label {
    final i = item;
    if (i == null) return null;
    return ItemLabel(
      itemCode: i.code,
      batch: i.isBatch ? batch : null,
      quantity: quantity,
      byWeight: isWeightItem(i),
      expiry: expiry,
      batchRequired: i.isBatch,
    );
  }

  List<LabelIssue> get issues => label?.issues ?? const [LabelIssue.itemMissing];

  bool get canPrint => issues.isEmpty && !expiryInvalid && !printing;

  static bool isWeightItem(Item i) => i.uom.toLowerCase() == 'kg';

  /// Strict `YYMMDD` (day 00 = last day of month, as in GS1).
  static DateTime? parseYymmdd(String text) {
    final t = text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(t)) return null;
    final d = BarcodeParser.parseGs1Date(t);
    if (d == null) return null;
    final day = int.parse(t.substring(4));
    // Reject 310231 & co. – DateTime would roll them into the next month.
    if (day != 0 && d.day != day) return null;
    return d;
  }

  LabelPrintState copyWith({
    Item? item,
    String? batch,
    String? qtyText,
    String? expiryText,
    int? copies,
    ScanNotice? notice,
    bool? printing,
    PrintJobResult? lastJob,
    bool external = false,
  }) =>
      LabelPrintState(
        item: item ?? this.item,
        batch: batch ?? this.batch,
        qtyText: qtyText ?? this.qtyText,
        expiryText: expiryText ?? this.expiryText,
        copies: copies ?? this.copies,
        notice: notice ?? this.notice,
        printing: printing ?? this.printing,
        lastJob: lastJob ?? this.lastJob,
        revision: external ? revision + 1 : revision,
      );
}

/// Outcome of [LabelPrintController.print].
sealed class PrintOutcome {
  const PrintOutcome();
}

class PrintDone extends PrintOutcome {
  const PrintDone(this.job);
  final PrintJobResult job;
}

class PrintBlocked extends PrintOutcome {
  const PrintBlocked();
}

class PrintFailed extends PrintOutcome {
  const PrintFailed(this.printer, this.failure);
  final LabelPrinter printer;
  final PrintFailure failure;
}

class LabelPrintController extends Notifier<LabelPrintState> {
  @override
  LabelPrintState build() => LabelPrintState(notice: ScanNotice(ScanTone.info, NoticeCode.ready));

  /// Scan of an item barcode or an item label (reprint): fills item and
  /// whatever the label carries; batch expiry falls back to the batch master.
  Future<ScanTone> lookup(String raw) async {
    final res = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!ref.mounted) return ScanTone.error;
    final item = res.item;
    if (item == null) {
      final unknown = res.target == ScanTarget.unknown;
      state = state.copyWith(
        notice: unknown
            ? ScanNotice(ScanTone.error, res.unknownNotice, res.unknownArgs)
            : ScanNotice(ScanTone.warning, NoticeCode.scanItemLabel),
      );
      return unknown ? ScanTone.error : ScanTone.warning;
    }

    final sameItem = state.item == item;
    final batch = item.isBatch ? (res.batch ?? (sameItem ? state.batch : '')) : '';
    var expiry = res.expiry;
    if (expiry == null && res.batch != null && item.isBatch) {
      final master = await ref.read(inventoryRepositoryProvider).batches(item.code);
      if (!ref.mounted) return ScanTone.error;
      expiry = master.where((b) => b.batch == res.batch).firstOrNull?.expiry;
    }
    final qty = res.quantity;
    state = state.copyWith(
      item: item,
      batch: batch,
      qtyText: qty != null ? _fmt(qty) : (sameItem ? state.qtyText : '1'),
      expiryText: expiry != null
          ? ItemLabel.yymmdd(expiry)
          : (sameItem && res.batch == null ? state.expiryText : ''),
      notice: ScanNotice(ScanTone.success, NoticeCode.labelFilled, {'item': item.code}),
      external: true,
    );
    return ScanTone.success;
  }

  void selectItem(Item item) {
    if (state.item == item) return;
    state = state.copyWith(item: item, batch: '', qtyText: '1', expiryText: '', external: true);
  }

  /// Takes batch and expiry from a batch master entry.
  void selectBatch(BatchInfo b) => state = state.copyWith(
        batch: b.batch,
        expiryText: b.expiry == null ? '' : ItemLabel.yymmdd(b.expiry!),
        external: true,
      );

  void setBatch(String v) => state = state.copyWith(batch: v);

  void setQuantity(String v) => state = state.copyWith(qtyText: v);

  void setExpiryText(String v) => state = state.copyWith(expiryText: v);

  void setExpiry(DateTime? d) =>
      state = state.copyWith(expiryText: d == null ? '' : ItemLabel.yymmdd(d), external: true);

  void setCopies(int n) => state = state.copyWith(copies: n.clamp(1, 99));

  void clear() => state = LabelPrintState(
        notice: ScanNotice(ScanTone.info, NoticeCode.ready),
        lastJob: state.lastJob,
        revision: state.revision + 1,
      );

  /// Prints [content], the label the page shows.
  Future<PrintOutcome> print(LabelContent content) async {
    final printer = ref.read(selectedLabelPrinterProvider);
    if (!state.canPrint || printer == null) return const PrintBlocked();
    state = state.copyWith(printing: true);
    try {
      final job = await ref
          .read(labelPrintRepositoryProvider)
          .print(content, printer: printer, copies: state.copies);
      if (ref.mounted) state = state.copyWith(printing: false, lastJob: job);
      return PrintDone(job);
    } on PrintException catch (e) {
      if (ref.mounted) state = state.copyWith(printing: false);
      return PrintFailed(printer, e.failure);
    }
  }

  static String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
}

final labelPrintProvider =
    NotifierProvider.autoDispose<LabelPrintController, LabelPrintState>(LabelPrintController.new);

/// The label printers set up on this device.
final labelPrintersProvider =
    Provider<List<LabelPrinter>>((ref) => ref.watch(settingsProvider.select((s) => s.labelPrinters)));

/// The printer labels go to: the last one chosen on this device, else the
/// first printer in the user's warehouse, else any printer.
final selectedLabelPrinterProvider = Provider<LabelPrinter?>((ref) {
  final printers = ref.watch(labelPrintersProvider);
  final saved = ref.watch(settingsProvider.select((s) => s.labelPrinterId));
  final whs = ref.watch(sessionProvider)?.user.defaultWarehouse;
  return printers.where((p) => p.id == saved).firstOrNull ??
      printers.where((p) => p.warehouseCode == whs).firstOrNull ??
      printers.firstOrNull;
});

/// Remembers [printer] as this device's label printer.
Future<void> chooseLabelPrinter(WidgetRef ref, LabelPrinter printer) {
  final settings = ref.read(settingsProvider.notifier);
  return settings.update(ref.read(settingsProvider).copyWith(labelPrinterId: printer.id));
}

/// Adds [printer], or replaces the one with its id, and selects it.
Future<void> saveLabelPrinter(WidgetRef ref, LabelPrinter printer) {
  final s = ref.read(settingsProvider);
  final known = s.labelPrinters.any((p) => p.id == printer.id);
  return ref.read(settingsProvider.notifier).update(s.copyWith(
        labelPrinters: [
          for (final p in s.labelPrinters) p.id == printer.id ? printer : p,
          if (!known) printer,
        ],
        labelPrinterId: printer.id,
      ));
}

Future<void> removeLabelPrinter(WidgetRef ref, LabelPrinter printer) {
  final s = ref.read(settingsProvider);
  return ref
      .read(settingsProvider.notifier)
      .update(s.copyWith(labelPrinters: [for (final p in s.labelPrinters) if (p.id != printer.id) p]));
}

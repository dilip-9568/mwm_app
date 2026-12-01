import '../../core/printing/item_label.dart';
import '../models/label_printing.dart';

/// Label printers and print jobs.
///
/// Future implementation: printer list and job submission through the
/// server (it renders the label template and sends it to the printer), so
/// the handheld never talks to printers directly.
abstract interface class LabelPrintRepository {
  Future<List<LabelPrinter>> printers();

  /// Sends [copies] of [label] to [printerId]. Throws [PrintException].
  Future<PrintJobResult> print(ItemLabel label, {required String printerId, required int copies});
}

class PrintException implements Exception {
  const PrintException(this.printerId);
  final String printerId;

  @override
  String toString() => 'PrintException: printer $printerId unavailable';
}

/// Used until a print server is connected: offers no printers and accepts
/// no jobs.
class NoLabelPrintRepository implements LabelPrintRepository {
  const NoLabelPrintRepository();

  @override
  Future<List<LabelPrinter>> printers() async => const [];

  @override
  Future<PrintJobResult> print(ItemLabel label, {required String printerId, required int copies}) async =>
      throw PrintException(printerId);
}

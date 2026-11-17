import '../../../core/mock_data/seed_data.dart';
import '../../../core/printing/item_label.dart';
import '../../../core/utilities/simulated_latency.dart';
import '../../models/label_printing.dart';
import '../label_print_repository.dart';

/// Demo printers; jobs are accepted but nothing is printed.
class MockLabelPrintRepository implements LabelPrintRepository {
  int _jobSeq = 4100;

  @override
  Future<List<LabelPrinter>> printers() => simulate(() => List.of(seedPrinters), ms: 150);

  @override
  Future<PrintJobResult> print(ItemLabel label, {required String printerId, required int copies}) => simulate(() {
        final printer = seedPrinters.where((p) => p.id == printerId).firstOrNull;
        if (printer == null || !printer.online) throw PrintException(printerId);
        return PrintJobResult(jobId: ++_jobSeq, printer: printer, copies: copies, submittedAt: DateTime.now());
      }, ms: 700);
}

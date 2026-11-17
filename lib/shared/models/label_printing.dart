import 'package:flutter/foundation.dart';

/// A network label printer configured for the company.
@immutable
class LabelPrinter {
  const LabelPrinter({
    required this.id,
    required this.name,
    required this.model,
    required this.warehouseCode,
    required this.address,
    required this.labelSize,
    this.online = true,
  });

  final String id;
  final String name;
  final String model;

  /// Warehouse the printer stands in.
  final String warehouseCode;

  /// Host/IP and port, e.g. `10.20.1.51:9100`.
  final String address;

  /// Loaded label stock, e.g. `100 × 50 mm`.
  final String labelSize;
  final bool online;
}

/// Confirmation of a submitted print job.
@immutable
class PrintJobResult {
  const PrintJobResult({required this.jobId, required this.printer, required this.copies, required this.submittedAt});

  final int jobId;
  final LabelPrinter printer;
  final int copies;
  final DateTime submittedAt;
}

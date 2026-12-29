import 'package:flutter/foundation.dart';

/// Make of a label printer, which decides the command language it is sent.
///
/// Hubergroup UK prints on a Zebra ZD230, the other sites on SATO thermal
/// printers of different models.
enum PrinterBrand {
  zebra('Zebra', 'ZPL', {8: 203, 12: 300, 24: 600}),
  sato('SATO', 'SBPL', {8: 203, 12: 305, 24: 609});

  const PrinterBrand(this.label, this.language, this.resolutions);

  final String label;
  final String language;

  /// Dots per mm of the print head -> dpi as the maker states it.
  final Map<int, int> resolutions;
}

/// A label printer on the network, as set up on this device. The handheld
/// sends its jobs straight to it.
@immutable
class LabelPrinter {
  const LabelPrinter({
    required this.id,
    required this.name,
    required this.brand,
    required this.host,
    this.port = defaultPort,
    this.warehouseCode = '',
    this.dotsPerMm = 8,
    this.widthMm = defaultWidthMm,
    this.heightMm = defaultHeightMm,
  });

  /// Raw printing port of both Zebra and SATO printers.
  static const defaultPort = 9100;
  static const defaultWidthMm = 100.0;
  static const defaultHeightMm = 50.0;

  /// Label sizes the drawing stays readable on, up to the widest print heads.
  static const minWidthMm = 40.0, maxWidthMm = 170.0;
  static const minHeightMm = 25.0, maxHeightMm = 200.0;

  final String id;
  final String name;
  final PrinterBrand brand;

  /// IP address or hostname.
  final String host;
  final int port;

  /// Warehouse the printer stands in; empty when not given.
  final String warehouseCode;

  /// Resolution of the print head.
  final int dotsPerMm;

  /// Size of the loaded labels.
  final double widthMm;
  final double heightMm;

  String get address => '$host:$port';
  int get dpi => brand.resolutions[dotsPerMm] ?? (dotsPerMm * 25.4).round();
  String get labelSize => '${mm(widthMm)} × ${mm(heightMm)} mm';

  static String mm(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'brand': brand.name,
        'host': host,
        'port': port,
        'warehouseCode': warehouseCode,
        'dotsPerMm': dotsPerMm,
        'widthMm': widthMm,
        'heightMm': heightMm,
      };

  /// Null when [json] is not a usable printer, so one bad entry cannot cost
  /// the device its other settings.
  static LabelPrinter? fromJson(Object? json) {
    if (json
        case {
          'id': final String id,
          'name': final String name,
          'brand': final String brandName,
          'host': final String host,
          'port': final int port,
          'warehouseCode': final String warehouseCode,
          'dotsPerMm': final int dotsPerMm,
          'widthMm': final num widthMm,
          'heightMm': final num heightMm,
        }) {
      final brand = PrinterBrand.values.asNameMap()[brandName];
      if (brand == null || !brand.resolutions.containsKey(dotsPerMm)) return null;
      return LabelPrinter(
        id: id,
        name: name,
        brand: brand,
        host: host,
        port: port,
        warehouseCode: warehouseCode,
        dotsPerMm: dotsPerMm,
        widthMm: widthMm.toDouble(),
        heightMm: heightMm.toDouble(),
      );
    }
    return null;
  }
}

/// A print job the printer took.
@immutable
class PrintJobResult {
  const PrintJobResult({required this.printer, required this.copies, required this.submittedAt});

  final LabelPrinter printer;
  final int copies;
  final DateTime submittedAt;
}

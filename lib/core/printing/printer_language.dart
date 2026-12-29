import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../shared/models/label_printing.dart';
import 'label_drawing.dart';

/// The bytes that make [brand]'s printers print [copies] of [label].
Uint8List encodePrintJob(PrinterBrand brand, LabelBitmap label, int copies) => switch (brand) {
      PrinterBrand.zebra => zplJob(label, copies),
      PrinterBrand.sato => sbplJob(label, copies),
    };

/// Most bytes one ZPL graphic field (`^GF`) may hold.
const _zplFieldLimit = 99999;

/// Zebra ZPL II: label size, the image as `^GFA` hex fields, copies.
///
/// A label too large for one field (e.g. 100 × 50 mm at 600 dpi) is sent in
/// strips below each other.
Uint8List zplJob(LabelBitmap label, int copies) {
  final perRow = label.bytesPerRow;
  final stripRows = _zplFieldLimit ~/ perRow;
  final b = StringBuffer('^XA^PW${label.width}^LL${label.height}^LH0,0');
  for (var y = 0; y < label.height; y += stripRows) {
    final rows = math.min(stripRows, label.height - y);
    final bytes = rows * perRow;
    b.write('^FO0,$y^GFA,$bytes,$bytes,$perRow,');
    _writeHex(b, label.data, y * perRow, bytes);
    b.write('^FS');
  }
  b.write('^PQ$copies^XZ');
  return ascii.encode(b.toString());
}

/// SATO SBPL: an item that sets the label size, then one with the image
/// (`ESC G`, hex) and the copies. All SATO models know these commands.
Uint8List sbplJob(LabelBitmap label, int copies) {
  const esc = '\x1B';
  String pad(int v, int digits) => '$v'.padLeft(digits, '0');
  final perRow = label.bytesPerRow;
  // The height of an SBPL graphic counts in steps of 8 dots.
  final units = (label.height + 7) ~/ 8;
  final b = StringBuffer()
    ..write('${esc}A${esc}A1${pad(label.height, 4)}${pad(label.width, 4)}${esc}Z')
    ..write('${esc}A${esc}V0001${esc}H0001${esc}GH${pad(perRow, 3)}${pad(units, 3)}');
  _writeHex(b, label.data, 0, label.data.length);
  b
    ..write('0' * ((units * 8 - label.height) * perRow * 2))
    ..write('${esc}Q$copies${esc}Z');
  return ascii.encode(b.toString());
}

void _writeHex(StringBuffer b, Uint8List data, int start, int length) {
  const digits = '0123456789ABCDEF';
  for (var i = start; i < start + length; i++) {
    b
      ..write(digits[data[i] >> 4])
      ..write(digits[data[i] & 0xF]);
  }
}

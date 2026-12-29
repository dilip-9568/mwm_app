import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../utilities/formatters.dart';
import 'item_label.dart';

/// Everything that is on a printed item label.
@immutable
class LabelContent {
  const LabelContent({
    required this.label,
    required this.description,
    required this.uom,
    required this.batchCaption,
    required this.quantityCaption,
    required this.expiryCaption,
  });

  final ItemLabel label;
  final String description;
  final String uom;

  /// Captions in the language of the app.
  final String batchCaption;
  final String quantityCaption;
  final String expiryCaption;
}

/// One-bit image of a label: rows of [bytesPerRow] bytes, leftmost dot in the
/// highest bit, 1 = black. Both ZPL and SBPL take graphics in this form.
@immutable
class LabelBitmap {
  const LabelBitmap({required this.width, required this.height, required this.data});

  final int width;
  final int height;
  final Uint8List data;

  int get bytesPerRow => (width + 7) ~/ 8;

  bool isBlack(int x, int y) => data[y * bytesPerRow + (x >> 3)] & (0x80 >> (x & 7)) != 0;
}

/// Draws the item label: GS1 DataMatrix on the left, item, batch, quantity
/// and expiry on the right, the code in plain text underneath.
///
/// The on-screen preview and the printed label are the same drawing. The
/// label goes to the printer as an image, so it looks alike on every printer
/// model and does not depend on the fonts or barcodes a model has built in.
@immutable
class LabelDrawing {
  const LabelDrawing({
    required this.content,
    required this.widthMm,
    required this.heightMm,
    required this.dotsPerMm,
  });

  final LabelContent content;
  final double widthMm;
  final double heightMm;
  final int dotsPerMm;

  int get widthDots => (widthMm * dotsPerMm).round();
  int get heightDots => (heightMm * dotsPerMm).round();

  static const _ink = Color(0xFF000000);
  static const _paper = Color(0xFFFFFFFF);

  /// Smallest text a 203 dpi head still prints legibly.
  static const _minTextMm = 1.6;

  /// Paints the label on [canvas], one unit per printer dot.
  void paint(Canvas canvas) {
    final w = widthDots.toDouble(), h = heightDots.toDouble();
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = _paper);

    // Laid out in mm for a 100 × 50 mm label and scaled to the loaded one.
    final u = math.min(widthMm / 100, heightMm / 50) * dotsPerMm;
    final margin = 3 * u;
    final label = content.label;

    final plain = _text(label.humanReadable, 2.6 * u, w - 2 * margin, lines: 2);
    final plainTop = h - margin - plain.height;
    plain.paint(canvas, Offset(margin, plainTop));

    final box = math.min(plainTop - 1.5 * u - margin, w * 0.45);
    final codeSide = label.isValid ? _paintCode(canvas, margin, box, u) : _paintNoCode(canvas, margin, 24 * u);

    final left = margin + codeSide + 4 * u;
    final width = w - margin - left;
    var top = margin;
    void line(TextPainter t, double gap) {
      t.paint(canvas, Offset(left, top));
      top += t.height + gap;
    }

    line(_text(label.itemCode, 6 * u, width, weight: FontWeight.w700), 0.4 * u);
    line(_text(content.description, 3.2 * u, width, lines: 2), 1.6 * u);

    final captionWidth = math.min(18 * u, width * 0.4);
    void row(String caption, String value) {
      final v = _text(value, 4.2 * u, width - captionWidth, weight: FontWeight.w700);
      final c = _text(caption, 3 * u, captionWidth - u);
      final baseline = v.computeDistanceToActualBaseline(TextBaseline.alphabetic) -
          c.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      c.paint(canvas, Offset(left, top + baseline));
      v.paint(canvas, Offset(left + captionWidth, top));
      top += v.height + 0.8 * u;
    }

    final batch = label.batch?.trim() ?? '';
    if (batch.isNotEmpty || label.batchRequired) row(content.batchCaption, batch.isEmpty ? '—' : batch);
    row(content.quantityCaption, label.quantity > 0 ? '${Fmt.qty(label.quantity)} ${content.uom}'.trim() : '—');
    row(content.expiryCaption, label.expiry == null ? '—' : Fmt.date(label.expiry!));
  }

  /// Paints the DataMatrix at [margin] and returns its side. Every module is
  /// a whole number of dots, so the print head reproduces it exactly.
  double _paintCode(Canvas canvas, double margin, double box, double u) {
    final n = content.label.dataMatrixModules;
    final largest = math.max(0.8 * u, 0.5 * dotsPerMm);
    final module = math.max(1, math.min(box / n, largest).floor());
    final side = (n * module).toDouble();
    final origin = margin.ceilToDouble();
    final ink = Paint()
      ..color = _ink
      ..isAntiAlias = false;
    for (final b in content.label.dataMatrix(side)) {
      canvas.drawRect(
        Rect.fromLTRB(
          origin + b.left.roundToDouble(),
          origin + b.top.roundToDouble(),
          origin + b.right.roundToDouble(),
          origin + b.bottom.roundToDouble(),
        ),
        ink,
      );
    }
    return side;
  }

  /// Stands for the code while the label is incomplete.
  double _paintNoCode(Canvas canvas, double margin, double side) {
    canvas.drawRect(
      Rect.fromLTWH(margin, margin, side, side),
      Paint()
        ..color = const Color(0xFFBBBBBB)
        ..style = PaintingStyle.stroke
        ..strokeWidth = dotsPerMm / 4,
    );
    return side;
  }

  /// Shrinks [text] until it fits, so codes are not cut off; only what does
  /// not fit at the smallest legible size ends in "…".
  TextPainter _text(String text, double size, double width, {int lines = 1, FontWeight weight = FontWeight.w500}) {
    final smallest = _minTextMm * dotsPerMm;
    var s = math.max(size, smallest);
    while (true) {
      final t = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: s,
            fontWeight: weight,
            height: 1.2,
            color: _ink,
            // Tells 0 from O in item and batch codes.
            fontFeatures: const [FontFeature.slashedZero()],
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: lines,
        ellipsis: '…',
      )..layout(maxWidth: math.max(0, width));
      if (!t.didExceedMaxLines || s <= smallest) return t;
      s = math.max(s * 0.94, smallest);
    }
  }

  /// The label in black and white at the printer's resolution.
  Future<LabelBitmap> toBitmap() async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder));
    final picture = recorder.endRecording();
    final image = await picture.toImage(widthDots, heightDots);
    picture.dispose();
    final rgba = (await image.toByteData())!;
    image.dispose();

    final perRow = (widthDots + 7) ~/ 8;
    final data = Uint8List(perRow * heightDots);
    for (var y = 0, i = 0; y < heightDots; y++) {
      for (var x = 0; x < widthDots; x++, i += 4) {
        // Black ink on white paper: one channel is enough.
        if (rgba.getUint8(i) < 128) data[y * perRow + (x >> 3)] |= 0x80 >> (x & 7);
      }
    }
    return LabelBitmap(width: widthDots, height: heightDots, data: data);
  }
}

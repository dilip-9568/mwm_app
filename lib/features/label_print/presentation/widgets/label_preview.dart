import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/tokens.dart';
import '../../../../core/printing/item_label.dart';
import '../../../../core/utilities/context_ext.dart';
import '../../../../core/utilities/formatters.dart';
import '../../../../shared/models/item.dart';

/// On-screen rendition of the printed 100 × 50 mm label: GS1 DataMatrix on
/// the left, item, batch, quantity and expiry on the right, HRI underneath.
/// Always black on white, like the paper, in both themes.
class LabelPreview extends StatelessWidget {
  const LabelPreview({super.key, required this.label, required this.item});

  final ItemLabel label;
  final Item item;

  static const _ink = Color(0xFF111111);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final base = context.text.bodySmall!.copyWith(color: _ink, height: 1.25);
    final valid = label.isValid;

    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            children: [
              SizedBox(width: 64, child: Text(k, style: base.copyWith(color: const Color(0xFF555555)))),
              Expanded(
                child: Text(v,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: base.copyWith(fontWeight: FontWeight.w600, fontFamily: 'monospace')),
              ),
            ],
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: context.palette.border),
        boxShadow: [BoxShadow(color: context.palette.shadow, blurRadius: 10, offset: const Offset(0, 3))],
      ),
      padding: const EdgeInsets.all(AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox.square(
                dimension: 104,
                child: valid
                    ? DataMatrixView(label: label, key: ValueKey(label.humanReadable))
                    : const Icon(Icons.qr_code_2_rounded, size: 72, color: Color(0xFFBBBBBB)),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label.itemCode,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: base.copyWith(fontSize: 15, fontWeight: FontWeight.w700, fontFamily: 'monospace')),
                    Text(item.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: base),
                    const SizedBox(height: 4),
                    if (item.isBatch) row(l.batch, label.batch?.trim().isNotEmpty == true ? label.batch!.trim() : '—'),
                    row(l.quantity, label.quantity > 0 ? '${Fmt.qty(label.quantity)} ${item.uom}' : '—'),
                    row(l.expiry, label.expiry == null ? '—' : Fmt.date(label.expiry!)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            label.humanReadable,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: base.copyWith(fontFamily: 'monospace', fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// Paints the DataMatrix modules of [label].
class DataMatrixView extends StatelessWidget {
  const DataMatrixView({super.key, required this.label});
  final ItemLabel label;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) {
          final size = c.biggest.shortestSide;
          return CustomPaint(
            size: Size.square(size),
            painter: _ModulesPainter(label.dataMatrix(size).toList()),
          );
        },
      );
}

class _ModulesPainter extends CustomPainter {
  _ModulesPainter(this.bars);
  final List<BarcodeBar> bars;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF000000)
      ..isAntiAlias = false;
    for (final b in bars) {
      // Slight overlap hides hairline gaps between adjacent modules.
      canvas.drawRect(Rect.fromLTWH(b.left, b.top, b.width + 0.5, b.height + 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(_ModulesPainter old) => old.bars != bars;
}

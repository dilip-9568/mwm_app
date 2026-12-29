import 'package:flutter/material.dart';

import '../../../../app/theme/tokens.dart';
import '../../../../core/printing/label_drawing.dart';
import '../../../../core/utilities/context_ext.dart';

/// The label as it comes out of the printer: the same drawing, in the size
/// of the loaded labels. Black on white in both themes, like the paper.
class LabelPreview extends StatelessWidget {
  const LabelPreview({super.key, required this.drawing});

  final LabelDrawing drawing;

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: drawing.content.label.humanReadable,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: context.palette.border),
            boxShadow: [BoxShadow(color: context.palette.shadow, blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: AspectRatio(
            aspectRatio: drawing.widthDots / drawing.heightDots,
            child: CustomPaint(painter: _LabelPainter(drawing)),
          ),
        ),
      );
}

class _LabelPainter extends CustomPainter {
  const _LabelPainter(this.drawing);
  final LabelDrawing drawing;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / drawing.widthDots);
    drawing.paint(canvas);
  }

  @override
  bool shouldRepaint(_LabelPainter old) => old.drawing != drawing;
}

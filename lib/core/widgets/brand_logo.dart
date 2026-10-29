import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';

/// The Hubergroup mark: four blue petals around a cross-shaped gap. Each
/// petal is a circle whose corner facing the centre is squared off.
///
/// Geometry lives in a 100 × 100 unit box so the same vector drives the
/// in-app logo, the splash animation and the generated launcher icons
/// (see `tool/generate_brand_assets_test.dart`).
abstract final class HubergroupMark {
  static const petal = 47.0;
  static const gap = 100 - petal * 2;
  static const _r = Radius.circular(petal / 2);
  static const _far = petal + gap;

  /// Petals clockwise from the top left, each with the inner corner it grows from.
  static final List<(RRect, Offset)> petals = [
    (RRect.fromLTRBAndCorners(0, 0, petal, petal, topLeft: _r, topRight: _r, bottomLeft: _r), const Offset(petal, petal)),
    (RRect.fromLTRBAndCorners(_far, 0, 100, petal, topLeft: _r, topRight: _r, bottomRight: _r), const Offset(_far, petal)),
    (RRect.fromLTRBAndCorners(_far, _far, 100, 100, topRight: _r, bottomLeft: _r, bottomRight: _r), const Offset(_far, _far)),
    (RRect.fromLTRBAndCorners(0, _far, petal, 100, topLeft: _r, bottomLeft: _r, bottomRight: _r), const Offset(petal, _far)),
  ];

  /// Paints the mark into [box]. [progress] (0–1) grows the petals in one
  /// after another, each springing out of its inner corner.
  static void paint(Canvas canvas, Rect box, {double progress = 1, Color color = BrandColors.huberBlue}) {
    final paint = Paint()..color = color;
    canvas.save();
    canvas.translate(box.left, box.top);
    canvas.scale(box.width / 100);
    for (var i = 0; i < petals.length; i++) {
      final (shape, anchor) = petals[i];
      final t = progress >= 1 ? 1.0 : ((progress - i * 0.18) / 0.46).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final s = Curves.easeOutBack.transform(t);
      canvas.save();
      canvas.translate(anchor.dx, anchor.dy);
      canvas.scale(s);
      canvas.translate(-anchor.dx, -anchor.dy);
      canvas.drawRRect(shape, paint);
      canvas.restore();
    }
    canvas.restore();
  }
}

/// App logo: white rounded square with the Hubergroup mark.
/// [progress] animates the petals in (0 → 1).
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 56, this.progress = 1});
  final double size;
  final double progress;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: BrandLogoPainter(progress: progress)),
      );
}

class BrandLogoPainter extends CustomPainter {
  const BrandLogoPainter({this.progress = 1, this.background = true, this.rounded = true, this.markScale = 0.6});

  final double progress;

  /// Draw the white tile behind the mark.
  final bool background;

  /// Round the tile's corners and outline it; off for platforms that mask
  /// the icon themselves (iOS).
  final bool rounded;

  /// Size of the 100-unit mark box relative to the canvas.
  final double markScale;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.shortestSide;
    if (background) {
      final rect = Offset.zero & size;
      if (rounded) {
        final rrect = RRect.fromRectAndRadius(rect, Radius.circular(w * 0.26));
        canvas.drawRRect(rrect, Paint()..color = Colors.white);
        // Hairline keeps the tile visible on white surfaces.
        canvas.drawRRect(
          rrect.deflate(0.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = BrandColors.huberBlue.withValues(alpha: 0.14),
        );
      } else {
        canvas.drawRect(rect, Paint()..color = Colors.white);
      }
    }
    final box = w * markScale;
    final offset = Offset((size.width - box) / 2, (size.height - box) / 2);
    HubergroupMark.paint(canvas, offset & Size(box, box), progress: progress);
  }

  @override
  bool shouldRepaint(BrandLogoPainter old) =>
      old.progress != progress || old.background != background || old.rounded != rounded || old.markScale != markScale;
}

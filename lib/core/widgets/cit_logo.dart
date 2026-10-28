import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';

/// The CIT Mobile Warehouse mark: a handheld barcode scanner drawn as
/// black line art on lime green, following the original CIT_MWM icon.
///
/// Geometry lives in a 100 × 100 unit box so the same vector drives the
/// in-app logo, the splash animation and the generated launcher icons
/// (see `tool/generate_brand_assets_test.dart`).
abstract final class ScannerMark {
  static const strokeWidth = 5.6;

  /// Head and handle merged into a single outline.
  static final Path outline = _buildOutline();

  /// Trigger: an open U hanging from the underside of the head, in front of the handle.
  static final Path trigger = Path()
    ..moveTo(38, 41.5)
    ..lineTo(38, 54)
    ..arcToPoint(const Offset(46, 54), radius: const Radius.circular(4), clockwise: false)
    ..lineTo(46, 43.5);

  /// Scan window line separating the nose of the scanner.
  static final Path window = _rotate(Path()
    ..moveTo(29, 21.5)
    ..lineTo(29, 40.5));

  static const _angle = 14 * math.pi / 180;
  static const _pivot = Offset(50, 31);

  static Path _rotate(Path p) {
    final c = math.cos(_angle);
    final s = math.sin(_angle);
    final tx = _pivot.dx - c * _pivot.dx + s * _pivot.dy;
    final ty = _pivot.dy - s * _pivot.dx - c * _pivot.dy;
    return p.transform(Float64List.fromList([c, s, 0, 0, -s, c, 0, 0, 0, 0, 1, 0, tx, ty, 0, 1]));
  }

  static Path _buildOutline() {
    final head = _rotate(Path()..addRRect(RRect.fromLTRBR(14, 19, 86, 43, const Radius.circular(12))));
    final handle = Path()
      ..moveTo(51, 38)
      ..lineTo(69, 42)
      ..lineTo(74.5, 82)
      ..quadraticBezierTo(75, 86, 71, 86.5)
      ..lineTo(61, 87.6)
      ..quadraticBezierTo(57, 88, 56.4, 84)
      ..close();
    return Path.combine(PathOperation.union, head, handle);
  }

  /// Paints the mark into [box]. [progress] (0–1) draws the strokes in.
  static void paint(Canvas canvas, Rect box, {double progress = 1, Color color = BrandColors.ink}) {
    final scale = box.width / 100;
    canvas.save();
    canvas.translate(box.left, box.top);
    canvas.scale(scale);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    if (progress >= 1) {
      canvas.drawPath(outline, paint);
      canvas.drawPath(trigger, paint);
      canvas.drawPath(window, paint);
    } else if (progress > 0) {
      // Outline first, then trigger, then the scan window.
      void draw(Path path, double from, double to) {
        final t = ((progress - from) / (to - from)).clamp(0.0, 1.0);
        if (t <= 0) return;
        for (final m in path.computeMetrics()) {
          canvas.drawPath(m.extractPath(0, m.length * t), paint);
        }
      }

      draw(outline, 0, 0.7);
      draw(trigger, 0.6, 0.85);
      draw(window, 0.8, 1);
    }
    canvas.restore();
  }
}

/// App logo: lime rounded square with the scanner mark.
/// [progress] animates the mark drawing in (0 → 1).
class CitLogo extends StatelessWidget {
  const CitLogo({super.key, this.size = 56, this.progress = 1});
  final double size;
  final double progress;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: CitLogoPainter(progress: progress)),
      );
}

class CitLogoPainter extends CustomPainter {
  const CitLogoPainter({this.progress = 1, this.background = true, this.markScale = 0.74});

  final double progress;

  /// Draw the lime rounded square behind the mark.
  final bool background;

  /// Size of the 100-unit mark box relative to the canvas.
  final double markScale;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.shortestSide;
    if (background) {
      final rect = Offset.zero & size;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(w * 0.26)),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [BrandColors.limeLight, BrandColors.lime],
          ).createShader(rect),
      );
    }
    final box = w * markScale;
    // The glyph sits slightly low in its unit box; nudge it to the optical centre.
    final offset = Offset((size.width - box) / 2, (size.height - box) / 2 - box * 0.02);
    ScannerMark.paint(canvas, offset & Size(box, box), progress: progress);
  }

  @override
  bool shouldRepaint(CitLogoPainter old) =>
      old.progress != progress || old.background != background || old.markScale != markScale;
}

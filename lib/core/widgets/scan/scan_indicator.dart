import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme/tokens.dart';
import '../../scanner/scan_notice.dart';
import '../../utilities/context_ext.dart';

/// Small handheld-scanner icon for the app bar. It rests in the secondary
/// text colour and flashes in the outcome colour after every scan.
class ScanIndicator extends StatefulWidget {
  const ScanIndicator({super.key, required this.tone, required this.seq});

  /// Outcome of the latest scan.
  final ScanTone? tone;

  /// Changes once per scan, so repeated identical outcomes still flash.
  final int seq;

  @override
  State<ScanIndicator> createState() => _ScanIndicatorState();
}

class _ScanIndicatorState extends State<ScanIndicator> with SingleTickerProviderStateMixin {
  late final AnimationController _bump = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  ScanTone? _flash;
  Timer? _timer;

  @override
  void didUpdateWidget(ScanIndicator old) {
    super.didUpdateWidget(old);
    if (widget.seq == old.seq) return;
    _timer?.cancel();
    setState(() => _flash = widget.tone);
    _bump.forward(from: 0);
    _timer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _bump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = switch (_flash) {
      ScanTone.success => p.success,
      ScanTone.info => p.info,
      ScanTone.warning => p.warning,
      ScanTone.error => p.danger,
      null => p.textSecondary,
    };
    return Tooltip(
      message: context.l10n.scanReady,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _flash == null ? Colors.transparent : color.withValues(alpha: 0.14),
        ),
        child: AnimatedBuilder(
          animation: _bump,
          // Quick swell and settle on each scan.
          builder: (_, child) => Transform.scale(scale: 1 + 0.25 * Curves.easeOut.transform(1 - (2 * _bump.value - 1).abs()), child: child),
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: color),
            duration: AppDurations.fast,
            builder: (_, c, _) => Icon(Icons.barcode_reader, size: 20, color: c),
          ),
        ),
      ),
    );
  }
}

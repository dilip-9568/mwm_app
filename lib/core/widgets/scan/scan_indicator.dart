import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../scanner/info_scan.dart';
import '../../scanner/scan_notice.dart';
import '../../utilities/context_ext.dart';

/// Handheld-scanner icon for the app bar, after the legacy terminal's
/// barcode-info title icon. It flashes in the outcome colour after every
/// scan; a tap arms "next scan is info" (filled while armed) and a long
/// press opens the full Barcode Info screen.
class ScanIndicator extends ConsumerStatefulWidget {
  const ScanIndicator({super.key});

  @override
  ConsumerState<ScanIndicator> createState() => _ScanIndicatorState();
}

class _ScanIndicatorState extends ConsumerState<ScanIndicator> with SingleTickerProviderStateMixin {
  late final AnimationController _bump = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  ScanTone? _flash;
  Timer? _timer;

  void _onPulse(ScanPulse pulse) {
    _timer?.cancel();
    setState(() => _flash = pulse.tone);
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
    final l = context.l10n;
    ref.listen(scanPulseProvider, (_, next) => _onPulse(next));
    final armed = ref.watch(infoScanProvider);
    final color = switch (_flash) {
      ScanTone.success => p.success,
      ScanTone.info => p.info,
      ScanTone.warning => p.warning,
      ScanTone.error => p.danger,
      null => armed ? Colors.white : p.textSecondary,
    };
    final fill = _flash != null ? color.withValues(alpha: 0.14) : (armed ? p.info : Colors.transparent);

    return Tooltip(
      message: armed ? l.infoScanArmed : l.infoScanTooltip,
      child: InkResponse(
        radius: 22,
        onTap: () {
          HapticFeedback.selectionClick();
          ref.read(infoScanProvider.notifier).toggle();
        },
        onLongPress: () {
          HapticFeedback.mediumImpact();
          context.push('/barcode-info');
        },
        child: AnimatedContainer(
          duration: AppDurations.fast,
          width: 34,
          height: 34,
          decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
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
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/tokens.dart';
import '../../core/constants/app_info.dart';
import '../../core/utilities/context_ext.dart';
import '../../core/widgets/brand_logo.dart';
import '../../shared/state/data_providers.dart';
import '../../shared/state/settings_controller.dart';

/// Brand splash on white with the Hubergroup mark. It continues seamlessly
/// from the native Android launch screen (same background and mark size),
/// then blooms the four petals in and reveals the product name.
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..forward();
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
    ..repeat();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Warm up the master data caches while the logo animates.
    ref.read(warehousesProvider.future).ignore();
    ref.read(itemCatalogProvider.future).ignore();
    _timer = Timer(const Duration(milliseconds: 2300), () {
      if (!mounted) return;
      context.go(ref.read(settingsProvider).configured ? '/login' : '/setup');
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bloom = CurvedAnimation(parent: _c, curve: const Interval(0, 0.6));
    final text = CurvedAnimation(parent: _c, curve: const Interval(0.45, 1, curve: Curves.easeOutCubic));
    const blue = BrandColors.huberBlue;
    const ink = BrandColors.navy;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: BrandColors.huberMist,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.25),
              radius: 1.05,
              colors: [Colors.white, Colors.white, BrandColors.huberMist],
              stops: [0, 0.45, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 5),
                SizedBox(
                  width: 220,
                  height: 220,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_c, _pulse]),
                    builder: (_, _) => CustomPaint(
                      painter: _SplashMarkPainter(progress: bloom.value, pulse: _pulse.value, pulseOpacity: text.value),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                FadeTransition(
                  opacity: text,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(text),
                    child: Column(
                      children: [
                        Text(
                          AppInfo.appName,
                          textAlign: TextAlign.center,
                          style: context.text.headlineMedium?.copyWith(color: blue, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          context.l10n.splashTagline,
                          textAlign: TextAlign.center,
                          style: context.text.bodyMedium?.copyWith(color: ink.withValues(alpha: 0.6)),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(flex: 6),
                FadeTransition(
                  opacity: text,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.lg),
                    child: Column(
                      children: [
                        SizedBox(
                          width: 120,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              minHeight: 3,
                              color: blue,
                              backgroundColor: blue.withValues(alpha: 0.1),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpace.md),
                        Text(
                          'Collin IT · v${AppInfo.version} · ${context.l10n.demoBuild}',
                          style: context.text.bodySmall?.copyWith(color: ink.withValues(alpha: 0.5)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Petals blooming in, followed by soft blue rings rippling outwards.
class _SplashMarkPainter extends CustomPainter {
  _SplashMarkPainter({required this.progress, required this.pulse, required this.pulseOpacity});

  final double progress;
  final double pulse;
  final double pulseOpacity;

  /// Mark size relative to the canvas; 0.61 × 220 dp matches the native splash mark.
  static const _markScale = 0.61;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.shortestSide;
    final center = size.center(Offset.zero);
    final box = w * _markScale;

    if (pulseOpacity > 0) {
      // Rings start just outside the petals' outer corners and fade as they grow.
      final start = box * 0.62;
      final end = w * 0.5;
      for (final phase in [pulse, (pulse + 0.5) % 1]) {
        canvas.drawCircle(
          center,
          start + (end - start) * phase,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = BrandColors.huberBlue.withValues(alpha: 0.18 * pulseOpacity * (1 - phase)),
        );
      }
    }

    HubergroupMark.paint(canvas, Rect.fromCenter(center: center, width: box, height: box), progress: progress);
  }

  @override
  bool shouldRepaint(_SplashMarkPainter old) =>
      old.progress != progress || old.pulse != pulse || old.pulseOpacity != pulseOpacity;
}

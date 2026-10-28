import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/tokens.dart';
import '../../core/constants/app_info.dart';
import '../../core/utilities/context_ext.dart';
import '../../core/widgets/cit_logo.dart';
import '../../shared/state/data_providers.dart';
import '../../shared/state/settings_controller.dart';

/// Brand splash in the CIT_MWM lime green. It continues seamlessly from the
/// native Android launch screen (same colour and mark), then draws the
/// scanner mark in and reveals the product name.
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..forward();
  late final AnimationController _beam = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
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
    _beam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draw = CurvedAnimation(parent: _c, curve: const Interval(0, 0.65, curve: Curves.easeInOutCubic));
    final text = CurvedAnimation(parent: _c, curve: const Interval(0.45, 1, curve: Curves.easeOutCubic));
    const ink = BrandColors.ink;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: BrandColors.lime,
      ),
      child: Scaffold(
        backgroundColor: BrandColors.lime,
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.25),
              radius: 1.05,
              colors: [BrandColors.limeLight, BrandColors.lime, BrandColors.limeDeep],
              stops: [0, 0.6, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 5),
                SizedBox(
                  width: 168,
                  height: 168,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_c, _beam]),
                    builder: (_, _) => CustomPaint(
                      painter: _SplashMarkPainter(progress: draw.value, beam: _beam.value, beamOpacity: text.value),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                FadeTransition(
                  opacity: text,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(text),
                    child: Column(
                      children: [
                        Text(
                          'CIT Mobile Warehouse',
                          textAlign: TextAlign.center,
                          style: context.text.headlineMedium?.copyWith(color: ink, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          context.l10n.splashTagline,
                          textAlign: TextAlign.center,
                          style: context.text.bodyMedium?.copyWith(color: ink.withValues(alpha: 0.65)),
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
                              color: ink,
                              backgroundColor: ink.withValues(alpha: 0.12),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpace.md),
                        Text(
                          'Collin IT · v${AppInfo.version} · ${context.l10n.demoBuild}',
                          style: context.text.bodySmall?.copyWith(color: ink.withValues(alpha: 0.55)),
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

/// Scanner mark drawing itself in, followed by a sweeping scan beam.
class _SplashMarkPainter extends CustomPainter {
  _SplashMarkPainter({required this.progress, required this.beam, required this.beamOpacity});

  final double progress;
  final double beam;
  final double beamOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    // Soft white disc behind the mark.
    canvas.drawCircle(
      size.center(Offset.zero),
      w * 0.5,
      Paint()..color = Colors.white.withValues(alpha: 0.22),
    );
    CitLogoPainter(progress: progress, background: false, markScale: 0.78).paint(canvas, size);

    // Laser beam leaving the scanner nose once the mark is drawn.
    if (beamOpacity <= 0) return;
    final box = w * 0.78;
    final origin = Offset((w - box) / 2, (w - box) / 2 - box * 0.02);
    // Nose position in the 100-unit mark box (rotated head front).
    final nose = origin + Offset(box * 0.13, box * 0.33);
    final spread = box * 0.2;
    final paint = Paint()
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFE5322D).withValues(alpha: 0.85 * beamOpacity * (1 - (beam - 0.5).abs()));
    final y = nose.dy - spread / 2 + spread * beam;
    canvas.drawLine(nose, Offset(nose.dx - box * 0.13, y), paint);
  }

  @override
  bool shouldRepaint(_SplashMarkPainter old) =>
      old.progress != progress || old.beam != beam || old.beamOpacity != beamOpacity;
}

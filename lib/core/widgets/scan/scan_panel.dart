import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/widgets/scan_result_view.dart';
import '../../mock_data/demo_barcodes.dart';
import '../../scanner/barcode_parser.dart';
import '../../scanner/info_scan.dart';
import '../../scanner/scan_feedback.dart';
import '../../scanner/scan_notice.dart';
import '../../scanner/scanner_service.dart';
import '../../utilities/context_ext.dart';
import '../../utilities/message_text.dart';
import '../feedback.dart';
import '../status_badge.dart';
import 'camera_scan_view.dart';

/// What the Scan button does on this device.
enum _ScanMode { hardware, camera, demo }

/// The primary scanning surface used by every workflow.
///
/// Input arrives through [ScannerService]: manual entry, keyboard-wedge
/// scanners typing into the focused field, or the demo Scan button. Only
/// the panel on the top-most route reacts, so stacked screens never
/// double-process a scan. While the app-bar scanner icon is armed
/// ([infoScanProvider]) the next scan only opens barcode details.
class ScanPanel extends ConsumerStatefulWidget {
  const ScanPanel({
    super.key,
    required this.onScan,
    required this.demoBarcodes,
    this.notice,
    this.hint,
    this.compact = false,
  });

  /// Processes a raw scan and returns the outcome tone.
  final Future<ScanTone> Function(String raw) onScan;

  /// Context-aware samples for the demo Scan button (cycled in order).
  final List<DemoBarcode> demoBarcodes;
  final ScanNotice? notice;
  final String? hint;
  final bool compact;

  @override
  ConsumerState<ScanPanel> createState() => ScanPanelState();
}

class ScanPanelState extends ConsumerState<ScanPanel> with TickerProviderStateMixin {
  final _controller = TextEditingController();
  final _focus = FocusNode(debugLabel: 'scan-field');
  StreamSubscription<String>? _sub;
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  bool _busy = false;
  bool _keyboard = false;

  /// Camera viewfinder open (phones without a built-in scanner).
  bool _camera = false;

  void _onCameraCode(String raw) {
    setState(() => _camera = false);
    ref.read(scannerServiceProvider).submit(raw);
  }
  ScanTone? _flash;
  Timer? _flashTimer;
  int _demoIndex = 0;
  List<String>? _lastDemoCodes;

  bool get isFieldEmpty => _controller.text.isEmpty;

  @override
  void initState() {
    super.initState();
    // The service is rebuilt when the scanner type changes in settings.
    ref.listenManual<ScannerService>(
      scannerServiceProvider,
      (_, service) {
        _sub?.cancel();
        _sub = service.scans.listen(_handle);
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _flashTimer?.cancel();
    _controller.dispose();
    _focus.dispose();
    _pulse.dispose();
    _shake.dispose();
    super.dispose();
  }

  void focus() => _focus.requestFocus();

  /// Camera scanning is offered on real phones/tablets only (not desktop,
  /// web or widget tests, where `Platform` reports the host OS).
  static final bool _cameraSupported = !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  _ScanMode get _mode {
    if (ref.watch(scannerServiceProvider).isHardware) return _ScanMode.hardware;
    return _cameraSupported ? _ScanMode.camera : _ScanMode.demo;
  }

  /// Scan button / F2: fires the device's built-in scanner (Honeywell or
  /// Zebra); on a phone without one it opens the camera viewfinder inside
  /// the panel; elsewhere (desktop, tests) it emits a demo barcode.
  Future<void> scan() async {
    final service = ref.read(scannerServiceProvider);
    if (!service.isHardware) {
      if (!_cameraSupported) return demoScan();
      setState(() => _camera = !_camera);
      return;
    }
    final ok = await service.trigger();
    if (!ok && mounted) {
      showToast(context, context.l10n.scannerUnavailable, tone: Tone.danger, icon: Icons.portable_wifi_off_rounded);
    }
    _focus.requestFocus();
  }

  /// Emits the next context-aware demo barcode.
  ///
  /// Workflows rebuild their sample list as state changes (e.g. the next
  /// expected bin), so cycling restarts whenever the list changes.
  void demoScan() {
    final codes = [for (final b in widget.demoBarcodes) b.code];
    if (codes.isEmpty) return;
    if (!listEquals(codes, _lastDemoCodes)) {
      _demoIndex = 0;
      _lastDemoCodes = codes;
    }
    final code = codes[_demoIndex % codes.length];
    _demoIndex++;
    ref.read(scannerServiceProvider).submit(code);
  }

  Future<void> openDemoPicker() async {
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DemoPickerSheet(barcodes: widget.demoBarcodes),
    );
    if (code != null) ref.read(scannerServiceProvider).submit(code);
  }

  Future<void> _handle(String raw) async {
    if (!mounted || _busy) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    setState(() => _busy = true);
    final info = ref.read(infoScanProvider.notifier).consume();
    ScanTone tone;
    try {
      tone = info ? await _showInfo(raw) : await widget.onScan(raw);
    } catch (_) {
      tone = ScanTone.error;
    }
    if (!mounted) return;
    ref.read(scanPulseProvider.notifier).record(tone);
    unawaited(ref.read(scanFeedbackProvider).play(tone));
    if (tone == ScanTone.error) _shake.forward(from: 0);
    _flashTimer?.cancel();
    setState(() {
      _busy = false;
      _flash = tone;
      _controller.clear();
    });
    _flashTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _flash = null);
    });
    _focus.requestFocus();
  }

  /// Info scan: decode and show the barcode, book nothing.
  Future<ScanTone> _showInfo(String raw) async {
    final res = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!mounted || res.target == ScanTarget.unknown) return ScanTone.error;
    unawaited(showScanInfoSheet(context, res));
    return ScanTone.info;
  }

  void _submitField() {
    final v = _controller.text;
    if (v.trim().isEmpty) return;
    ref.read(scannerServiceProvider).submit(v);
  }

  void _toggleKeyboard() {
    setState(() => _keyboard = !_keyboard);
    _focus.requestFocus();
    if (_keyboard) SystemChannels.textInput.invokeMethod<void>('TextInput.show');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final flashColor = switch (_flash) {
      ScanTone.success => p.success,
      ScanTone.info => p.info,
      ScanTone.warning => p.warning,
      ScanTone.error => p.danger,
      null => null,
    };
    final info = ref.watch(infoScanProvider);

    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) => Transform.translate(
        offset: Offset(sin(_shake.value * pi * 6) * 7 * (1 - _shake.value), 0),
        child: child,
      ),
      child: AnimatedContainer(
        duration: AppDurations.base,
        margin: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, 0),
        padding: EdgeInsets.all(widget.compact ? AppSpace.sm : AppSpace.sm),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: flashColor ?? (info ? p.info.withValues(alpha: 0.5) : p.border), width: flashColor == null ? 1 : 1.6),
          boxShadow: [
            BoxShadow(
              color: (flashColor ?? p.shadow).withValues(alpha: flashColor == null ? 0.06 : 0.22),
              blurRadius: flashColor == null ? 16 : 22,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _ReadyDot(pulse: _pulse, busy: _busy, color: info ? p.info : p.success),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: Text(
                    (_busy ? l.scanProcessing : (info ? l.scanReadyInfo : l.scanReady)).toUpperCase(),
                    style: context.text.labelSmall?.copyWith(color: info ? p.info : p.textSecondary),
                  ),
                ),
                _MiniToggle(
                  icon: _keyboard ? Icons.keyboard_hide_rounded : Icons.keyboard_rounded,
                  label: null,
                  tooltip: _keyboard ? l.hideKeyboard : l.showKeyboard,
                  selected: _keyboard,
                  onTap: _toggleKeyboard,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    autofocus: true,
                    keyboardType: _keyboard ? TextInputType.text : TextInputType.none,
                    textInputAction: TextInputAction.done,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _submitField(),
                    style: context.text.titleMedium?.copyWith(fontFamily: 'monospace', letterSpacing: 0),
                    decoration: InputDecoration(
                      hintText: widget.hint ?? l.scanHint,
                      prefixIcon: Icon(Icons.qr_code_scanner_rounded, color: p.accent, size: 22),
                      suffixIcon: _controller.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: l.submit,
                              icon: Icon(Icons.keyboard_return_rounded, color: p.accent),
                              onPressed: _submitField,
                            ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: 15),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                _DemoScanButton(
                  busy: _busy,
                  mode: _mode,
                  cameraOpen: _camera,
                  onTap: _busy ? null : scan,
                  onMore: _busy ? null : openDemoPicker,
                ),
              ],
            ),
            AnimatedSize(
              duration: AppDurations.base,
              curve: AppDurations.curve,
              alignment: Alignment.topCenter,
              child: _camera
                  ? Padding(
                      padding: const EdgeInsets.only(top: AppSpace.xs),
                      child: CameraScanView(
                        onCode: _onCameraCode,
                        onClose: () => setState(() => _camera = false),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            _NoticeLine(notice: widget.notice),
          ],
        ),
      ),
    );
  }
}

class _ReadyDot extends StatelessWidget {
  const _ReadyDot({required this.pulse, required this.busy, required this.color});
  final Animation<double> pulse;
  final bool busy;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return SizedBox(
        width: 12,
        height: 12,
        child: CircularProgressIndicator(strokeWidth: 2, color: context.palette.accent),
      );
    }
    return SizedBox(
      width: 12,
      height: 12,
      child: AnimatedBuilder(
        animation: pulse,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 6 + 6 * pulse.value,
              height: 6 + 6 * pulse.value,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.35 * (1 - pulse.value))),
            ),
            Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
          ],
        ),
      ),
    );
  }
}

class _MiniToggle extends StatelessWidget {
  const _MiniToggle({required this.icon, required this.label, required this.selected, required this.onTap, this.tooltip});
  final IconData icon;
  final String? label;
  final bool selected;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = selected ? p.accent : p.textTertiary;
    final child = Material(
      color: selected ? p.accentSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.xs),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xs),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg),
              if (label != null) ...[
                const SizedBox(width: 4),
                Text(label!, style: context.text.labelMedium?.copyWith(color: fg, fontSize: 11.5)),
              ],
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? child : Tooltip(message: tooltip!, child: child);
  }
}

class _DemoScanButton extends StatelessWidget {
  const _DemoScanButton({
    required this.busy,
    required this.mode,
    required this.cameraOpen,
    required this.onTap,
    required this.onMore,
  });
  final bool busy;

  /// What the button does: device scanner, camera viewfinder or demo code.
  final _ScanMode mode;
  final bool cameraOpen;
  final VoidCallback? onTap;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      height: 50,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        gradient: LinearGradient(colors: [p.accent, Color.lerp(p.accent, const Color(0xFF22D3EE), 0.35)!]),
        boxShadow: [BoxShadow(color: p.accent.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: switch (mode) {
              _ScanMode.hardware => l.hardwareScanTooltip,
              _ScanMode.camera => cameraOpen ? l.closeCamera : l.cameraScanTooltip,
              _ScanMode.demo => l.demoScanTooltip,
            },
            child: InkWell(
              onTap: onTap,
              onLongPress: onMore,
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(AppRadius.md)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                child: Row(
                  children: [
                    Icon(
                      switch (mode) {
                        _ScanMode.hardware => Icons.barcode_reader,
                        _ScanMode.camera => cameraOpen ? Icons.close_rounded : Icons.photo_camera_rounded,
                        _ScanMode.demo => Icons.sensors_rounded,
                      },
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Text(l.scan, style: context.text.labelLarge?.copyWith(color: Colors.white)),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 1, height: 26, color: Colors.white24),
          Tooltip(
            message: l.chooseDemoBarcode,
            child: InkWell(
              onTap: onMore,
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(AppRadius.md)),
              child: const SizedBox(
                width: 30,
                height: 50,
                child: Icon(Icons.expand_more_rounded, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeLine extends StatelessWidget {
  const _NoticeLine({required this.notice});
  final ScanNotice? notice;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = notice;
    return AnimatedSize(
      duration: AppDurations.base,
      curve: AppDurations.curve,
      alignment: Alignment.topCenter,
      child: n == null
          ? const SizedBox(width: double.infinity)
          : AnimatedSwitcher(
              duration: AppDurations.base,
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, -0.25), end: Offset.zero).animate(a),
                  child: c,
                ),
              ),
              child: Padding(
                key: ValueKey(n.id),
                padding: const EdgeInsets.only(top: AppSpace.xs),
                child: Builder(builder: (context) {
                  final tone = switch (n.tone) {
                    ScanTone.success => Tone.success,
                    ScanTone.info => Tone.info,
                    ScanTone.warning => Tone.warning,
                    ScanTone.error => Tone.danger,
                  };
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: 7),
                    decoration: BoxDecoration(color: tone.bg(p), borderRadius: BorderRadius.circular(AppRadius.sm)),
                    child: Row(
                      children: [
                        Icon(
                          switch (n.tone) {
                            ScanTone.success => Icons.check_circle_rounded,
                            ScanTone.info => Icons.info_rounded,
                            ScanTone.warning => Icons.warning_amber_rounded,
                            ScanTone.error => Icons.error_rounded,
                          },
                          size: 16,
                          color: tone.fg(p),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                          child: Text(
                            noticeText(context.l10n, n),
                            style: context.text.bodySmall?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
    );
  }
}

class _DemoPickerSheet extends StatelessWidget {
  const _DemoPickerSheet({required this.barcodes});
  final List<DemoBarcode> barcodes;

  static const _parser = BarcodeParser();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.xl),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            child: Row(
              children: [
                Expanded(child: Text(l.demoBarcodes, style: context.text.titleLarge)),
                const DemoBadge(always: true),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.xxs, AppSpace.xs, AppSpace.md),
            child: Text(l.demoBarcodesHint, style: context.text.bodySmall),
          ),
          for (final b in barcodes)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs),
              child: Material(
                color: p.surfaceAlt,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: () => Navigator.pop(context, b.code),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.sm),
                    child: Row(
                      children: [
                        Icon(_icon(b.kind), color: b.kind == DemoKind.invalid ? p.danger : p.accent, size: 22),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_kindLabel(context, b.kind), style: context.text.labelSmall),
                              Text(b.label, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(
                                _parser.parse(b.code).humanReadable,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(fontFamily: 'monospace', fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.north_east_rounded, size: 16, color: p.textTertiary),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static IconData _icon(DemoKind k) => switch (k) {
        DemoKind.item => Icons.barcode_reader,
        DemoKind.gs1 => Icons.view_week_rounded,
        DemoKind.serial => Icons.tag_rounded,
        DemoKind.pallet => Icons.pallet,
        DemoKind.bin => Icons.grid_view_rounded,
        DemoKind.warehouse => Icons.warehouse_rounded,
        DemoKind.invalid => Icons.block_rounded,
      };

  static String _kindLabel(BuildContext context, DemoKind k) {
    final l = context.l10n;
    return switch (k) {
      DemoKind.item => l.demoKindItem,
      DemoKind.gs1 => l.demoKindGs1,
      DemoKind.serial => l.demoKindSerial,
      DemoKind.pallet => l.demoKindPallet,
      DemoKind.bin => l.demoKindBin,
      DemoKind.warehouse => l.demoKindWarehouse,
      DemoKind.invalid => l.demoKindInvalid,
    }
        .toUpperCase();
  }
}

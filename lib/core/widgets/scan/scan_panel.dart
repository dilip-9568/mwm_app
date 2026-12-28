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
import '../../../shared/repositories/service_layer/service_layer_client.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/widgets/scan_result_view.dart';
import '../../scanner/info_scan.dart';
import '../../scanner/scan_feedback.dart';
import '../../scanner/scan_notice.dart';
import '../../scanner/scanner_service.dart';
import '../../utilities/context_ext.dart';
import '../../utilities/message_text.dart';
import '../feedback.dart';
import '../status_badge.dart';
import 'camera_scan_view.dart';

/// How scans are started on this device: built-in scanner (side key / F2,
/// no visible scan block), camera viewfinder or typing.
enum _ScanMode { hardware, camera, type }

/// The primary scanning surface used by every workflow.
///
/// Input arrives through [ScannerService]: manual entry, keyboard-wedge
/// scanners typing into the focused field, or the camera. Only
/// the panel on the top-most route reacts, so stacked screens never
/// double-process a scan. While the app-bar scanner icon is armed
/// ([infoScanProvider]) the next scan only opens barcode details.
class ScanPanel extends ConsumerStatefulWidget {
  const ScanPanel({
    super.key,
    required this.onScan,
    this.notice,
    this.hint,
    this.compact = false,
  });

  /// Processes a raw scan and returns the outcome tone.
  final Future<ScanTone> Function(String raw) onScan;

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

  bool get isFieldEmpty => _controller.text.isEmpty;

  /// A scan or [check] is being looked up in SAP.
  bool get isBusy => _busy;

  @override
  void initState() {
    super.initState();
    // The service is rebuilt when the scanner type changes in settings.
    ref.listenManual<ScannerService>(
      scannerServiceProvider,
      (_, service) {
        _sub?.cancel();
        _sub = service.scans.listen(handle);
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
    return _cameraSupported ? _ScanMode.camera : _ScanMode.type;
  }

  /// F2 (and the Scan button where shown): fires the device's built-in
  /// Honeywell scanner; on a phone without one it opens the camera
  /// viewfinder inside the panel; elsewhere (desktop) it focuses the field.
  Future<void> scan() async {
    final service = ref.read(scannerServiceProvider);
    if (!service.isHardware) {
      if (!_cameraSupported) return _focus.requestFocus();
      setState(() => _camera = !_camera);
      return;
    }
    final ok = await service.trigger();
    if (!ok && mounted) {
      showToast(context, context.l10n.scannerUnavailable, tone: Tone.danger, icon: Icons.portable_wifi_off_rounded);
    }
    _focus.requestFocus();
  }

  /// Processes a scan, unless this panel's page is covered by another one.
  Future<void> handle(String raw) async {
    if (!mounted || _busy) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    setState(() => _busy = true);
    final info = ref.read(infoScanProvider.notifier).consume();
    ScanTone tone;
    try {
      tone = info ? await _showInfo(raw) : await widget.onScan(raw);
    } catch (e) {
      tone = ScanTone.error;
      _showLookupFailed(e);
    }
    if (!mounted) return;
    _controller.clear();
    _signal(tone);
    setState(() => _busy = false);
    _focus.requestFocus();
  }

  /// Runs something done by hand (a typed quantity, a chosen bin) that may
  /// have to ask SAP: shown as busy meanwhile, and a refusal
  /// ([ScanTone.error]) is signalled as for a scan.
  Future<void> check(Future<ScanTone?> Function() action) async {
    // A scan still being looked up ends its own busy state.
    final idle = !_busy;
    if (idle) setState(() => _busy = true);
    ScanTone? tone;
    try {
      tone = await action();
    } catch (e) {
      tone = ScanTone.error;
      _showLookupFailed(e);
    }
    if (!mounted) return;
    if (idle) setState(() => _busy = false);
    if (tone == ScanTone.error) _signal(ScanTone.error);
  }

  /// A lookup that could not reach SAP must never read as "not found".
  void _showLookupFailed(Object e) {
    if (!mounted) return;
    final l = context.l10n;
    final sap = e is SapException ? e : null;
    final text = switch (sap) {
      final s? when s.unreachable => l.sapUnreachable(''),
      final s? when s.notPermitted => '${l.noPermissionTitle}. ${l.noPermissionMessage}',
      _ => l.scanLookupFailed('$e'),
    };
    showToast(context, text.trim(),
        tone: Tone.danger,
        icon: sap?.notPermitted ?? false ? Icons.lock_outline_rounded : Icons.cloud_off_rounded,
        duration: sap?.notPermitted ?? false ? const Duration(seconds: 6) : const Duration(milliseconds: 2600));
  }

  /// Sound, vibration, pulse and flash of [tone].
  void _signal(ScanTone tone) {
    ref.read(scanPulseProvider.notifier).record(tone);
    unawaited(ref.read(scanFeedbackProvider).play(tone));
    if (tone == ScanTone.error) _shake.forward(from: 0);
    _flashTimer?.cancel();
    setState(() => _flash = tone);
    _flashTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _flash = null);
    });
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

    // Like the old app, a built-in scanner shows no scan block at all (no
    // "ready to scan" row, no input field): the side key or F2 scans. An
    // invisible focus holder keeps F1/F2/F3/Del/Tab reaching the page's
    // FunctionKeyScope; scan notices still show.
    if (_mode == _ScanMode.hardware) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Focus(focusNode: _focus, autofocus: true, child: const SizedBox.shrink()),
            // The scan block is hidden here, so a lookup in SAP shows as a
            // bar: the user waits instead of scanning on.
            if (_busy) ...[
              const SizedBox(height: AppSpace.xs),
              LinearProgressIndicator(minHeight: 3, borderRadius: BorderRadius.circular(2)),
              Text(l.scanProcessing, style: context.text.labelSmall),
            ],
            _NoticeLine(notice: widget.notice),
          ],
        ),
      );
    }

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
                _ScanButton(
                  camera: _mode == _ScanMode.camera,
                  cameraOpen: _camera,
                  onTap: _busy ? null : scan,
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

class _ScanButton extends StatelessWidget {
  const _ScanButton({
    required this.camera,
    required this.cameraOpen,
    required this.onTap,
  });

  /// True: toggles the camera viewfinder; false (desktop): focuses the field for typing.
  final bool camera;
  final bool cameraOpen;
  final VoidCallback? onTap;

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
            message: camera ? (cameraOpen ? l.closeCamera : l.cameraScanTooltip) : l.scanHint,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                child: Row(
                  children: [
                    Icon(
                      camera ? (cameraOpen ? Icons.close_rounded : Icons.photo_camera_rounded) : Icons.keyboard_rounded,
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

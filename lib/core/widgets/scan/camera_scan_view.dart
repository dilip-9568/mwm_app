import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart' as ms;

import '../../../app/theme/tokens.dart';
import '../../utilities/context_ext.dart';

/// Compact live camera viewfinder shown inside the scan panel on phones
/// without a built-in scan engine. Reads one barcode, hands its raw value
/// (GS1 group separators intact) to [onCode] and lets the panel close it.
class CameraScanView extends StatefulWidget {
  const CameraScanView({super.key, required this.onCode, required this.onClose});

  final ValueChanged<String> onCode;
  final VoidCallback onClose;

  @override
  State<CameraScanView> createState() => _CameraScanViewState();
}

class _CameraScanViewState extends State<CameraScanView> {
  final _controller = ms.MobileScannerController(
    detectionSpeed: ms.DetectionSpeed.noDuplicates,
    // Higher than the 640×480 default so small GS1 DataMatrix labels decode.
    cameraResolution: const Size(1920, 1080),
    // Phones cannot focus closer than ~10 cm; held at 15–20 cm, ML Kit
    // zooms in on a small code by itself (Android).
    autoZoom: true,
    formats: const [
      ms.BarcodeFormat.dataMatrix,
      ms.BarcodeFormat.qrCode,
      ms.BarcodeFormat.code128,
      ms.BarcodeFormat.code39,
      ms.BarcodeFormat.ean13,
      ms.BarcodeFormat.ean8,
      ms.BarcodeFormat.upcA,
      ms.BarcodeFormat.upcE,
      ms.BarcodeFormat.itf14,
    ],
  );
  bool _done = false;

  /// The barcode's text. ML Kit leaves `rawValue` null when the payload is
  /// not valid UTF-8 – Hubergroup labels use `ñ` (Latin-1 0xF1) as the field
  /// separator – so fall back to decoding the bytes ourselves.
  static String? _textOf(ms.Barcode b) {
    final raw = b.rawValue;
    if (raw != null && raw.isNotEmpty) return raw;
    final bytes = switch (b.rawDecodedBytes) {
      ms.DecodedBarcodeBytes(:final bytes) => bytes,
      ms.DecodedVisionBarcodeBytes(:final bytes, :final rawBytes) => bytes ?? rawBytes,
      null => null,
    };
    if (bytes == null || bytes.isEmpty) return null;
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  void _detect(ms.BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final raw = _textOf(b);
      if (kDebugMode) {
        debugPrint('camera scan: ${b.format.name} text=${raw?.replaceAll('\u001D', '<GS>')}');
      }
      if (raw != null && raw.isNotEmpty) {
        _done = true;
        widget.onCode(raw);
        return;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: SizedBox(
        height: 190,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ms.MobileScanner(
              controller: _controller,
              onDetect: _detect,
              onDetectError: (error, stack) {
                if (kDebugMode) debugPrint('camera scan error: $error');
              },
              tapToFocus: true,
              errorBuilder: (context, error) => ColoredBox(
                color: Colors.black87,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Text(
                      error.errorCode == ms.MobileScannerErrorCode.permissionDenied
                          ? l.cameraPermissionDenied
                          : l.cameraUnavailable,
                      textAlign: TextAlign.center,
                      style: context.text.bodyMedium?.copyWith(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            // Aiming line, like a laser scanner.
            IgnorePointer(
              child: Center(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: AppSpace.xl),
                  decoration: BoxDecoration(
                    color: p.danger,
                    boxShadow: [BoxShadow(color: p.danger.withValues(alpha: 0.6), blurRadius: 8)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: AppSpace.xs,
              right: AppSpace.xs,
              bottom: AppSpace.xs,
              child: IgnorePointer(
                child: Text(
                  l.cameraScanHint,
                  textAlign: TextAlign.center,
                  style: context.text.labelSmall?.copyWith(
                    color: Colors.white,
                    shadows: const [Shadow(blurRadius: 4)],
                  ),
                ),
              ),
            ),
            Positioned(
              top: AppSpace.xs,
              right: AppSpace.xs,
              child: Row(
                children: [
                  _RoundButton(
                    icon: Icons.flashlight_on_rounded,
                    tooltip: l.torch,
                    onTap: _controller.toggleTorch,
                  ),
                  const SizedBox(width: AppSpace.xs),
                  _RoundButton(icon: Icons.close_rounded, tooltip: l.closeCamera, onTap: widget.onClose),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black54,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/mock_data/demo_barcodes.dart';
import '../../../core/scanner/scanner_service.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/scan/function_keys.dart';
import '../../../core/widgets/scan/scan_panel.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/widgets/scan_result_view.dart';
import '../application/barcode_info_controller.dart';

/// Identify and decode any barcode: items, GS1-128, SSCC/NVE, bins,
/// warehouses and serial numbers. Information only – nothing is posted.
class BarcodeInfoPage extends ConsumerStatefulWidget {
  const BarcodeInfoPage({super.key, this.initialCode});
  final String? initialCode;

  @override
  ConsumerState<BarcodeInfoPage> createState() => _BarcodeInfoPageState();
}

class _BarcodeInfoPageState extends ConsumerState<BarcodeInfoPage> {
  final _scanKey = GlobalKey<ScanPanelState>();

  @override
  void initState() {
    super.initState();
    final code = widget.initialCode;
    if (code != null && code.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(scannerServiceProvider).submit(code));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final s = ref.watch(barcodeInfoProvider);
    final ctrl = ref.read(barcodeInfoProvider.notifier);
    final demo = ref.watch(demoBarcodesProvider);

    final keys = [
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.demoScan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.chooseDemoBarcode, Icons.list_rounded, () => _scanKey.currentState?.openDemoPicker()),
      FnKey(LogicalKeyboardKey.delete, 'Del', l.clear, Icons.backspace_outlined, s.current == null ? null : ctrl.clear),
    ];

    return FunctionKeyScope(
      keys: keys,
      allowDelete: () => _scanKey.currentState?.isFieldEmpty ?? true,
      child: WorkflowScaffold(
        title: l.moduleBarcodeInfo,
        subtitle: l.moduleBarcodeInfoSub,
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: ScanPanel(
                key: _scanKey,
                onScan: ctrl.lookup,
                demoBarcodes: demo.showcase,
                notice: s.notice,
                hint: l.barcodeInfoHint,
              ),
            ),
            if (s.history.length > 1)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, 0),
                    itemCount: s.history.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, i) {
                      final h = s.history[i];
                      final selected = identical(h, s.current);
                      return ActionChip(
                        avatar: Icon(h.target.icon, size: 16, color: selected ? p.accent : p.textSecondary),
                        label: Text(
                          h.item?.code ?? h.bin?.code ?? h.parsed.normalized,
                          style: TextStyle(fontFamily: 'monospace', color: selected ? p.accent : null),
                        ),
                        side: BorderSide(color: selected ? p.accent : p.border),
                        onPressed: () => ctrl.show(h),
                      );
                    },
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.xxl),
              sliver: SliverToBoxAdapter(
                child: AnimatedSwitcher(
                  duration: AppDurations.base,
                  switchInCurve: AppDurations.curve,
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(a), child: c),
                  ),
                  child: s.current == null
                      ? EmptyState(
                          key: const ValueKey('empty'),
                          icon: Icons.qr_code_2_rounded,
                          title: l.barcodeInfoEmptyTitle,
                          message: l.barcodeInfoEmptyMessage,
                          action: OutlinedButton.icon(
                            onPressed: () => _scanKey.currentState?.openDemoPicker(),
                            icon: const Icon(Icons.list_rounded, size: 18),
                            label: Text(l.chooseDemoBarcode),
                          ),
                        )
                      : ScanResultView(key: ValueKey(s.current!.parsed.raw), result: s.current!),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

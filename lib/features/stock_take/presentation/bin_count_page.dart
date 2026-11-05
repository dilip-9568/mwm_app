import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/mock_data/demo_barcodes.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/location.dart';
import '../../../core/widgets/progress.dart';
import '../../../core/widgets/quantity.dart';
import '../../../core/widgets/scan/function_keys.dart';
import '../../../core/widgets/scan/scan_indicator.dart';
import '../../../core/widgets/scan/scan_panel.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/location.dart';
import '../application/stock_take_controller.dart';
import 'counting_bins_page.dart';

/// Count the content of one bin.
class BinCountPage extends ConsumerStatefulWidget {
  const BinCountPage({super.key, required this.docEntry, required this.binCode});
  final int docEntry;
  final String binCode;

  @override
  ConsumerState<BinCountPage> createState() => _BinCountPageState();
}

class _BinCountPageState extends ConsumerState<BinCountPage> {
  final _scanKey = GlobalKey<ScanPanelState>();
  bool _saving = false;

  (int, String) get _arg => (widget.docEntry, widget.binCode);
  BinCountController get _ctrl => ref.read(binCountProvider(_arg).notifier);

  List<DemoBarcode> _demo(DemoBarcodes d, BinCountState s) => [
        for (final l in s.lines.where((l) => s.counts[l.lineNum] == null).take(3))
          d.gs1(l.itemCode, batch: l.batch, count: l.expectedQty.round() > 0 ? l.expectedQty.round() : 1),
        if (s.lines.isNotEmpty) d.item(s.lines.first.itemCode),
        d.item('TOL-9002'),
        d.bin(s.bin),
        d.invalid,
      ];

  Future<void> _edit(BinCountState s, CountLine line) async {
    _ctrl.select(line.lineNum);
    final item = s.items[line.itemCode];
    final current = line.lineNum < 0 ? line.countedQty : s.counts[line.lineNum];
    final q = await showQuantityKeypad(
      context,
      title: line.itemCode,
      subtitle: item?.description,
      initial: current ?? 0,
      uom: item?.uom ?? '',
      allowDecimal: item?.decimalQty ?? false,
    );
    if (q != null) _ctrl.setCount(line.lineNum, q);
    _scanKey.currentState?.focus();
  }

  Future<void> _removeAll() async {
    if (await confirmRemoveAll(context)) _ctrl.clearAll();
    _scanKey.currentState?.focus();
  }

  Future<void> _removeSelected(BinCountState s) async {
    final line = [...s.lines, ...s.unexpected].where((x) => x.lineNum == s.selected).firstOrNull;
    if (line == null) return;
    if (await confirmRemoveSelected(context, line.itemCode)) _ctrl.clearCount(line.lineNum);
    _scanKey.currentState?.focus();
  }

  Future<void> _save(BinCountState s) async {
    final l = context.l10n;
    final uncounted = s.lines.where((x) => s.counts[x.lineNum] == null).length;
    final ok = await showConfirmDialog(
      context,
      title: l.saveCountTitle,
      message: uncounted == 0 ? l.saveCountMessage(s.bin) : l.saveCountUncounted(uncounted),
      confirmLabel: l.saveCount,
      icon: Icons.save_rounded,
      tone: uncounted == 0 ? Tone.accent : Tone.warning,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    await _ctrl.save();
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    showToast(context, l.binSaved(s.bin), tone: Tone.success);
    context.pop();
  }

  bool _hasCount(BinCountState s, int? lineNum) {
    if (lineNum == null) return false;
    if (lineNum < 0) return s.unexpected.any((u) => u.lineNum == lineNum);
    return s.counts[lineNum] != null;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final async = ref.watch(binCountProvider(_arg));
    final demo = ref.watch(demoBarcodesProvider);
    final s = async.value;

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', s?.blind ?? false ? l.showExpected : l.blindCount, Icons.visibility_rounded,
          s == null ? null : _ctrl.toggleBlind),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.demoScan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnSave, Icons.save_rounded, s == null || _saving ? null : () => _save(s)),
    ];

    return FunctionKeyScope(
      keys: keys,
      child: WorkflowScaffold(
        title: widget.binCode,
        object: SapObject.inventoryCounting,
        subtitle: s == null ? null : '${Fmt.doc(SapObject.inventoryCounting, s.counting.docNum)} · ${s.counting.title}',
        // The counted bin, fixed for this screen.
        header: s == null ? null : LocationHeader(from: LocationRef(s.counting.warehouseCode, s.bin), usesFrom: true, locked: true),
        actions: [
          const ScanIndicator(),
          if (s != null)
            IconButton(
              tooltip: s.blind ? l.showExpected : l.blindCount,
              onPressed: _ctrl.toggleBlind,
              icon: Icon(s.blind ? Icons.visibility_off_rounded : Icons.visibility_rounded),
            ),
        ],
        body: AsyncValueView(
          value: async,
          onRetry: () => ref.invalidate(binCountProvider(_arg)),
          data: (s) {
            final all = [...s.lines, ...s.unexpected];
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, 0),
                  child: AppCard(
                    padding: const EdgeInsets.all(AppSpace.sm),
                    child: Row(
                      children: [
                        ProgressRing(
                          value: s.totalLines == 0 ? 0 : s.countedLines / s.totalLines,
                          size: 44,
                          child: Text('${s.countedLines}', style: context.text.labelLarge),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l.itemsCountedOf(s.countedLines, s.totalLines), style: context.text.titleSmall),
                              Text(
                                s.blind ? l.blindCountActive : l.expectedVisible,
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (s.unexpected.isNotEmpty) StatusBadge(label: l.unexpectedCount(s.unexpected.length), tone: Tone.warning),
                      ],
                    ),
                  ),
                ),
                ScanPanel(key: _scanKey, onScan: _ctrl.handleScan, demoBarcodes: _demo(demo, s), notice: s.notice),
                SectionHeader(title: l.binContents, count: all.length),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.lg),
                    itemCount: all.length,
                    itemBuilder: (_, i) {
                      final line = all[i];
                      final counted = line.lineNum < 0 ? line.countedQty : s.counts[line.lineNum];
                      final variance = counted == null ? null : counted - line.expectedQty;
                      final item = s.items[line.itemCode];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.xs),
                        child: ItemLineTile(
                          code: line.itemCode,
                          description: item?.description ?? '',
                          selected: s.selected == line.lineNum,
                          statusColor: counted == null
                              ? p.borderStrong
                              : (line.unexpected || (variance ?? 0) != 0 ? p.warning : p.success),
                          onTap: () => _edit(s, line),
                          onLongPress: counted == null ? null : () => _ctrl.clearCount(line.lineNum),
                          chips: [
                            if (line.batch != null) LineChip(icon: Icons.layers_rounded, text: line.batch!),
                            if (line.unexpected) LineChip(icon: Icons.new_releases_outlined, text: l.unexpected, tone: Tone.warning),
                            if (counted == null) LineChip(icon: Icons.radio_button_unchecked_rounded, text: l.notCounted),
                            if (variance != null && variance != 0 && !s.blind)
                              LineChip(
                                icon: Icons.difference_rounded,
                                text: '${variance > 0 ? '+' : ''}${Fmt.qty(variance)}',
                                tone: variance > 0 ? Tone.info : Tone.danger,
                              ),
                          ],
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!s.blind && !line.unexpected) ...[
                                CountFigure(label: l.expected, value: Fmt.qty(line.expectedQty)),
                                const SizedBox(width: AppSpace.sm),
                              ],
                              CountFigure(
                                label: l.counted,
                                value: counted == null ? '–' : Fmt.qty(counted),
                                color: counted == null ? p.textTertiary : p.accent,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
        bottomBar: s == null
            ? null
            : ScanActionBar(
                keys: keys,
                summary: l.itemsCountedOf(s.countedLines, s.totalLines),
                detail: s.bin,
                saveTooltip: l.saveCount,
                saving: _saving,
                onSave: () => _save(s),
                onRemoveAll: s.countedLines == 0 ? null : _removeAll,
                onRemoveSelected: _hasCount(s, s.selected) ? () => _removeSelected(s) : null,
              ),
      ),
    );
  }
}

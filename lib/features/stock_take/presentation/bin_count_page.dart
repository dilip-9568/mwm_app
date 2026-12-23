import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/scanner/scan_feedback.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/utilities/sap_trace.dart';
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
import '../../../shared/models/item.dart';
import '../../../shared/models/location.dart';
import '../../../shared/repositories/service_layer/service_layer_client.dart';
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
  final _scroll = ScrollController();
  bool _saving = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  (int, String) get _arg => (widget.docEntry, widget.binCode);
  BinCountController get _ctrl => ref.read(binCountProvider(_arg).notifier);

  /// The count typed on a line that has none yet. Once counted, its rows
  /// below are changed instead, so a count is never entered twice.
  Future<void> _enterCount(BinCountState s, CountLine line) async {
    _ctrl.select(line.lineNum);
    if (s.rowsOf(line.lineNum).isNotEmpty) return;
    if (_ctrl.needsScan(line.itemCode)) {
      _ctrl.sayScanRequired(line.itemCode);
      // Its batches or serials are scanned; only "none here" has no label.
      if (s.countedOf(line.lineNum) == null) {
        final l = context.l10n;
        final none = await showConfirmDialog(
          context,
          title: l.countZeroTitle,
          message: l.countZeroMessage(line.itemCode, s.bin),
          confirmLabel: l.countZeroConfirm,
          tone: Tone.warning,
        );
        if (none) _ctrl.addEntered(line.lineNum, 0);
      }
      _scanKey.currentState?.focus();
      return;
    }
    final item = s.items[line.itemCode];
    final q = await showQuantityKeypad(
      context,
      title: line.itemCode,
      subtitle: item?.description,
      uom: item?.uom ?? '',
    );
    if (q != null) _ctrl.addEntered(line.lineNum, q);
    _scanKey.currentState?.focus();
  }

  /// Changes one counted row only.
  Future<void> _editRow(BinCountState s, CountRow row) async {
    _ctrl.selectRow(row.id);
    if (row.serial != null) return;
    final item = s.items[row.itemCode];
    final q = await showQuantityKeypad(
      context,
      title: row.itemCode,
      subtitle: row.batch ?? item?.description,
      initial: row.quantity,
      uom: item?.uom ?? '',
      step: row.step,
    );
    if (q != null) _ctrl.setRowQty(row.id, q);
    _scanKey.currentState?.focus();
  }

  Future<void> _removeAll() async {
    if (await confirmRemoveAll(context)) _ctrl.clearAll();
    _scanKey.currentState?.focus();
  }

  /// The selected counted row, else the whole count of the selected line.
  Future<void> _removeSelected(BinCountState s) async {
    final row = s.row(s.selectedRow);
    final line = [...s.lines, ...s.found].where((x) => x.lineNum == (row?.lineNum ?? s.selected)).firstOrNull;
    if (line == null) return;
    if (await confirmRemoveSelected(context, line.itemCode)) {
      row == null ? _ctrl.clearCount(line.lineNum) : _ctrl.removeRow(row.id);
    }
    _scanKey.currentState?.focus();
  }

  Future<void> _save(BinCountState s) async {
    final l = context.l10n;
    final uncounted = s.lines.where((x) => s.countedOf(x.lineNum) == null).length;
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
    try {
      await SapTrace.action('save bin count ${s.bin}', _ctrl.save, posting: true);
    } catch (e) {
      // The count stays on the screen, so it can be saved again.
      if (!mounted) return;
      unawaited(ref.read(scanFeedbackProvider).signal(FeedbackSignal.failed));
      setState(() => _saving = false);
      await _showSaveError(e);
      return;
    }
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    showToast(context, l.binSaved(s.bin), tone: Tone.success);
    context.pop();
  }

  Future<void> _showSaveError(Object e) {
    final l = context.l10n;
    final denied = e is SapException && e.notPermitted;
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(denied ? Icons.lock_outline_rounded : Icons.error_rounded, color: context.palette.danger),
        title: Text(denied ? l.noPermissionTitle : l.countNotSavedTitle),
        content: SelectableText(switch (e) {
          _ when denied => l.noPermissionToPost(SapObject.inventoryCounting.label(l)),
          SapException(:final message) => message,
          _ => l.postingFailed,
        }),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(l.ok))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final async = ref.watch(binCountProvider(_arg));
    final s = async.value;
    ref.listen(binCountProvider(_arg), (prev, next) {
      final a = prev?.value, b = next.value;
      if (a == null || b == null || !identical(a.counting, b.counting)) return;
      if (b.rows.length > a.rows.length) scrollToLastRow(_scroll);
    });

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', s?.blind ?? false ? l.showExpected : l.blindCount, Icons.visibility_rounded,
          s == null ? null : _ctrl.toggleBlind),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnSave, Icons.save_rounded,
          s == null || _saving || !s.canSave ? null : () => _save(s)),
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
            final all = [...s.lines, ...s.found];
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
                        if (s.unexpectedCount > 0) StatusBadge(label: l.unexpectedCount(s.unexpectedCount), tone: Tone.warning),
                      ],
                    ),
                  ),
                ),
                ScanPanel(key: _scanKey, onScan: _ctrl.handleScan, notice: s.notice),
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.only(bottom: AppSpace.lg),
                    children: [
                      SectionHeader(title: l.binContents, count: all.length),
                      for (final line in all) _inset(_lineTile(s, line)),
                      // Every scan is its own row (old app), the latest last.
                      if (s.rows.isNotEmpty) ...[
                        SectionHeader(title: l.scannedRows, count: s.rows.length),
                        for (final row in s.rows)
                          _inset(
                            _CountRowTile(
                              row: row,
                              item: s.items[row.itemCode],
                              selected: s.selectedRow == row.id,
                              onTap: () => _editRow(s, row),
                              onQty: (q) => _ctrl.setRowQty(row.id, q),
                              onRemove: () => _ctrl.removeRow(row.id),
                            ),
                            key: ValueKey('row-${row.id}'),
                          ),
                      ],
                    ],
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
                onSave: s.canSave ? () => _save(s) : null,
                onRemoveAll: s.countedLines == 0 ? null : _removeAll,
                onRemoveSelected: s.row(s.selectedRow) != null || (s.selected != null && s.countedOf(s.selected!) != null)
                    ? () => _removeSelected(s)
                    : null,
              ),
      ),
    );
  }

  Widget _inset(Widget tile, {Key? key}) =>
      Padding(key: key, padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.xs), child: tile);

  Widget _lineTile(BinCountState s, CountLine line) {
    final l = context.l10n;
    final p = context.palette;
    final counted = s.countedOf(line.lineNum);
    final variance = counted == null ? null : counted - line.expectedQty;
    return ItemLineTile(
      code: line.itemCode,
      description: s.items[line.itemCode]?.description ?? '',
      selected: s.selected == line.lineNum && s.selectedRow == null,
      statusColor: counted == null
          ? p.borderStrong
          : (line.unexpected || (variance ?? 0) != 0 ? p.warning : p.success),
      onTap: () => _enterCount(s, line),
      onLongPress: counted == null ? null : () => _ctrl.clearCount(line.lineNum),
      footer: LineLocations(usesFrom: true, from: line.binCode, missing: l.lineScanBin),
      chips: [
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
    );
  }
}

/// One counted row: its own batch or serial, and quantity.
class _CountRowTile extends StatelessWidget {
  const _CountRowTile({
    required this.row,
    required this.item,
    required this.selected,
    required this.onTap,
    required this.onQty,
    required this.onRemove,
  });

  final CountRow row;
  final Item? item;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<double> onQty;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // A scan always names its batch or serial; only a count SAP holds
    // without them has none.
    final missingBatch = (item?.isBatch ?? false) && row.batch == null;
    final missingSerial = (item?.isSerial ?? false) && row.serial == null;
    return SwipeToRemove(
      id: 'row-${row.id}',
      onRemove: onRemove,
      child: ItemLineTile(
        code: row.itemCode,
        description: item?.description ?? '',
        selected: selected,
        statusColor: missingBatch || missingSerial ? p.danger : p.success,
        onTap: onTap,
        onLongPress: onTap,
        chips: [
          if (row.batch != null) LineChip(icon: Icons.layers_rounded, text: row.batch!),
          if (missingBatch) LineChip(icon: Icons.layers_rounded, text: context.l10n.batchMissing, tone: Tone.danger),
          if (row.serial != null) LineChip(icon: Icons.tag_rounded, text: row.serial!),
          if (missingSerial) LineChip(icon: Icons.tag_rounded, text: context.l10n.serialMissing, tone: Tone.danger),
          if (row.expiry != null) LineChip(icon: Icons.event_rounded, text: Fmt.shortDate(row.expiry!)),
        ],
        trailing: RowQuantity(
          value: row.quantity,
          step: row.step,
          uom: item?.uom ?? '',
          fixed: row.serial != null,
          onChanged: onQty,
          onTapValue: onTap,
        ),
      ),
    );
  }
}

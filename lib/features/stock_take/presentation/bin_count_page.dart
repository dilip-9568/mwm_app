import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/scanner/scan_feedback.dart';
import '../../../core/scanner/scan_notice.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/utilities/sap_trace.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/location.dart';
import '../../../core/widgets/posting.dart';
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
import '../../../shared/repositories/document_repositories.dart';
import '../../../shared/repositories/service_layer/service_layer_client.dart';
import '../application/stock_take_controller.dart';
import 'count_tiles.dart';
import 'counting_bins_page.dart';

/// Count the content of one bin.
class BinCountPage extends ConsumerStatefulWidget {
  const BinCountPage({super.key, required this.docEntry, required this.binCode, this.binScanned = false});
  final int docEntry;
  final String binCode;

  /// The bin's label was scanned to get here. Otherwise it is scanned here
  /// before the first item.
  final bool binScanned;

  @override
  ConsumerState<BinCountPage> createState() => _BinCountPageState();
}

class _BinCountPageState extends ConsumerState<BinCountPage> {
  final _scanKey = GlobalKey<ScanPanelState>();
  final _scroll = ScrollController();
  bool _saving = false;
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    if (!widget.binScanned) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ctrl.confirmBin();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  (int, String) get _arg => (widget.docEntry, widget.binCode);
  BinCountController get _ctrl => ref.read(binCountProvider(_arg).notifier);

  Future<ScanTone> _onScan(String raw) async {
    final tone = await _ctrl.handleScan(raw);
    final next = mounted ? _ctrl.takeNextBin() : null;
    if (next != null) unawaited(_moveTo(next));
    return tone;
  }

  /// Another bin was scanned: this one is saved first, then that one opens.
  Future<void> _moveTo(String bin) async {
    if (!await _mayLeave() || !mounted) return;
    context.pushReplacement(binCountPath(widget.docEntry, bin, scanned: true));
  }

  Future<void> _back() async {
    if (await _mayLeave() && mounted) context.pop();
  }

  /// Asks to save a count SAP does not hold yet. False: stay here.
  Future<bool> _mayLeave() async {
    final s = ref.read(binCountProvider(_arg)).value;
    if (_saving) return false;
    if (s == null || !s.dirty) return true;
    final l = context.l10n;
    final uncounted = _uncounted(s);
    final save = await _choose(
      icon: Icons.save_rounded,
      title: l.leaveCountTitle,
      message: [
        l.leaveCountMessage(s.bin),
        if (uncounted > 0) l.saveCountUncounted(uncounted),
        if (s.locksOnSave) l.saveCountLocks,
      ].join('\n\n'),
      yes: l.saveCount,
      no: l.leaveUnsaved,
      cancel: true,
    );
    if (save == null || !mounted) return false;
    return save ? _store(s) : true;
  }

  /// Two answers below each other; null when closed without one.
  Future<bool?> _choose({
    required IconData icon,
    required String title,
    required String message,
    required String yes,
    required String no,
    bool cancel = false,
  }) =>
      showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          icon: Icon(icon, color: context.palette.warning),
          title: Text(title, textAlign: TextAlign.center),
          content: Text(message, textAlign: TextAlign.center),
          actions: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
                const SizedBox(height: AppSpace.xs),
                OutlinedButton(onPressed: () => Navigator.pop(context, false), child: Text(no)),
                if (cancel) TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.cancel)),
              ],
            ),
          ],
        ),
      );

  Future<void> _tell({required IconData icon, required Color color, required String title, required String message}) =>
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          icon: Icon(icon, color: color),
          title: Text(title, textAlign: TextAlign.center),
          content: SelectableText(message),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.ok))],
        ),
      );

  /// New scans are added to a saved count, so what is counted already would
  /// count double when scanned again.
  Future<void> _tellPartCounted(BinCountState s) async {
    final l = context.l10n;
    await _tell(
      icon: Icons.info_rounded,
      color: context.palette.warning,
      title: l.binPartCountedTitle,
      message: l.binPartCountedMessage(s.bin),
    );
    if (mounted) _scanKey.currentState?.focus();
  }

  Future<void> _recountItem(BinCountState s, CountLine line) async {
    final l = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l.recountItemTitle,
      message: l.recountItemMessage(line.itemCode, s.bin),
      confirmLabel: l.recountItem,
      icon: Icons.restart_alt_rounded,
      tone: Tone.warning,
    );
    if (!mounted) return;
    if (ok) _ctrl.clearCount(line.lineNum);
    _scanKey.currentState?.focus();
  }

  int _uncounted(BinCountState s) => s.lines.where((x) => s.countedOf(x.lineNum) == null).length;

  /// The count typed on a line that has none yet. A counted line can be
  /// counted again from zero, so a count is never entered twice.
  Future<void> _enterCount(BinCountState s, CountLine line) async {
    _ctrl.select(line.lineNum);
    if (s.countedOf(line.lineNum) != null) return _recountItem(s, line);
    if (!s.binConfirmed) {
      _ctrl.sayBinFirst(line.itemCode);
      return;
    }
    if (_ctrl.needsScan(line.itemCode)) {
      _ctrl.sayScanRequired(line.itemCode);
      // Its batches or serials are scanned; only "none here" has no label.
      final l = context.l10n;
      final none = await showConfirmDialog(
        context,
        title: l.countZeroTitle,
        message: l.countZeroMessage(line.itemCode, s.bin),
        confirmLabel: l.countZeroConfirm,
        tone: Tone.warning,
      );
      if (none) _ctrl.addEntered(line.lineNum, 0);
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

  /// One scan is changed directly; of several, the one to change is chosen.
  Future<void> _openGroup(BinCountState s, CountGroup group) async {
    if (group.rows.length == 1) return _editRow(s, group.rows.single);
    _ctrl.selectRow(group.rows.last.id);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => CountScansSheet(arg: _arg, groupId: group.id, onEdit: (row) => _editRow(s, row)),
    );
    _scanKey.currentState?.focus();
  }

  String _describe(BinCountState s, CountGroup g) =>
      [g.itemCode, ?g.batch, ?g.serial, groupQuantity(g, s.items[g.itemCode])].join(' · ');

  Future<void> _removeAll() async {
    if (await confirmRemoveAll(context)) _ctrl.clearAll();
    _scanKey.currentState?.focus();
  }

  /// The selected counted row, else the whole count of the selected line.
  Future<void> _removeSelected(BinCountState s) async {
    final row = s.row(s.selectedRow);
    final line = [...s.lines, ...s.found].where((x) => x.lineNum == (row?.lineNum ?? s.selected)).firstOrNull;
    if (line == null) return;
    // One scan of a card with several: say which quantity goes.
    final what = row == null ? line.itemCode : _describe(s, CountGroup([row]));
    if (await confirmRemoveSelected(context, what)) {
      row == null ? _ctrl.clearCount(line.lineNum) : _ctrl.removeRow(row.id);
    }
    _scanKey.currentState?.focus();
  }

  Future<void> _save(BinCountState s) async {
    final l = context.l10n;
    final uncounted = _uncounted(s);
    final ok = await showConfirmDialog(
      context,
      title: l.saveCountTitle,
      message: [
        uncounted == 0 ? l.saveCountMessage(s.bin) : l.saveCountUncounted(uncounted),
        if (s.locksOnSave) l.saveCountLocks,
      ].join('\n\n'),
      confirmLabel: l.saveCount,
      icon: Icons.save_rounded,
      tone: uncounted == 0 ? Tone.accent : Tone.warning,
    );
    if (!ok || !mounted) return;
    if (await _store(s) && mounted) context.pop();
  }

  /// Saves the bin; false when SAP did not take it, which is shown.
  Future<bool> _store(BinCountState s) async {
    final l = context.l10n;
    setState(() => _saving = true);
    try {
      checkMayPost(ProviderScope.containerOf(context, listen: false), SapObject.inventoryCounting);
      await SapTrace.action('save bin count ${s.bin}', _ctrl.save, posting: true);
    } catch (e) {
      // The count stays on the screen, so it can be saved again.
      if (!mounted) return false;
      unawaited(ref.read(scanFeedbackProvider).signal(FeedbackSignal.failed));
      setState(() => _saving = false);
      await _showSaveError(e);
      return false;
    }
    if (!mounted) return false;
    HapticFeedback.mediumImpact();
    showToast(context, l.binSaved(s.bin), tone: Tone.success);
    return true;
  }

  Future<void> _showSaveError(Object e) {
    final l = context.l10n;
    final denied = e is SapException && e.notPermitted;
    // Counted on another device since this page was opened.
    final counted = e is BinCountedException;
    if (counted) ref.invalidate(countingProvider(widget.docEntry));
    return _tell(
      icon: denied ? Icons.lock_outline_rounded : Icons.error_rounded,
      color: context.palette.danger,
      title: denied
          ? l.noPermissionTitle
          : counted
              ? l.binCountedTitle
              : l.countNotSavedTitle,
      message: switch (e) {
        _ when denied => l.noPermissionToPost(SapObject.inventoryCounting.label(l)),
        BinCountedException() => '${l.countNotSavedCounted}\n\n${l.noticeBinCounted(widget.binCode)}',
        SapException(:final message) => message,
        _ => l.postingFailed,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final async = ref.watch(binCountProvider(_arg));
    // Of a locked bin nothing is shown but that it is locked.
    final s = (async.value?.locked ?? false) ? null : async.value;
    ref.listen(binCountProvider(_arg), (prev, next) {
      final a = prev?.value, b = next.value;
      if (b != null && !_opened) {
        _opened = true;
        // The list that led here does not know yet.
        if (b.locked) ref.invalidate(countingProvider(widget.docEntry));
        if (b.partCounted) unawaited(_tellPartCounted(b));
      }
      if (a == null || b == null || !identical(a.counting, b.counting)) return;
      // A new scan comes last; + adds to a card where it is.
      if (b.rows.length > a.rows.length && b.rows.last.id != a.rows.lastOrNull?.id) scrollToLastRow(_scroll);
    });

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', s?.blind ?? false ? l.showExpected : l.blindCount, Icons.visibility_rounded,
          s == null ? null : _ctrl.toggleBlind),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnSave, Icons.save_rounded,
          s == null || _saving || !s.canSave ? null : () => _save(s)),
    ];

    return PopScope(
      canPop: !_saving && !(s?.dirty ?? false),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: FunctionKeyScope(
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
              if (s.locked) {
                return ListView(
                  padding: const EdgeInsets.all(AppSpace.md),
                  children: [
                    InfoBanner(
                      title: l.binCountedTitle,
                      message: l.noticeBinCounted(s.bin),
                      tone: Tone.warning,
                    ),
                  ],
                );
              }
              final all = [...s.lines, ...s.found];
              final groups = s.groups;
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
                                Text(
                                  l.countedTotal(s.total),
                                  key: const ValueKey('counted-total'),
                                  style: context.text.titleSmall,
                                ),
                                Text(
                                  !s.binConfirmed
                                      ? l.scanThisBinFirst(s.bin)
                                      : s.blind
                                          ? l.blindCountActive
                                          : l.itemsCountedOf(s.countedLines, s.totalLines),
                                  style: context.text.bodySmall
                                      ?.copyWith(color: s.binConfirmed ? null : context.palette.warning),
                                ),
                              ],
                            ),
                          ),
                          if (s.unexpectedCount > 0) StatusBadge(label: l.unexpectedCount(s.unexpectedCount), tone: Tone.warning),
                        ],
                      ),
                    ),
                  ),
                  ScanPanel(key: _scanKey, onScan: _onScan, notice: s.notice),
                  Expanded(
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.only(bottom: AppSpace.lg),
                      children: [
                        SectionHeader(title: l.binContents, count: all.length),
                        for (final line in all) _inset(CountLineTile(state: s, line: line, onTap: () => _enterCount(s, line))),
                        // One card per item and batch, the latest scan last.
                        if (s.rows.isNotEmpty) ...[
                          SectionHeader(title: l.scannedRows, count: groups.length),
                          for (final g in groups)
                            _inset(
                              CountGroupTile(
                                group: g,
                                item: s.items[g.itemCode],
                                selected: g.rows.any((r) => r.id == s.selectedRow),
                                onTap: () => _openGroup(s, g),
                                onMore: () => _ctrl.addOne(g),
                                onLess: () => _ctrl.takeOne(g),
                                onRemove: () => _ctrl.removeRows(g.rows.map((r) => r.id)),
                                confirmRemove: () => confirmRemoveSelected(context, _describe(s, g)),
                              ),
                              key: ValueKey('group-${g.id}'),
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
      ),
    );
  }

  Widget _inset(Widget tile, {Key? key}) =>
      Padding(key: key, padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.xs), child: tile);
}

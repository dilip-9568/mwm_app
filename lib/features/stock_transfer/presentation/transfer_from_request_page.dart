import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/document_card.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/location.dart';
import '../../../core/widgets/posting.dart';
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
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/scan_drafts.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/widgets/paused_scans.dart';
import '../application/transfer_from_request_controller.dart';

/// Stock transfer (OWTR) based on an inventory transfer request (OWTQ).
class TransferFromRequestPage extends ConsumerStatefulWidget {
  const TransferFromRequestPage({super.key, required this.docEntry});
  final int docEntry;

  @override
  ConsumerState<TransferFromRequestPage> createState() => _TransferFromRequestPageState();
}

class _TransferFromRequestPageState extends ConsumerState<TransferFromRequestPage> {
  final _scanKey = GlobalKey<ScanPanelState>();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  TransferFromRequestController get _ctrl => ref.read(transferFromRequestProvider(widget.docEntry).notifier);

  Future<void> _pickDestination(TfrState s) async {
    final loc = await showLocationPicker(
      context,
      title: context.l10n.selectTarget,
      initial: s.destination,
      fixedWarehouse: s.request.toWarehouse,
    );
    if (loc != null) _ctrl.setDestination(loc);
  }

  Future<void> _pickSource(TfrState s, TransferRequestLine line) async {
    final stock = await ref.read(itemStockProvider(line.itemCode).future);
    if (!mounted) return;
    final loc = await showLocationPicker(
      context,
      title: context.l10n.changeSourceBin,
      initial: LocationRef(s.request.fromWarehouse, s.chosenBin(line.lineNum)),
      fixedWarehouse: s.request.fromWarehouse,
      highlightBins: {for (final r in stock) r.binCode},
    );
    if (loc?.binCode != null) await _ctrl.setSourceBin(line.lineNum, loc!.binCode!);
  }

  /// A quantity typed on a line: a new row, up to what the line still needs
  /// and its source bin holds.
  Future<void> _enterQty(TfrState s, TransferRequestLine line) async {
    _ctrl.select(line.lineNum);
    // Batch- and serial-managed items are scanned; their rows can be edited.
    if (_ctrl.needsScan(line.lineNum)) {
      _ctrl.sayScanRequired(line.lineNum);
      _scanKey.currentState?.focus();
      return;
    }
    final max = _ctrl.maxEntry(line.lineNum);
    if (max <= 0) return;
    final item = s.items[line.itemCode];
    final q = await showQuantityKeypad(
      context,
      title: line.itemCode,
      subtitle: item?.description,
      max: max,
      uom: item?.uom ?? '',
    );
    if (q != null) _ctrl.addEntered(line.lineNum, q);
    _scanKey.currentState?.focus();
  }

  /// Changes one scanned row only.
  Future<void> _editRow(TfrState s, TransferRow row) async {
    _ctrl.selectRow(row.id);
    if (row.serial != null) return;
    final code = s.line(row.lineNum).itemCode;
    final q = await showQuantityKeypad(
      context,
      title: code,
      subtitle: [row.fromBin, ?row.batch].join(' · '),
      initial: row.quantity,
      max: _ctrl.maxOf(row),
      uom: s.items[code]?.uom ?? '',
      step: row.step,
    );
    if (q != null) _ctrl.setRowQty(row.id, q);
    _scanKey.currentState?.focus();
  }

  Future<void> _removeAll() async {
    if (await confirmRemoveAll(context)) _ctrl.clearAll();
    _scanKey.currentState?.focus();
  }

  /// The selected scanned row, else every row of the selected line.
  Future<void> _removeSelected(TfrState s) async {
    final row = s.row(s.selectedRow);
    final line = s.request.lines.where((x) => x.lineNum == (row?.lineNum ?? s.selected)).firstOrNull;
    if (line == null) return;
    if (await confirmRemoveSelected(context, line.itemCode)) {
      row == null ? _ctrl.clearLine(line.lineNum) : _ctrl.removeRow(row.id);
    }
    _scanKey.currentState?.focus();
  }

  Future<void> _preview(TfrState s) async {
    final l = context.l10n;
    final whs = ref.read(warehouseMapProvider);
    await showTransactionReview(
      context,
      TransactionReviewPage(
        title: l.moduleTransferFromRequest,
        object: SapObject.stockTransfer,
        issues: _ctrl.validate(),
        facts: [
          ReviewFact(l.baseDocument, Fmt.doc(SapObject.transferRequest, s.request.docNum), icon: Icons.link_rounded, mono: true),
          ReviewFact(l.from, '${s.request.fromWarehouse} · ${whs[s.request.fromWarehouse]?.name ?? ''}', icon: Icons.logout_rounded),
          ReviewFact(l.to, s.destinationLabel, icon: Icons.login_rounded, mono: true),
          ReviewFact(l.postedBy, ref.read(currentUserNameProvider), icon: Icons.person_outline_rounded),
        ],
        lines: [
          for (final line in s.openLines)
            for (final row in s.rowsOf(line.lineNum))
              ReviewLine(
                code: line.itemCode,
                description: s.items[line.itemCode]?.description ?? '',
                quantity: row.quantity,
                uom: s.items[line.itemCode]?.uom ?? '',
                chips: _rowChips(row),
                footer: LineLocations(
                  usesFrom: true,
                  usesTo: true,
                  from: row.fromBin,
                  to: row.to?.label,
                  missing: l.lineScanBin,
                ),
              ),
        ],
        returnTo: '/transfer-from-request',
        onPost: _ctrl.post,
      ),
    );
    if (mounted) await _askAboutScans();
  }

  /// What only the user can settle about the scans of a paused transfer. No
  /// scan is taken before it is answered. Not over the review: posting from
  /// there may find it out too, and then it is asked back here.
  bool _asking = false;
  Future<void> _askAboutScans() async {
    final s = ref.read(transferFromRequestProvider(widget.docEntry)).value;
    if (s == null || _asking || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final l = context.l10n;
    final unsure = [for (final r in s.rows) if (s.unsure.contains(r.id)) r];
    _asking = true;
    await askAboutScans(
      context,
      gone: s.gone,
      unsure: [for (final r in unsure) (itemCode: s.line(r.lineNum).itemCode, row: r)],
      openNow: [
        for (final n in {for (final r in unsure) r.lineNum})
          '${s.line(n).itemCode}\n${l.openInSapNow(Fmt.qty(s.line(n).openQty), Fmt.qty(s.line(n).quantity))}',
      ],
      onGone: _ctrl.dropGone,
      onSettled: (inSap) => _ctrl.settleUnsure(inSap: inSap),
    );
    _asking = false;
    if (mounted) _scanKey.currentState?.focus();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final async = ref.watch(transferFromRequestProvider(widget.docEntry));
    final whs = ref.watch(warehouseMapProvider);
    final s = async.value;
    ref.listen(transferFromRequestProvider(widget.docEntry), (prev, next) {
      final a = prev?.value, b = next.value;
      if (b != null && (b.gone.isNotEmpty || b.unsure.isNotEmpty)) unawaited(_askAboutScans());
      if (a == null || b == null || !identical(a.request, b.request)) return;
      if (b.rows.length > a.rows.length) scrollToLastRow(_scroll);
    });
    final row = s?.row(s.selectedRow);
    final lineHasRows = s?.selected != null && s!.rowsOf(s.selected!).isNotEmpty;

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnLocation, Icons.place_rounded, s == null ? null : () => _pickDestination(s)),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnPreview, Icons.fact_check_rounded,
          s == null || s.activeLines == 0 ? null : () => _preview(s)),
      FnKey(LogicalKeyboardKey.delete, 'Del', l.fnClearLine, Icons.backspace_outlined,
          row != null
              ? () => _ctrl.removeRow(row.id)
              : lineHasRows
                  ? () => _ctrl.clearLine(s.selected!)
                  : null),
    ];

    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        final paused = ref.read(transferDraftsProvider)[widget.docEntry];
        if (popped && paused != null) showPausedToast(context, paused.rows.length);
      },
      child: FunctionKeyScope(
        keys: keys,
        allowDelete: () => _scanKey.currentState?.isFieldEmpty ?? true,
        child: WorkflowScaffold(
          title: l.moduleTransferFromRequest,
          object: SapObject.stockTransfer,
          subtitle: s == null ? null : Fmt.doc(SapObject.transferRequest, s.request.docNum),
          actions: const [ScanIndicator()],
          header: s == null
              ? null
              : LocationHeader(
                  // ⊖ follows the selected row or line.
                  from: LocationRef(s.request.fromWarehouse, row?.fromBin ?? s.chosenBin(s.selected)),
                  to: s.destination,
                  usesFrom: true,
                  usesTo: true,
                  locked: s.destinationLocked,
                  onPickFrom: s.selected == null
                      ? null
                      : () => _pickSource(s, s.line(s.selected!)),
                  onPickTo: () => _pickDestination(s),
                  onToggleLock: _ctrl.toggleLock,
                ),
          body: AsyncValueView(
            value: async,
            onRetry: () => ref.invalidate(transferFromRequestProvider(widget.docEntry)),
            data: (s) => Column(
              children: [
                // Fixed, so its message stays in sight while the rows scroll.
                ScanPanel(key: _scanKey, onScan: _ctrl.handleScan, notice: s.notice),
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.only(bottom: AppSpace.lg),
                    children: [
                      DocumentHeader(
                        object: SapObject.transferRequest,
                        docNum: s.request.docNum,
                        title: '${whs[s.request.fromWarehouse]?.name ?? s.request.fromWarehouse} → ${whs[s.request.toWarehouse]?.name ?? s.request.toWarehouse}',
                        subtitle: s.request.remarks.isEmpty ? s.request.requester : '${s.request.remarks} · ${s.request.requester}',
                        progress: s.request.progress,
                        badges: [DueBadge(due: s.request.dueDate)],
                        meta: [(Icons.format_list_bulleted_rounded, l.linesCount(s.openLines.length))],
                      ),
                      // As on the other document screens, a line disappears once
                      // fully scanned; every scan is its own row below.
                      SectionHeader(
                        title: l.requestLines,
                        count: s.toScanLines.length,
                        trailing: TextButton.icon(
                          onPressed: s.toScanLines.isEmpty ? null : _ctrl.fillAll,
                          icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                          label: Text(l.fillAvailable),
                        ),
                      ),
                      for (final line in s.toScanLines) _inset(_lineTile(s, line)),
                      if (s.rows.isNotEmpty) ...[
                        SectionHeader(title: l.scannedRows, count: s.rows.length),
                        for (final row in s.rows)
                          _inset(
                            _TransferRowTile(
                              row: row,
                              code: s.line(row.lineNum).itemCode,
                              item: s.items[s.line(row.lineNum).itemCode],
                              selected: s.selectedRow == row.id,
                              max: _ctrl.maxOf(row),
                              available: s.stockIn(s.line(row.lineNum).itemCode, row.fromBin, batch: row.batch),
                              problems: s.problemsOf(row),
                              over: s.overOf(s.line(row.lineNum)),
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
            ),
          ),
          bottomBar: s == null
              ? null
              : ScanActionBar(
                  keys: keys,
                  summary: l.transferringNow(Fmt.qty(s.totalNow)),
                  detail: l.linesCount(s.activeLines),
                  saveTooltip: l.previewTransfer,
                  onSave: s.activeLines == 0 ? null : () => _preview(s),
                  onRemoveAll: s.activeLines == 0 ? null : _removeAll,
                  onRemoveSelected: row != null || lineHasRows ? () => _removeSelected(s) : null,
                ),
        ),
      ),
    );
  }

  Widget _inset(Widget tile, {Key? key}) =>
      Padding(key: key, padding: const EdgeInsets.symmetric(horizontal: AppSpace.md), child: tile);

  Widget _lineTile(TfrState s, TransferRequestLine line) {
    final l = context.l10n;
    final p = context.palette;
    final bin = s.chosenBin(line.lineNum);
    final avail = bin == null ? s.stockOf(line.itemCode) : s.stockIn(line.itemCode, bin);
    final item = s.items[line.itemCode];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: ItemLineTile(
        code: line.itemCode,
        description: item?.description ?? '',
        selected: s.selected == line.lineNum,
        statusColor: s.rowsOf(line.lineNum).isNotEmpty ? p.warning : null,
        onTap: () => _enterQty(s, line),
        onLongPress: () => _pickSource(s, line),
        // ⊖ the warehouse, until a source bin is scanned or chosen for the
        // line (tap to choose one), ⊕ the destination.
        footer: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _pickSource(s, line),
          child: LineLocations(
            usesFrom: true,
            usesTo: true,
            from: bin ?? s.request.fromWarehouse,
            to: s.destination.label,
            missing: l.lineScanBin,
          ),
        ),
        chips: [
          AvailableChip(avail, tone: avail < line.openQty ? Tone.warning : Tone.neutral),
        ],
        // As in the old app, only what is left to transfer.
        trailing: QtyText(
          key: ValueKey('left-${line.lineNum}'),
          quantity: Fmt.qty(s.openOf(line)),
          uom: item?.uom ?? '',
        ),
      ),
    );
  }
}

List<Widget> _rowChips(TransferRow row) => [
      if (row.batch != null) LineChip(icon: Icons.layers_rounded, text: row.batch!),
      if (row.serial != null) LineChip(icon: Icons.tag_rounded, text: row.serial!),
    ];

/// One scanned row: its own bins, batch or serial, and quantity.
class _TransferRowTile extends StatelessWidget {
  const _TransferRowTile({
    required this.row,
    required this.code,
    required this.item,
    required this.selected,
    required this.max,
    required this.available,
    required this.problems,
    required this.over,
    required this.onTap,
    required this.onQty,
    required this.onRemove,
  });

  final TransferRow row;
  final String code;
  final Item? item;
  final bool selected;
  final double max;

  /// What the row's source bin holds of its batch.
  final double available;

  /// Why it can't be posted as it is, and how much too much its line holds.
  final List<ScanProblem> problems;
  final double over;
  final VoidCallback onTap;
  final ValueChanged<double> onQty;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final wrongBin = problems.any((v) => v != ScanProblem.overLine);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: SwipeToRemove(
        id: 'row-${row.id}',
        onRemove: onRemove,
        child: ItemLineTile(
          code: code,
          description: item?.description ?? '',
          selected: selected,
          statusColor: problems.isNotEmpty ? p.danger : (row.to == null ? p.warning : p.success),
          onTap: onTap,
          onLongPress: onTap,
          footer: LineLocations(
            usesFrom: true,
            usesTo: true,
            from: row.fromBin,
            to: row.to?.label,
            missing: context.l10n.lineScanBin,
          ),
          chips: [
            ..._rowChips(row),
            AvailableChip(available, tone: wrongBin ? Tone.danger : Tone.neutral),
            for (final problem in problems) ScanProblemChip(problem, over: over, uom: item?.uom ?? ''),
          ],
          trailing: RowQuantity(
            value: row.quantity,
            step: row.step,
            max: max,
            uom: item?.uom ?? '',
            fixed: row.serial != null,
            onChanged: onQty,
            onTapValue: onTap,
          ),
        ),
      ),
    );
  }
}

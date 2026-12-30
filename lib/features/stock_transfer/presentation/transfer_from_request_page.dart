import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/utilities/labels.dart';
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
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/scan_drafts.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/widgets/paused_scans.dart';
import '../application/transfer_from_request_controller.dart';

/// Stock transfer (OWTR) of what was picked on a pick list (OPKL) for an
/// inventory transfer request (OWTQ).
class TransferFromRequestPage extends ConsumerStatefulWidget {
  const TransferFromRequestPage({super.key, required this.absEntry});
  final int absEntry;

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

  TransferFromRequestController get _ctrl => ref.read(transferFromRequestProvider(widget.absEntry).notifier);

  Future<void> _pickDestination(TfrState s) async {
    // The warehouse of the row in hand, else of what is still to be scanned:
    // the requests of one pick list may go to several.
    final next = s.row(s.selectedRow)?.lineNum ?? s.toScan.firstOrNull?.line.lineNum;
    final loc = await showLocationPicker(
      context,
      title: context.l10n.selectTarget,
      initial: s.destination,
      fixedWarehouse: next == null ? s.destination.warehouseCode : s.targetWarehouse(next),
    );
    if (loc != null) _ctrl.setDestination(loc);
  }

  /// A quantity typed on a pick: a new row, up to what is left of it.
  Future<void> _enterQty(TfrState s, LinePick p) async {
    final (:line, :pick) = p;
    // Batch- and serial-managed items are scanned; their rows can be edited.
    if (_ctrl.needsScan(line.lineNum)) {
      _ctrl.sayScanRequired(line.lineNum);
      _scanKey.currentState?.focus();
      return;
    }
    final max = s.freeOf(p);
    if (max <= 0) return;
    final item = s.items[line.itemCode];
    final q = await showQuantityKeypad(
      context,
      title: line.itemCode,
      subtitle: [?item?.description, pick.bin].join(' · '),
      max: max,
      uom: item?.uom ?? '',
    );
    if (q != null) _ctrl.addEntered(p, q);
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

  Future<void> _removeSelected(TfrState s, TransferRow row) async {
    if (await confirmRemoveSelected(context, s.line(row.lineNum).itemCode)) _ctrl.removeRow(row.id);
    _scanKey.currentState?.focus();
  }

  Future<void> _preview(TfrState s) async {
    final l = context.l10n;
    await showTransactionReview(
      context,
      TransactionReviewPage(
        title: l.moduleTransferFromRequest,
        object: SapObject.stockTransfer,
        issues: _ctrl.validate(),
        facts: [
          ReviewFact(l.baseDocument, [for (final n in s.pickList.requestNums) Fmt.doc(SapObject.transferRequest, n)].join(', '),
              icon: Icons.link_rounded, mono: true),
          ReviewFact(l.docPickList, Fmt.doc(SapObject.pickList, s.pickList.absEntry), icon: Icons.checklist_rounded, mono: true),
          ReviewFact(l.from, s.pickList.warehouseLabel, icon: Icons.logout_rounded),
          ReviewFact(l.to, s.destinationLabel, icon: Icons.login_rounded, mono: true),
          ReviewFact(l.postedBy, ref.read(currentUserNameProvider), icon: Icons.person_outline_rounded),
        ],
        lines: [
          for (final row in s.rows)
            if (s.line(row.lineNum).itemCode case final code)
              ReviewLine(
                code: code,
                description: s.items[code]?.description ?? '',
                quantity: row.quantity,
                uom: s.items[code]?.uom ?? '',
                chips: _lotChips(row.batch, row.serial),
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
    final s = ref.read(transferFromRequestProvider(widget.absEntry)).value;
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
          if (s.line(n) case PickLine(:final itemCode, request: final request?))
            '$itemCode\n${l.openInSapNow(Fmt.qty(request.openQty), Fmt.qty(request.quantity))}',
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
    final async = ref.watch(transferFromRequestProvider(widget.absEntry));
    final whs = ref.watch(warehouseMapProvider);
    final s = async.value;
    ref.listen(transferFromRequestProvider(widget.absEntry), (prev, next) {
      final a = prev?.value, b = next.value;
      if (b != null && (b.gone.isNotEmpty || b.unsure.isNotEmpty)) unawaited(_askAboutScans());
      if (a == null || b == null || !identical(a.pickList, b.pickList)) return;
      if (b.rows.length > a.rows.length) scrollToLastRow(_scroll);
    });
    final row = s?.row(s.selectedRow);
    final toScan = s?.toScan ?? const <LinePick>[];
    String name(String code) => whs[code]?.name ?? code;

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnLocation, Icons.place_rounded, s == null ? null : () => _pickDestination(s)),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnPreview, Icons.fact_check_rounded,
          s == null || s.activeLines == 0 ? null : () => _preview(s)),
      FnKey(LogicalKeyboardKey.delete, 'Del', l.fnClearLine, Icons.backspace_outlined,
          row == null ? null : () => _ctrl.removeRow(row.id)),
    ];

    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        final paused = ref.read(transferDraftsProvider)[widget.absEntry];
        if (popped && paused != null) showPausedToast(context, paused.rows.length);
      },
      child: FunctionKeyScope(
        keys: keys,
        allowDelete: () => _scanKey.currentState?.isFieldEmpty ?? true,
        child: WorkflowScaffold(
          title: l.moduleTransferFromRequest,
          object: SapObject.stockTransfer,
          subtitle: s == null ? null : '${Fmt.doc(SapObject.pickList, s.pickList.absEntry)} · ${s.pickList.requestsRef(l)}',
          actions: const [ScanIndicator()],
          header: s == null
              ? null
              : LocationHeader(
                  // Only ⊕, as in the old app: each row comes from where it
                  // was picked.
                  to: s.destination,
                  usesTo: true,
                  locked: s.destinationLocked,
                  onPickTo: () => _pickDestination(s),
                  onToggleLock: _ctrl.toggleLock,
                ),
          body: AsyncValueView(
            value: async,
            onRetry: () => ref.invalidate(transferFromRequestProvider(widget.absEntry)),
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
                        object: SapObject.pickList,
                        docNum: s.pickList.absEntry,
                        title: '${s.pickList.warehouses.map(name).join(', ')} → ${s.pickList.toWarehouses.map(name).join(', ')}',
                        subtitle: s.pickList.requestsRef(l),
                        progress: s.pickList.progress,
                        badges: [
                          StatusBadge(label: s.pickList.status.label(l), tone: s.pickList.status.tone, dot: true),
                        ],
                        meta: [(Icons.format_list_bulleted_rounded, l.linesCount(s.pickList.lines.length))],
                      ),
                      // As in the old app, one per picked bin and batch, gone
                      // once scanned in full; every scan is its own row below.
                      SectionHeader(
                        title: l.pickedItems,
                        count: toScan.length,
                        trailing: TextButton.icon(
                          onPressed: toScan.isEmpty ? null : _ctrl.fillAll,
                          icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                          label: Text(l.fillAvailable),
                        ),
                      ),
                      for (final p in toScan) _inset(_pickTile(s, p)),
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
                              available: s.stockIn(s.line(row.lineNum), row.fromBin, batch: row.batch, serial: row.serial),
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
                  onRemoveSelected: row == null ? null : () => _removeSelected(s, row),
                ),
        ),
      ),
    );
  }

  Widget _inset(Widget tile, {Key? key}) =>
      Padding(key: key, padding: const EdgeInsets.symmetric(horizontal: AppSpace.md), child: tile);

  /// What was picked and is not scanned yet: its batch or serial, the bin it
  /// was picked from, and how much is left of it.
  Widget _pickTile(TfrState s, LinePick p) {
    final (:line, :pick) = p;
    final item = s.items[line.itemCode];
    final avail = s.stockIn(line, pick.bin, batch: pick.batch, serial: pick.serial);
    return Padding(
      key: ValueKey('pick-${line.lineNum}-${pick.bin}-${pick.batch ?? pick.serial ?? ''}'),
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: ItemLineTile(
        code: line.itemCode,
        description: item?.description ?? '',
        statusColor: s.leftOf(p) < pick.quantity ? context.palette.warning : null,
        onTap: () => _enterQty(s, p),
        footer: LineLocations(
          usesFrom: true,
          usesTo: true,
          from: pick.bin,
          to: s.targetFor(line.lineNum)?.label ?? s.targetWarehouse(line.lineNum),
          missing: context.l10n.lineScanBin,
        ),
        chips: [
          ..._lotChips(pick.batch, pick.serial),
          // Only when it is short: what was picked should all be there.
          if (avail < pick.quantity) AvailableChip(avail, tone: Tone.warning),
        ],
        trailing: QtyText(
          key: ValueKey('left-${line.lineNum}-${pick.bin}-${pick.batch ?? pick.serial ?? ''}'),
          quantity: Fmt.qty(s.leftOf(p)),
          uom: item?.uom ?? '',
        ),
      ),
    );
  }
}

List<Widget> _lotChips(String? batch, String? serial) => [
      if (batch != null) LineChip(icon: Icons.layers_rounded, text: batch),
      if (serial != null) LineChip(icon: Icons.tag_rounded, text: serial),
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
    final wrongBin = problems.contains(ScanProblem.notInBin) || problems.contains(ScanProblem.binShort);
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
            ..._lotChips(row.batch, row.serial),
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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/widgets/document_card.dart';
import '../../../core/widgets/issue_list.dart';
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
import '../../../shared/state/scan_drafts.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/validation/validators.dart';
import '../../../shared/widgets/paused_scans.dart';
import '../application/grpo_controller.dart';

/// Receive goods against one purchase order (OPDN based on OPOR).
class PoReceiptPage extends ConsumerStatefulWidget {
  const PoReceiptPage({super.key, required this.docEntry});
  final int docEntry;

  @override
  ConsumerState<PoReceiptPage> createState() => _PoReceiptPageState();
}

class _PoReceiptPageState extends ConsumerState<PoReceiptPage> {
  final _scanKey = GlobalKey<ScanPanelState>();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  GrpoController get _ctrl => ref.read(grpoControllerProvider(widget.docEntry).notifier);

  /// Changes [row], or receives a new row on [line] when none is given.
  Future<void> _editRow(GrpoState s, PoLine line, [ReceiptRow? row]) async {
    final item = s.items[line.itemCode]!;
    final result = await showModalBottomSheet<ReceiptLineDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReceiptLineSheet(
        line: line,
        item: item,
        draft: row?.draft ?? const ReceiptLineDraft(),
        max: row == null ? s.openOf(line) : _ctrl.maxOf(row),
        otherSerials: {for (final r in s.rows) if (r.id != row?.id) ...r.draft.serials},
      ),
    );
    if (result != null) row == null ? _ctrl.addRow(line.lineNum, result) : _ctrl.updateRow(row.id, result);
    _scanKey.currentState?.focus();
  }

  Future<void> _pickDestination(GrpoState s) async {
    final loc = await showLocationPicker(
      context,
      title: context.l10n.selectTarget,
      initial: s.destination,
      // The header's warehouse (the selected line's); a bin of another of
      // the PO's warehouses is scanned instead.
      fixedWarehouse: s.destination.warehouseCode,
    );
    if (loc != null) _ctrl.setDestination(loc);
  }

  Future<void> _removeAll() async {
    if (await confirmRemoveAll(context)) _ctrl.clearAll();
    _scanKey.currentState?.focus();
  }

  Future<void> _removeSelected(GrpoState s) async {
    final row = s.row(s.selectedRow);
    final line = s.po.lines.where((x) => x.lineNum == (row?.lineNum ?? s.selected)).firstOrNull;
    if (line == null) return;
    if (await confirmRemoveSelected(context, line.itemCode)) {
      row == null ? _ctrl.clearLine(line.lineNum) : _ctrl.removeRow(row.id);
    }
    _scanKey.currentState?.focus();
  }

  Future<void> _preview(GrpoState s) async {
    final l = context.l10n;
    await showTransactionReview(
      context,
      TransactionReviewPage(
        title: l.moduleGoodsReceiptPo,
        object: SapObject.goodsReceiptPo,
        issues: _ctrl.validate(),
        facts: [
          ReviewFact(l.vendor, s.po.vendor.name, icon: Icons.business_rounded),
          ReviewFact(l.baseDocument, Fmt.doc(SapObject.purchaseOrder, s.po.docNum), icon: Icons.link_rounded, mono: true),
          ReviewFact(l.destination, s.destinationLabel, icon: Icons.login_rounded, mono: true),
          ReviewFact(l.postedBy, ref.read(currentUserNameProvider), icon: Icons.person_outline_rounded),
        ],
        lines: [
          for (final line in s.po.lines)
            for (final row in s.rowsOf(line.lineNum))
              ReviewLine(
                code: line.itemCode,
                description: s.items[line.itemCode]?.description ?? '',
                quantity: row.draft.quantity,
                uom: s.items[line.itemCode]?.uom ?? '',
                chips: [
                  if (row.draft.batch != null) LineChip(icon: Icons.layers_rounded, text: row.draft.batch!),
                  for (final serial in row.draft.serials) LineChip(icon: Icons.tag_rounded, text: serial),
                ],
                // The ⊕ bin this scan is received into.
                footer: LineLocations(usesTo: true, to: s.destinationOf(row).label, missing: l.lineScanBin),
              ),
        ],
        returnTo: '/goods-receipt-po',
        onPost: _ctrl.post,
      ),
    );
    if (mounted) await _askAboutScans();
  }

  /// What only the user can settle about the scans of a paused receipt. No
  /// scan is taken before it is answered. Not over the review: posting from
  /// there may find it out too, and then it is asked back here.
  bool _asking = false;
  Future<void> _askAboutScans() async {
    final s = ref.read(grpoControllerProvider(widget.docEntry)).value;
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
          '${s.line(n).itemCode}\n${l.openInSapNow(Fmt.qty(s.line(n).openQty), Fmt.qty(s.line(n).orderedQty))}',
      ],
      onGone: _ctrl.dropGone,
      onSettled: (inSap) => _ctrl.settleUnsure(inSap: inSap),
    );
    _asking = false;
    if (mounted) _scanKey.currentState?.focus();
  }

  Widget _tile(GrpoState s, PoLine line) => _PoLineTile(
        line: line,
        to: s.shown(s.destinationFor(line)),
        item: s.items[line.itemCode],
        open: s.openOf(line),
        selected: s.selected == line.lineNum,
        onTap: () {
          if (s.selected != line.lineNum) _ctrl.select(line.lineNum);
          _editRow(s, line);
        },
        onLongPress: () => _editRow(s, line),
      );

  Widget _inset(Widget tile, {Key? key}) =>
      Padding(key: key, padding: const EdgeInsets.symmetric(horizontal: AppSpace.md), child: tile);

  Widget _rowTile(GrpoState s, ReceiptRow row) {
    final line = s.line(row.lineNum);
    void edit() {
      _ctrl.selectRow(row.id);
      _editRow(s, line, row);
    }

    return _ReceiptRowTile(
      row: row,
      code: line.itemCode,
      item: s.items[line.itemCode],
      to: s.destinationOf(row),
      selected: s.selectedRow == row.id,
      max: _ctrl.maxOf(row),
      problems: s.problemsOf(row),
      over: s.overOf(line),
      onTap: edit,
      onQty: (q) => _ctrl.updateRow(row.id, row.draft.copyWith(quantity: q)),
      onRemove: () => _ctrl.removeRow(row.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final async = ref.watch(grpoControllerProvider(widget.docEntry));
    final s = async.value;
    ref.listen(grpoControllerProvider(widget.docEntry), (prev, next) {
      final a = prev?.value, b = next.value;
      if (b != null && (b.gone.isNotEmpty || b.unsure.isNotEmpty)) unawaited(_askAboutScans());
      if (a == null || b == null || !identical(a.po, b.po)) return;
      if (b.rows.length > a.rows.length) scrollToLastRow(_scroll);
    });
    // A fully scanned line is hidden: Del and "Remove selected" act only on
    // a line the operator can see.
    final listedSelection = s?.toScanLines.any((x) => x.lineNum == s.selected) ?? false;

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnLocation, Icons.place_rounded, s == null ? null : () => _pickDestination(s)),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnPreview, Icons.fact_check_rounded,
          s == null || s.activeLines == 0 ? null : () => _preview(s)),
      FnKey(LogicalKeyboardKey.delete, 'Del', l.fnClearLine, Icons.backspace_outlined,
          s?.row(s.selectedRow) != null
              ? () => _ctrl.removeRow(s!.selectedRow!)
              : !listedSelection
                  ? null
                  : () => _ctrl.clearLine(s!.selected!)),
      FnKey(LogicalKeyboardKey.tab, 'Tab', l.fnNext, Icons.keyboard_tab_rounded, s == null ? null : _ctrl.selectNext),
    ];

    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        final paused = ref.read(receiptDraftsProvider)[widget.docEntry];
        if (popped && paused != null) showPausedToast(context, paused.rows.length);
      },
      child: FunctionKeyScope(
        keys: keys,
        allowDelete: () => _scanKey.currentState?.isFieldEmpty ?? true,
        child: WorkflowScaffold(
          title: l.moduleGoodsReceiptPo,
          object: SapObject.goodsReceiptPo,
          subtitle: s == null ? null : Fmt.doc(SapObject.purchaseOrder, s.po.docNum),
          actions: const [ScanIndicator()],
          header: s == null
              ? null
              : LocationHeader(
                  to: s.shown(s.destination),
                  usesTo: true,
                  locked: s.destinationLocked,
                  onPickTo: () => _pickDestination(s),
                  onToggleLock: _ctrl.toggleLock,
                ),
          body: AsyncValueView(
            value: async,
            onRetry: () => ref.invalidate(grpoControllerProvider(widget.docEntry)),
            data: (s) => Column(
              children: [
                // Fixed, so its message stays in sight while the rows scroll.
                ScanPanel(
                  key: _scanKey,
                  onScan: _ctrl.handleScan,
                  notice: s.notice,
                ),
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.only(bottom: AppSpace.lg),
                    children: [
                      DocumentHeader(
                        object: SapObject.purchaseOrder,
                        docNum: s.po.docNum,
                        title: s.po.vendor.name,
                        subtitle: s.po.vendorRef == null ? s.po.vendor.cardCode : '${s.po.vendor.cardCode} · ${l.vendorRef}: ${s.po.vendorRef}',
                        progress: s.po.progress,
                        badges: [DueBadge(due: s.po.dueDate)],
                        meta: [
                          (Icons.format_list_bulleted_rounded, l.linesCount(s.po.lines.length)),
                          (Icons.event_rounded, Fmt.date(s.po.dueDate)),
                        ],
                      ),
                      // As the legacy terminal: lines received in full before are
                      // not listed (CIT_EWS GetPurchaseOrder drops OpenQty 0), and a
                      // line disappears once fully scanned (its template row is
                      // removed). Every scan is its own row below, the latest last.
                      SectionHeader(title: l.orderLines, count: s.toScanLines.length),
                      for (final line in s.toScanLines) _inset(_tile(s, line)),
                      if (s.rows.isNotEmpty) ...[
                        SectionHeader(title: l.scannedRows, count: s.rows.length),
                        for (final row in s.rows) _inset(_rowTile(s, row), key: ValueKey('row-${row.id}')),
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
                  summary: l.receivingNow(Fmt.qty(s.totalNow)),
                  detail: l.linesCount(s.activeLines),
                  saveTooltip: l.previewPosting,
                  onSave: s.activeLines == 0 ? null : () => _preview(s),
                  onRemoveAll: s.rows.isEmpty ? null : _removeAll,
                  onRemoveSelected: s.row(s.selectedRow) != null || (listedSelection && s.rowsOf(s.selected!).isNotEmpty)
                      ? () => _removeSelected(s)
                      : null,
                ),
        ),
      ),
    );
  }
}

class _PoLineTile extends StatelessWidget {
  const _PoLineTile({
    required this.line,
    required this.to,
    required this.item,
    required this.open,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final PoLine line;
  final Item? item;

  /// Quantity still to receive, counted down by each scan.
  final double open;

  /// Where the line is received: its warehouse, or the bin scanned there.
  final LocationRef to;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: ItemLineTile(
        code: line.itemCode,
        description: item?.description ?? '',
        selected: selected,
        statusColor: open < line.openQty ? p.warning : null,
        onTap: onTap,
        onLongPress: onLongPress,
        chips: [
          if (item != null && item!.management != ItemManagement.none)
            LineChip(icon: item!.isBatch ? Icons.layers_rounded : Icons.tag_rounded, text: item!.management.label(l), tone: Tone.info),
        ],
        // As in the old app, only what is left to receive.
        trailing: QtyText(key: ValueKey('left-${line.lineNum}'), quantity: Fmt.qty(open), uom: item?.uom ?? ''),
        footer: LineLocations(usesTo: true, to: to.label, missing: l.lineScanBin),
      ),
    );
  }
}

/// One scanned row: its own bin, batch or serial, and quantity.
class _ReceiptRowTile extends StatelessWidget {
  const _ReceiptRowTile({
    required this.row,
    required this.code,
    required this.item,
    required this.to,
    required this.selected,
    required this.max,
    required this.problems,
    required this.over,
    required this.onTap,
    required this.onQty,
    required this.onRemove,
  });

  final ReceiptRow row;
  final String code;
  final Item? item;
  final LocationRef to;
  final bool selected;
  final double max;

  /// Why it can't be posted as it is, and how much too much its line holds.
  final List<ScanProblem> problems;
  final double over;
  final VoidCallback onTap;
  final ValueChanged<double> onQty;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final draft = row.draft;
    final missingBatch = (item?.isBatch ?? false) && draft.batch == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: SwipeToRemove(
        id: 'row-${row.id}',
        onRemove: onRemove,
        child: ItemLineTile(
          code: code,
          description: item?.description ?? '',
          selected: selected,
          statusColor: missingBatch || problems.isNotEmpty ? p.danger : p.success,
          onTap: onTap,
          onLongPress: onTap,
          footer: LineLocations(usesTo: true, to: to.label, missing: l.lineScanBin),
          chips: [
            if (draft.batch != null) LineChip(icon: Icons.layers_rounded, text: draft.batch!),
            if (missingBatch) LineChip(icon: Icons.layers_rounded, text: l.batchMissing, tone: Tone.danger),
            for (final serial in draft.serials) LineChip(icon: Icons.tag_rounded, text: serial),
            if (draft.expiry != null) LineChip(icon: Icons.event_rounded, text: Fmt.shortDate(draft.expiry!)),
            for (final problem in problems) ScanProblemChip(problem, over: over, uom: item?.uom ?? ''),
          ],
          trailing: RowQuantity(
            value: draft.quantity,
            step: draft.step,
            max: max,
            uom: item?.uom ?? '',
            fixed: item?.isSerial ?? false,
            onChanged: onQty,
            onTapValue: onTap,
          ),
        ),
      ),
    );
  }
}

class _ReceiptLineSheet extends StatefulWidget {
  const _ReceiptLineSheet({
    required this.line,
    required this.item,
    required this.draft,
    required this.max,
    required this.otherSerials,
  });
  final PoLine line;
  final Item item;
  final ReceiptLineDraft draft;

  /// The most this row may hold: the line's open quantity less its other rows.
  final double max;

  /// Serials of the other rows, not to be entered twice.
  final Set<String> otherSerials;

  @override
  State<_ReceiptLineSheet> createState() => _ReceiptLineSheetState();
}

class _ReceiptLineSheetState extends State<_ReceiptLineSheet> {
  late ReceiptLineDraft _d = widget.draft;
  late final _batch = TextEditingController(text: widget.draft.batch ?? '');
  final _serial = TextEditingController();
  String? _serialError;

  @override
  void dispose() {
    _batch.dispose();
    _serial.dispose();
    super.dispose();
  }

  void _addSerial() {
    final v = _serial.text.trim().toUpperCase();
    if (v.isEmpty) return;
    if (_d.serials.contains(v) || widget.otherSerials.contains(v)) {
      setState(() => _serialError = context.l10n.noticeDuplicateSerial(v));
      return;
    }
    if (_d.serials.length >= widget.max) {
      setState(() => _serialError = context.l10n.noticeExceedsOpen(widget.item.code, Fmt.qty(widget.line.openQty)));
      return;
    }
    setState(() {
      _serialError = null;
      _d = _d.copyWith(serials: [..._d.serials, v], quantity: _d.serials.length + 1.0);
      _serial.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final item = widget.item;
    final issues = DocumentValidators.goodsReceiptPo(
      PurchaseOrder(
        docEntry: 0,
        docNum: 0,
        vendor: const BusinessPartner(cardCode: '', name: '', city: ''),
        docDate: DateTime.now(),
        dueDate: DateTime.now(),
        warehouseCode: '',
        lines: [widget.line],
      ),
      [(widget.line.lineNum, _d)],
      {item.code: item},
      hasBin: true,
    ).where((i) => i.code != IssueCode.noLines).toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            CodeText(item.code, color: context.palette.accent, style: context.text.titleSmall),
            Text(item.description, style: context.text.titleLarge),
            const SizedBox(height: AppSpace.sm),
            Row(
              children: [
                Expanded(child: Metric(value: Fmt.qty(widget.line.orderedQty), label: l.ordered)),
                Expanded(child: Metric(value: Fmt.qty(widget.line.receivedQty), label: l.previouslyReceived)),
                Expanded(child: Metric(value: Fmt.qty(widget.line.openQty), label: l.open)),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            Row(
              children: [
                Expanded(child: Text(l.receiveNow, style: context.text.titleSmall)),
                if (item.isSerial)
                  Text('${Fmt.qty(_d.quantity)} ${item.uom}', style: context.text.titleMedium)
                else
                  QuantityStepper(
                    value: _d.quantity,
                    step: _d.step,
                    max: widget.max,
                    onChanged: (q) => setState(() => _d = _d.copyWith(quantity: q)),
                    onTapValue: () async {
                      final q = await showQuantityKeypad(
                        context,
                        title: item.code,
                        initial: _d.quantity,
                        max: widget.max,
                        maxLabel: l.openQty(Fmt.qty(widget.max)),
                        uom: item.uom,
                        allowDecimal: !item.isSerial,
                        step: _d.step,
                      );
                      if (q != null) setState(() => _d = _d.copyWith(quantity: q));
                    },
                  ),
              ],
            ),
            if (!item.isSerial)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _d = _d.copyWith(quantity: widget.max)),
                  child: Text(l.receiveFullOpen),
                ),
              ),
            if (item.isBatch) ...[
              const SizedBox(height: AppSpace.sm),
              TextField(
                controller: _batch,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(labelText: l.batch, hintText: l.batchHint, prefixIcon: const Icon(Icons.layers_rounded, size: 20)),
                onChanged: (v) => setState(() => _d = ReceiptLineDraft(
                      quantity: _d.quantity,
                      batch: v.trim().isEmpty ? null : v.trim(),
                      serials: _d.serials,
                      expiry: _d.expiry,
                      step: _d.step,
                    )),
              ),
              const SizedBox(height: AppSpace.xs),
              OutlinedButton.icon(
                onPressed: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    firstDate: now,
                    lastDate: now.add(const Duration(days: 365 * 5)),
                    initialDate: _d.expiry ?? now.add(Duration(days: item.shelfLifeDays ?? 365)),
                  );
                  if (d != null) setState(() => _d = _d.copyWith(expiry: d));
                },
                icon: const Icon(Icons.event_rounded, size: 18),
                label: Text(_d.expiry == null ? l.setExpiry : l.expiresOn(Fmt.date(_d.expiry!))),
              ),
            ],
            if (item.isSerial) ...[
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _serial,
                      textCapitalization: TextCapitalization.characters,
                      onSubmitted: (_) => _addSerial(),
                      decoration: InputDecoration(
                        labelText: l.serial,
                        hintText: l.serialHint,
                        errorText: _serialError,
                        prefixIcon: const Icon(Icons.tag_rounded, size: 20),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  IconButton.filled(onPressed: _addSerial, icon: const Icon(Icons.add_rounded), tooltip: l.addSerial),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final serial in _d.serials)
                    InputChip(
                      label: Text(serial, style: const TextStyle(fontFamily: 'monospace')),
                      onDeleted: () => setState(() {
                        final next = [..._d.serials]..remove(serial);
                        _d = _d.copyWith(serials: next, quantity: next.length.toDouble());
                      }),
                    ),
                ],
              ),
            ],
            if (issues.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              IssueList(issues: issues),
            ],
            const SizedBox(height: AppSpace.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, const ReceiptLineDraft()),
                    child: Text(l.resetLine),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(context, _d),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(l.apply),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

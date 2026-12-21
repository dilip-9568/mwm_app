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
import '../../../shared/state/session_controller.dart';
import '../../../shared/validation/validators.dart';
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

  GrpoController get _ctrl => ref.read(grpoControllerProvider(widget.docEntry).notifier);

  Future<void> _editLine(GrpoState s, PoLine line) async {
    final item = s.items[line.itemCode]!;
    final result = await showModalBottomSheet<ReceiptLineDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReceiptLineSheet(line: line, item: item, draft: s.draftFor(line.lineNum)),
    );
    if (result != null) _ctrl.updateDraft(line.lineNum, result);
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
    final line = s.po.lines.where((x) => x.lineNum == s.selected).firstOrNull;
    if (line == null) return;
    if (await confirmRemoveSelected(context, line.itemCode)) _ctrl.clearLine(line.lineNum);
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
            if (s.draftFor(line.lineNum).quantity > 0)
              ReviewLine(
                code: line.itemCode,
                description: s.items[line.itemCode]?.description ?? '',
                quantity: s.draftFor(line.lineNum).quantity,
                uom: s.items[line.itemCode]?.uom ?? '',
                chips: [
                  if (s.draftFor(line.lineNum).batch != null)
                    LineChip(icon: Icons.layers_rounded, text: s.draftFor(line.lineNum).batch!),
                  for (final serial in s.draftFor(line.lineNum).serials) LineChip(icon: Icons.tag_rounded, text: serial),
                  LineChip(icon: Icons.pending_outlined, text: l.openQty(Fmt.qty(line.openQty))),
                ],
                // The ⊕ bin the line is received into (one per warehouse).
                footer: LineLocations(usesTo: true, to: s.destinationFor(line).label, missing: l.lineScanBin),
              ),
        ],
        returnTo: '/goods-receipt-po',
        onPost: _ctrl.post,
      ),
    );
    if (mounted) _scanKey.currentState?.focus();
  }

  Widget _tile(GrpoState s, PoLine line) => _PoLineTile(
        line: line,
        to: s.destinationFor(line),
        item: s.items[line.itemCode],
        draft: s.draftFor(line.lineNum),
        selected: s.selected == line.lineNum,
        onTap: () {
          if (s.selected != line.lineNum) _ctrl.select(line.lineNum);
          _editLine(s, line);
        },
        onLongPress: () => _editLine(s, line),
      );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final async = ref.watch(grpoControllerProvider(widget.docEntry));
    final s = async.value;
    // A fully scanned line is hidden: Del and "Remove selected" act only on
    // a line the operator can see.
    final listedSelection = s?.toScanLines.any((x) => x.lineNum == s.selected) ?? false;

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnLocation, Icons.place_rounded, s == null ? null : () => _pickDestination(s)),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnPreview, Icons.fact_check_rounded,
          s == null || s.activeLines == 0 ? null : () => _preview(s)),
      FnKey(LogicalKeyboardKey.delete, 'Del', l.fnClearLine, Icons.backspace_outlined,
          !listedSelection ? null : () => _ctrl.clearLine(s!.selected!)),
      FnKey(LogicalKeyboardKey.tab, 'Tab', l.fnNext, Icons.keyboard_tab_rounded, s == null ? null : _ctrl.selectNext),
    ];

    return FunctionKeyScope(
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
                to: s.destination,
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
              ScanPanel(
                key: _scanKey,
                onScan: _ctrl.handleScan,
                notice: s.notice,
              ),
              // As the legacy terminal: lines received in full before are
              // not listed (CIT_EWS GetPurchaseOrder drops OpenQty 0), and a
              // line disappears once fully scanned (its template row is
              // removed). What was scanned is still posted and in Preview.
              SectionHeader(title: l.orderLines, count: s.toScanLines.length),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.lg),
                  children: [for (final line in s.toScanLines) _tile(s, line)],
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
                onRemoveAll: s.receipt.isEmpty ? null : _removeAll,
                onRemoveSelected: listedSelection && s.receipt.containsKey(s.selected) ? () => _removeSelected(s) : null,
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
    required this.draft,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final PoLine line;
  final Item? item;
  final ReceiptLineDraft draft;

  /// Where the line is received: its warehouse's receiving bin.
  final LocationRef to;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final complete = draft.quantity >= line.openQty;
    final missingBatch = (item?.isBatch ?? false) && draft.quantity > 0 && draft.batch == null;
    final color = missingBatch
        ? p.danger
        : complete
            ? p.success
            : draft.quantity > 0
                ? p.warning
                : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: ItemLineTile(
        code: line.itemCode,
        description: item?.description ?? '',
        selected: selected,
        statusColor: color,
        onTap: onTap,
        onLongPress: onLongPress,
        chips: [
          if (item != null && item!.management != ItemManagement.none)
            LineChip(icon: item!.isBatch ? Icons.layers_rounded : Icons.tag_rounded, text: item!.management.label(l), tone: Tone.info),
          if (draft.batch != null) LineChip(icon: Icons.layers_rounded, text: draft.batch!),
          if (missingBatch) LineChip(icon: Icons.layers_rounded, text: l.batchMissing, tone: Tone.danger),
          if (draft.serials.isNotEmpty) LineChip(icon: Icons.tag_rounded, text: l.serialsCount(draft.serials.length)),
          if (draft.expiry != null) LineChip(icon: Icons.event_rounded, text: Fmt.shortDate(draft.expiry!)),
        ],
        // Received so far plus scanned now, against the ordered quantity:
        // a line received 1 of 10 earlier shows 1 / 10 before any scan.
        trailing: QtyProgressText(
          done: Fmt.qty(line.receivedQty + draft.quantity),
          total: Fmt.qty(line.orderedQty),
          uom: item?.uom ?? '',
          color: complete ? p.success : null,
        ),
        footer: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LineLocations(usesTo: true, to: to.label, missing: l.lineScanBin),
            const SizedBox(height: AppSpace.xs),
            ThinProgress(
              value: line.orderedQty == 0 ? 0 : (line.receivedQty + draft.quantity) / line.orderedQty,
              height: 4,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptLineSheet extends StatefulWidget {
  const _ReceiptLineSheet({required this.line, required this.item, required this.draft});
  final PoLine line;
  final Item item;
  final ReceiptLineDraft draft;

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
    if (_d.serials.contains(v)) {
      setState(() => _serialError = context.l10n.noticeDuplicateSerial(v));
      return;
    }
    if (_d.serials.length >= widget.line.openQty) {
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
      {widget.line.lineNum: _d},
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
                    max: widget.line.openQty,
                    onChanged: (q) => setState(() => _d = _d.copyWith(quantity: q)),
                    onTapValue: () async {
                      final q = await showQuantityKeypad(
                        context,
                        title: item.code,
                        initial: _d.quantity,
                        max: widget.line.openQty,
                        maxLabel: l.openQty(Fmt.qty(widget.line.openQty)),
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
                  onPressed: () => setState(() => _d = _d.copyWith(quantity: widget.line.openQty)),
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

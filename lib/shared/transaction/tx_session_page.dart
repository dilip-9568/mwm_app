import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/scanner/scan_feedback.dart';
import '../../core/scanner/scan_notice.dart';
import '../../core/utilities/context_ext.dart';
import '../../core/utilities/formatters.dart';
import '../../core/utilities/labels.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/item_line_tile.dart';
import '../../core/widgets/location.dart';
import '../../core/widgets/posting.dart';
import '../../core/widgets/quantity.dart';
import '../../core/widgets/scan/function_keys.dart';
import '../../core/widgets/scan/scan_indicator.dart';
import '../../core/widgets/scan/scan_panel.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surfaces.dart';
import '../../core/widgets/workflow_scaffold.dart';
import '../../l10n/app_localizations.dart';
import '../models/location.dart';
import '../models/transaction.dart';
import '../state/data_providers.dart';
import '../state/session_controller.dart';
import 'tx_session_controller.dart';

String txTitle(AppLocalizations l, TxKind k) => switch (k) {
      TxKind.goodsReceipt => l.moduleGoodsReceipt,
      TxKind.goodsIssue => l.moduleGoodsIssue,
      TxKind.stockTransfer => l.moduleStockTransfer,
      TxKind.transferRequest => l.newTransferRequest,
    };

/// Shared scanning screen for Goods Receipt, Goods Issue, Stock Transfer
/// and new Transfer Requests. Behaviour differences are driven by [TxKind].
class TxSessionPage extends ConsumerStatefulWidget {
  const TxSessionPage({super.key, required this.kind});

  final TxKind kind;

  @override
  ConsumerState<TxSessionPage> createState() => _TxSessionPageState();
}

class _TxSessionPageState extends ConsumerState<TxSessionPage> {
  final _scanKey = GlobalKey<ScanPanelState>();

  TxSessionController get _ctrl => ref.read(txSessionProvider(widget.kind).notifier);

  Future<void> _pickLocation({bool? source}) async {
    final s = ref.read(txSessionProvider(widget.kind));
    final l = context.l10n;
    final isSource = source ?? (s.nextLocationSide ?? widget.kind.usesSource);
    final current = isSource ? s.from : s.to;
    final loc = await showLocationPicker(
      context,
      title: isSource ? l.selectSource : l.selectTarget,
      initial: current,
      warehouseOnly: !widget.kind.binLevel,
    );
    if (loc == null || !mounted) return;
    if (isSource) {
      await _ctrl.setFrom(loc);
    } else {
      _ctrl.setTo(loc);
    }
    _scanKey.currentState?.focus();
  }

  Future<void> _editLine(TxLine line) async {
    final s = ref.read(txSessionProvider(widget.kind));
    final updated = await showModalBottomSheet<_LineEdit>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _LineEditorSheet(line: line, kind: widget.kind, source: line.from ?? s.from, available: s.available[line.id]),
    );
    if (updated == null || !mounted) return;
    if (updated.remove) {
      _ctrl.remove(line.id);
    } else {
      await _ctrl.updateLine(updated.line!);
    }
    _scanKey.currentState?.focus();
  }

  Future<void> _clear() async {
    if (await confirmRemoveAll(context)) _ctrl.clear();
    _scanKey.currentState?.focus();
  }

  Future<void> _removeSelected() async {
    final s = ref.read(txSessionProvider(widget.kind));
    final line = s.lines.where((x) => x.id == s.selectedId).firstOrNull;
    if (line == null) return;
    if (await confirmRemoveSelected(context, line.item.code)) _ctrl.remove(line.id);
    _scanKey.currentState?.focus();
  }

  Future<void> _review() async {
    // Rows without their bin: alert on the scan screen, no review.
    if (!_ctrl.checkBeforeReview()) {
      unawaited(ref.read(scanFeedbackProvider).play(ScanTone.error));
      _scanKey.currentState?.focus();
      return;
    }
    final l = context.l10n;
    final s = ref.read(txSessionProvider(widget.kind));
    final whs = ref.read(warehouseMapProvider);
    final user = ref.read(currentUserNameProvider);
    String loc(LocationRef? r) => r == null ? '–' : (r.hasBin ? r.label : '${r.warehouseCode} · ${whs[r.warehouseCode]?.name ?? ''}');
    // The rows' own bins (header ⊖/⊕ are cleared once a move is complete):
    // one bin, or the first two and how many more.
    String locs(LocationRef? Function(TxLine) side, LocationRef? header) {
      final all = <LocationRef?>{for (final line in s.lines.reversed) side(line) ?? header}.nonNulls.toList();
      if (all.length <= 1) return loc(all.firstOrNull ?? header);
      final shown = all.take(2).map(loc).join(', ');
      return all.length > 2 ? '$shown +${all.length - 2}' : shown;
    }
    bool binned(LocationRef? Function(TxLine) side, LocationRef? header) =>
        s.lines.any((line) => (side(line) ?? header)?.hasBin ?? false) || (header?.hasBin ?? false);
    await showTransactionReview(
      context,
      TransactionReviewPage(
        title: txTitle(l, widget.kind),
        object: widget.kind.sapObject,
        issues: _ctrl.validate(),
        facts: [
          if (widget.kind.usesSource)
            ReviewFact(l.from, locs((x) => x.from, s.from), icon: Icons.logout_rounded, mono: binned((x) => x.from, s.from)),
          if (widget.kind.usesTarget)
            ReviewFact(l.to, locs((x) => x.to, s.to), icon: Icons.login_rounded, mono: binned((x) => x.to, s.to)),
          ReviewFact(l.postedBy, user, icon: Icons.person_outline_rounded),
          ReviewFact(l.postingDate, Fmt.date(DateTime.now()), icon: Icons.event_rounded),
        ],
        lines: [
          for (final line in s.lines.reversed)
            ReviewLine(
              code: line.item.code,
              description: line.item.description,
              quantity: line.quantity,
              uom: line.item.uom,
              chips: [
                if (line.batch != null) LineChip(icon: Icons.layers_rounded, text: line.batch!),
                if (line.serial != null) LineChip(icon: Icons.tag_rounded, text: line.serial!),
              ],
              // Each row's own ⊖ source and ⊕ destination bin, as on the
              // scan list: a document can hold several moves.
              footer: _LineLocations(kind: widget.kind, from: line.from ?? s.from, to: line.to ?? s.to),
            ),
        ],
        form: _ReviewForm(kind: widget.kind),
        postLabel: widget.kind == TxKind.transferRequest ? l.createRequest : null,
        // New requests go back to the request list; the scanning modules stay
        // on their own (cleared) screen, ready for the next document.
        returnTo: widget.kind == TxKind.transferRequest ? '/transfer-request' : null,
        onPost: _ctrl.post,
      ),
    );
    if (mounted) _scanKey.currentState?.focus();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final kind = widget.kind;
    final s = ref.watch(txSessionProvider(kind));

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnLocation, Icons.place_rounded, () => _pickLocation()),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnReview, Icons.fact_check_rounded, s.lines.isEmpty ? null : _review),
      FnKey(LogicalKeyboardKey.delete, 'Del', l.fnRemove, Icons.backspace_outlined,
          s.selectedId == null ? null : _ctrl.removeSelected),
      FnKey(LogicalKeyboardKey.tab, 'Tab', l.fnNext, Icons.keyboard_tab_rounded, s.lines.length < 2 ? null : _ctrl.selectNext),
    ];

    return FunctionKeyScope(
      keys: keys,
      allowDelete: () => _scanKey.currentState?.isFieldEmpty ?? true,
      child: WorkflowScaffold(
        title: txTitle(l, kind),
        object: kind.sapObject,
        subtitle: switch (kind) {
          TxKind.goodsReceipt => l.moduleGoodsReceiptSub,
          TxKind.goodsIssue => l.moduleGoodsIssueSub,
          TxKind.stockTransfer => l.moduleStockTransferSub,
          TxKind.transferRequest => l.moduleTransferRequestSub,
        },
        actions: [
          const ScanIndicator(),
        ],
        header: LocationHeader(
          from: s.from,
          to: s.to,
          usesFrom: kind.usesSource,
          usesTo: kind.usesTarget,
          locked: s.locked,
          onPickFrom: kind.usesSource ? () => _pickLocation(source: true) : null,
          onPickTo: kind.usesTarget ? () => _pickLocation(source: false) : null,
          onToggleLock: _ctrl.toggleLock,
        ),
        body: Column(
          children: [
            ScanPanel(
              key: _scanKey,
              onScan: _ctrl.handleScan,
              notice: s.notice,
            ),
            SectionHeader(
              title: l.lines,
              count: s.lines.length,
              padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.md, AppSpace.xs, 0),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: AppDurations.base,
                child: s.lines.isEmpty
                    ? EmptyState(
                        key: const ValueKey('empty'),
                        icon: Icons.qr_code_scanner_rounded,
                        title: l.emptyLinesTitle,
                        message: _emptyHint(l, s),
                        compact: true,
                      )
                    : ListView.builder(
                        key: const ValueKey('list'),
                        padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.lg),
                        itemCount: s.lines.length,
                        itemBuilder: (_, i) => _TxLineTile(
                          key: ValueKey(s.lines[i].id),
                          line: s.lines[i],
                          kind: kind,
                          // Rows without their own bin are posted with the header's.
                          from: s.lines[i].from ?? s.from,
                          to: s.lines[i].to ?? s.to,
                          selected: s.selectedId == s.lines[i].id,
                          available: s.available[s.lines[i].id],
                          onTap: () {
                            if (s.selectedId != s.lines[i].id) _ctrl.select(s.lines[i].id);
                            _editLine(s.lines[i]);
                          },
                          onLongPress: () => _editLine(s.lines[i]),
                          onQty: (q) => _ctrl.updateQty(s.lines[i].id, q),
                          onRemove: () => _ctrl.remove(s.lines[i].id),
                          onKeypad: () async {
                            final line = s.lines[i];
                            final q = await showQuantityKeypad(
                              context,
                              title: line.item.code,
                              subtitle: line.item.description,
                              initial: line.quantity,
                              uom: line.item.uom,
                              allowDecimal: line.item.decimalQty,
                              max: s.available[line.id],
                              maxLabel: s.available[line.id] == null ? null : l.availableAtSource(Fmt.qty(s.available[line.id]!)),
                            );
                            if (q != null) _ctrl.updateQty(line.id, q);
                          },
                        ),
                      ),
              ),
            ),
          ],
        ),
        bottomBar: ScanActionBar(
          keys: keys,
          summary: l.linesCount(s.lines.length),
          detail: l.totalUnits(Fmt.qty(s.totalQty)),
          saveTooltip: kind == TxKind.transferRequest ? l.createRequest : l.review,
          onSave: s.lines.isEmpty ? null : _review,
          onRemoveAll: s.lines.isEmpty ? null : _clear,
          onRemoveSelected: s.selectedId == null ? null : _removeSelected,
        ),
      ),
    );
  }

  String _emptyHint(AppLocalizations l, TxSessionState s) {
    if (widget.kind.usesSource && s.from == null) return l.emptyHintScanSource;
    if (widget.kind.usesTarget && s.to == null && !widget.kind.usesSource) return l.emptyHintScanTarget;
    return l.emptyHintScanItem;
  }
}

class _TxLineTile extends StatelessWidget {
  const _TxLineTile({
    super.key,
    required this.line,
    required this.kind,
    required this.from,
    required this.to,
    required this.selected,
    required this.available,
    required this.onTap,
    required this.onLongPress,
    required this.onQty,
    required this.onRemove,
    required this.onKeypad,
  });

  final TxLine line;
  final TxKind kind;
  final LocationRef? from;
  final LocationRef? to;
  final bool selected;
  final double? available;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<double> onQty;
  final VoidCallback onRemove;
  final VoidCallback onKeypad;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final item = line.item;
    final tracked = kind != TxKind.transferRequest;
    final missingBatch = tracked && item.isBatch && line.batch == null;
    final missingSerial = tracked && item.isSerial && line.serial == null;
    final overStock = available != null && line.quantity > available!;
    final hasError = missingBatch || missingSerial || overStock || line.quantity <= 0;
    final missingBin = (kind.usesSource && from == null) || (kind.usesTarget && to == null);
    final serialLocked = item.isSerial && line.serial != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: Dismissible(
        key: ValueKey('dismiss-${line.id}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => onRemove(),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: AppSpace.lg),
          decoration: BoxDecoration(color: p.dangerSoft, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Icon(Icons.delete_outline_rounded, color: p.danger),
        ),
        child: ItemLineTile(
          code: item.code,
          description: item.description,
          selected: selected,
          statusColor: hasError
              ? p.danger
              : missingBin
                  ? p.warning
                  : p.success,
          onTap: onTap,
          onLongPress: onLongPress,
          footer: _LineLocations(kind: kind, from: from, to: to),
          chips: [
            if (line.batch != null) LineChip(icon: Icons.layers_rounded, text: line.batch!),
            if (missingBatch) LineChip(icon: Icons.layers_rounded, text: l.batchMissing, tone: Tone.danger),
            if (line.serial != null) LineChip(icon: Icons.tag_rounded, text: line.serial!),
            if (missingSerial) LineChip(icon: Icons.tag_rounded, text: l.serialMissing, tone: Tone.danger),
            if (line.expiry != null) LineChip(icon: Icons.event_rounded, text: Fmt.shortDate(line.expiry!)),
            if (available != null)
              LineChip(
                icon: Icons.inventory_2_outlined,
                text: l.availableShort(Fmt.qty(available!)),
                tone: overStock ? Tone.danger : Tone.neutral,
              ),
          ],
          trailing: serialLocked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('1', style: context.text.titleMedium?.copyWith(fontFeatures: AppTheme.tabular)),
                    Text(item.uom, style: context.text.bodySmall?.copyWith(fontSize: 11)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    QuantityStepper(
                      value: line.quantity,
                      onChanged: onQty,
                      min: item.isSerial ? 1 : 0,
                      max: item.isSerial ? 1 : null,
                      onTapValue: onKeypad,
                    ),
                    const SizedBox(height: 2),
                    Text(item.uom, style: context.text.bodySmall?.copyWith(fontSize: 11)),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The row's ⊖ From and ⊕ To bins side by side, as on every legacy scan row
/// (ScanRowsView: FromLoc / ToLoc). A side the row still needs is shown in
/// the warning colour (the legacy orange ⚠).
class _LineLocations extends StatelessWidget {
  const _LineLocations({required this.kind, required this.from, required this.to});
  final TxKind kind;
  final LocationRef? from;
  final LocationRef? to;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    Widget side(IconData icon, LocationRef? loc) {
      final color = loc == null ? p.warning : p.textSecondary;
      return Expanded(
        child: Row(
          children: [
            Icon(icon, size: 14, color: loc == null ? p.warning : p.accent),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                loc?.label ?? (kind.binLevel ? l.lineScanBin : l.lineScanWarehouse),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelMedium?.copyWith(
                  color: color,
                  fontFamily: loc == null ? null : 'monospace',
                  fontWeight: loc == null ? FontWeight.w600 : null,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        if (kind.usesSource) side(Icons.remove_circle_outline_rounded, from),
        if (kind.usesSource && kind.usesTarget) const SizedBox(width: AppSpace.sm),
        if (kind.usesTarget) side(Icons.add_circle_outline_rounded, to),
      ],
    );
  }
}

class _LineEdit {
  const _LineEdit.update(TxLine this.line) : remove = false;
  const _LineEdit.remove()
      : line = null,
        remove = true;
  final TxLine? line;
  final bool remove;
}

class _LineEditorSheet extends ConsumerStatefulWidget {
  const _LineEditorSheet({required this.line, required this.kind, required this.source, required this.available});
  final TxLine line;
  final TxKind kind;
  final LocationRef? source;
  final double? available;

  @override
  ConsumerState<_LineEditorSheet> createState() => _LineEditorSheetState();
}

class _LineEditorSheetState extends ConsumerState<_LineEditorSheet> {
  late TxLine _line = widget.line;
  late final _batch = TextEditingController(text: widget.line.batch ?? '');
  late final _serial = TextEditingController(text: widget.line.serial ?? '');

  @override
  void dispose() {
    _batch.dispose();
    _serial.dispose();
    super.dispose();
  }

  bool get _fromStock => widget.kind.checksStock && widget.source != null;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final item = _line.item;
    final tracked = widget.kind != TxKind.transferRequest;
    final stock = _fromStock ? ref.watch(locationStockProvider(widget.source!)).value : null;
    final sourceRecords = stock?.where((r) => r.itemCode == item.code).toList() ?? const [];

    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CodeText(item.code, color: context.palette.accent, style: context.text.titleSmall),
                      Text(item.description, style: context.text.titleLarge),
                    ],
                  ),
                ),
                StatusBadge(label: item.management.label(l), tone: Tone.info),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            Row(
              children: [
                Expanded(child: Text(l.quantity, style: context.text.titleSmall)),
                if (item.isSerial && tracked)
                  Text('1 ${item.uom}', style: context.text.titleMedium)
                else
                  QuantityStepper(
                    value: _line.quantity,
                    onChanged: (q) => setState(() => _line = _line.copyWith(quantity: q)),
                    onTapValue: () async {
                      final q = await showQuantityKeypad(
                        context,
                        title: item.code,
                        initial: _line.quantity,
                        uom: item.uom,
                        max: widget.available,
                        allowDecimal: item.decimalQty,
                      );
                      if (q != null) setState(() => _line = _line.copyWith(quantity: q));
                    },
                  ),
              ],
            ),
            if (widget.available != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(l.availableAtSource(Fmt.qty(widget.available!)), style: context.text.bodySmall),
              ),
            if (tracked && item.isBatch) ...[
              const SizedBox(height: AppSpace.md),
              Text(l.batch, style: context.text.titleSmall),
              const SizedBox(height: AppSpace.xs),
              if (_fromStock)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final r in sourceRecords.where((r) => r.batch != null))
                      ChoiceChip(
                        selected: _line.batch == r.batch,
                        onSelected: (_) => setState(() => _line = _line.copyWith(batch: r.batch, expiry: r.expiry)),
                        label: Text('${r.batch} · ${Fmt.qty(r.quantity)}'),
                      ),
                    if (sourceRecords.isEmpty) Text(l.noBatchesAtSource, style: context.text.bodySmall),
                  ],
                )
              else ...[
                TextField(
                  controller: _batch,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(hintText: l.batchHint, prefixIcon: const Icon(Icons.layers_rounded, size: 20)),
                  onChanged: (v) => setState(() => _line = v.trim().isEmpty ? _line.copyWith(clearBatch: true) : _line.copyWith(batch: v.trim())),
                ),
                const SizedBox(height: AppSpace.xs),
                OutlinedButton.icon(
                  onPressed: () async {
                    final now = DateTime.now();
                    final d = await showDatePicker(
                      context: context,
                      firstDate: now.subtract(const Duration(days: 30)),
                      lastDate: now.add(const Duration(days: 365 * 5)),
                      initialDate: _line.expiry ?? now.add(Duration(days: item.shelfLifeDays ?? 365)),
                    );
                    if (d != null) setState(() => _line = _line.copyWith(expiry: d));
                  },
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: Text(_line.expiry == null ? l.setExpiry : l.expiresOn(Fmt.date(_line.expiry!))),
                ),
              ],
            ],
            if (tracked && item.isSerial) ...[
              const SizedBox(height: AppSpace.md),
              Text(l.serial, style: context.text.titleSmall),
              const SizedBox(height: AppSpace.xs),
              if (_fromStock)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final r in sourceRecords.where((r) => r.serial != null))
                      ChoiceChip(
                        selected: _line.serial == r.serial,
                        onSelected: (_) => setState(() => _line = _line.copyWith(serial: r.serial)),
                        label: Text(r.serial!),
                      ),
                    if (sourceRecords.isEmpty) Text(l.noSerialsAtSource, style: context.text.bodySmall),
                  ],
                )
              else
                TextField(
                  controller: _serial,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(hintText: l.serialHint, prefixIcon: const Icon(Icons.tag_rounded, size: 20)),
                  onChanged: (v) => setState(() => _line = v.trim().isEmpty ? _line.copyWith(clearSerial: true) : _line.copyWith(serial: v.trim())),
                ),
            ],
            const SizedBox(height: AppSpace.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: context.palette.danger),
                    onPressed: () => Navigator.pop(context, const _LineEdit.remove()),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(l.remove),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                // Equal widths: at 1:2 the Remove label ("Entfernen",
                // "Eltávolítás") wrapped onto two lines on phone screens.
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(context, _LineEdit.update(_line)),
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

/// Header fields on the review page (reference, reason, remarks, due date).
class _ReviewForm extends ConsumerStatefulWidget {
  const _ReviewForm({required this.kind});
  final TxKind kind;

  @override
  ConsumerState<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends ConsumerState<_ReviewForm> {
  late final _s = ref.read(txSessionProvider(widget.kind));
  late final _reference = TextEditingController(text: _s.reference);
  late final _remarks = TextEditingController(text: _s.remarks);

  @override
  void dispose() {
    _reference.dispose();
    _remarks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ctrl = ref.read(txSessionProvider(widget.kind).notifier);
    final s = ref.watch(txSessionProvider(widget.kind));
    final reasons = [l.reasonProduction, l.reasonScrap, l.reasonSample, l.reasonInternal, l.reasonCorrection];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.documentDetails.toUpperCase(), style: context.text.labelSmall),
          const SizedBox(height: AppSpace.sm),
          if (widget.kind == TxKind.goodsReceipt) ...[
            TextField(
              controller: _reference,
              onChanged: ctrl.setReference,
              decoration: InputDecoration(labelText: l.referenceDeliveryNote, prefixIcon: const Icon(Icons.receipt_outlined, size: 20)),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          if (widget.kind == TxKind.goodsIssue) ...[
            DropdownButtonFormField<String>(
              initialValue: s.reason,
              decoration: InputDecoration(labelText: l.issueReason, prefixIcon: const Icon(Icons.label_outline_rounded, size: 20)),
              items: [for (final r in reasons) DropdownMenuItem(value: r, child: Text(r))],
              onChanged: (v) => v == null ? null : ctrl.setReason(v),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          if (widget.kind == TxKind.transferRequest) ...[
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                  context: context,
                  firstDate: DateTime(now.year, now.month, now.day),
                  lastDate: now.add(const Duration(days: 90)),
                  initialDate: s.dueDate ?? now,
                );
                if (d != null) ctrl.setDueDate(d);
              },
              icon: const Icon(Icons.event_rounded, size: 18),
              label: Text(l.dueDateValue(Fmt.date(s.dueDate ?? DateTime.now()))),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          TextField(
            controller: _remarks,
            onChanged: ctrl.setRemarks,
            maxLines: 2,
            minLines: 1,
            decoration: InputDecoration(labelText: l.remarks, prefixIcon: const Icon(Icons.notes_rounded, size: 20)),
          ),
        ],
      ),
    );
  }
}

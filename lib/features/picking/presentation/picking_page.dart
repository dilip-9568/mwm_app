import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/scanner/scan_notice.dart';
import '../../../core/scanner/scanner_service.dart';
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
import '../../../shared/models/location.dart';
import '../../../shared/models/stock.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/scan_drafts.dart';
import '../../../shared/widgets/paused_scans.dart';
import '../application/pick_drafts.dart';
import '../application/picking_controller.dart';

/// Guided picking for one pick list: go to bin → scan bin → scan item.
class PickingPage extends ConsumerStatefulWidget {
  const PickingPage({super.key, required this.absEntry});
  final int absEntry;

  @override
  ConsumerState<PickingPage> createState() => _PickingPageState();
}

class _PickingPageState extends ConsumerState<PickingPage> {
  final _scanKey = GlobalKey<ScanPanelState>();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Lines just fully picked: they stay on the list a moment, marked done,
  /// then slide away slowly so the picker sees where the line went.
  final _leaving = <int>{};

  PickingController get _ctrl => ref.read(pickingControllerProvider(widget.absEntry).notifier);

  /// Runs a change made by hand that is refused when the bin holds too little:
  /// the notice and the error alert are those of a scan.
  Future<void> _check(Future<ScanTone?> Function() change) async => _scanKey.currentState?.check(change);

  /// Stock of [itemCode], or null when it can't be read, which is reported.
  Future<List<StockRecord>?> _stockOf(String itemCode) async {
    List<StockRecord>? stock;
    await _check(() async {
      stock = await ref.read(inventoryRepositoryProvider).stockForItem(itemCode);
      return null;
    });
    return stock;
  }

  Future<void> _changeBin(PickingState s, PickLine line) async {
    final stock = await _stockOf(line.itemCode);
    if (stock == null || !mounted) return;
    final loc = await showLocationPicker(
      context,
      title: context.l10n.changeSourceBin,
      initial: LocationRef(s.warehouseOf(line.lineNum), s.bins[line.lineNum]),
      fixedWarehouse: s.warehouseOf(line.lineNum),
      highlightBins: {for (final r in stock) r.binCode},
    );
    if (loc?.binCode case final bin?) await _check(() => _ctrl.changeBin(line.lineNum, bin));
  }

  /// Chooses the bin of one scanned row; the bins that hold its batch or
  /// serial are highlighted.
  Future<void> _changeRowBin(PickingState s, Pick pick) async {
    _ctrl.selectPick(pick.id);
    final code = s.line(pick.lineNum).itemCode;
    final stock = await _stockOf(code);
    if (stock == null || !mounted) return;
    final loc = await showLocationPicker(
      context,
      title: '${context.l10n.changeBin} · $code',
      initial: LocationRef(s.warehouseOf(pick.lineNum), pick.bin),
      fixedWarehouse: s.warehouseOf(pick.lineNum),
      highlightBins: {
        for (final r in stock)
          if ((pick.batch == null || r.batch == pick.batch) && (pick.serial == null || r.serial == pick.serial)) r.binCode,
      },
    );
    if (loc?.binCode case final bin?) await _check(() => _ctrl.changeRowBin(pick.id, bin));
    _scanKey.currentState?.focus();
  }

  /// A quantity typed on a line: a new row, up to what the line still needs
  /// and its bin holds.
  Future<void> _enterQty(PickingState s, PickLine line) async {
    // Batch- and serial-managed items are scanned; their rows can be edited.
    if (_ctrl.needsScan(line.lineNum)) {
      _ctrl.sayScanRequired(line.lineNum);
      _scanKey.currentState?.focus();
      return;
    }
    final open = s.openOf(line.lineNum);
    if (open <= 0 || (_scanKey.currentState?.isBusy ?? false)) return;
    var max = 0.0;
    await _check(() async {
      max = await _ctrl.maxEntry(line.lineNum);
      return max > 0 ? null : ScanTone.error;
    });
    if (!mounted) return;
    if (max <= 0) {
      _scanKey.currentState?.focus();
      return;
    }
    final item = s.items[line.itemCode];
    final q = await showQuantityKeypad(
      context,
      title: line.itemCode,
      subtitle: item?.description,
      max: max,
      maxLabel: max < open ? context.l10n.availableAtSource(Fmt.qty(max)) : context.l10n.openQty(Fmt.qty(open)),
      uom: item?.uom ?? '',
      step: s.stepOf(line.lineNum),
    );
    if (q != null) await _check(() => _ctrl.addEntered(line.lineNum, q));
    _scanKey.currentState?.focus();
  }

  /// Changes one scanned row only: a quantity is typed, or its right bin is
  /// scanned, with the keypad still open or once it was closed.
  Future<void> _editPick(PickingState s, Pick pick) async {
    _ctrl.selectPick(pick.id);
    String? bin;
    double? q;
    if (pick.serial == null) {
      final sub = ref.read(scannerServiceProvider).scans.listen((raw) async {
        // Only a bin closes the keypad, so that a stray scan of an item does
        // not lose what was typed. A failed lookup is reported by the panel.
        final close = await _ctrl.isBin(raw).catchError((Object _) => true);
        if (!close || bin != null || !mounted || (ModalRoute.of(context)?.isCurrent ?? true)) return;
        bin = raw;
        Navigator.pop(context);
      });
      q = await _typeQty(s, pick);
      unawaited(sub.cancel());
      if (!mounted) return;
    }
    if (q != null) {
      await _check(() => _ctrl.setPickQty(pick.id, q!));
    } else {
      _ctrl.awaitRowBin(pick.id);
      if (bin case final raw?) await _scanKey.currentState?.handle(raw);
    }
    _scanKey.currentState?.focus();
  }

  Future<double?> _typeQty(PickingState s, Pick pick) {
    final code = s.line(pick.lineNum).itemCode;
    final item = s.items[code];
    return showQuantityKeypad(
      context,
      title: code,
      subtitle: [pick.bin, ?pick.batch].where((v) => v.isNotEmpty).join(' · '),
      initial: pick.quantity,
      max: _ctrl.maxOf(pick),
      uom: item?.uom ?? '',
      step: pick.step,
    );
  }

  /// What only the picker can settle about the scans of a paused list. No
  /// scan is taken before it is answered.
  bool _asking = false;
  Future<void> _askAboutScans(PickingState s) async {
    if (_asking) return;
    _asking = true;
    final l = context.l10n;
    if (s.gone.isNotEmpty) {
      await showScansDialog(
        context,
        title: l.scansGoneTitle,
        message: l.scansGoneMessage,
        scans: [for (final g in s.gone) g.pick.named(g.itemCode)],
        confirmLabel: l.ok,
        mustAnswer: true,
      );
      if (!mounted) return;
      _ctrl.dropGone();
    }
    if (s.unsure.isNotEmpty) {
      final keep = await showScansDialog(
        context,
        title: l.scansUnsureTitle,
        message: l.scansUnsureMessage,
        details: [
          for (final line in s.pickList.lines)
            if (s.unsure.contains(line.lineNum))
              '${line.itemCode}\n${l.inSapNow(Fmt.qty(line.pickedQty), Fmt.qty(line.requiredQty))}',
        ],
        scans: [
          for (final p in s.scans)
            if (s.unsure.contains(p.lineNum)) p.named(s.line(p.lineNum).itemCode),
        ],
        confirmLabel: l.scansNotInSap,
        otherLabel: l.scansAreInSap,
        mustAnswer: true,
      );
      if (!mounted) return;
      if (keep != null) _ctrl.settleUnsure(inSap: !keep);
    }
    _asking = false;
    _scanKey.currentState?.focus();
  }

  Future<void> _removeAll() async {
    if (await confirmRemoveAll(context)) _ctrl.resetAll();
    _scanKey.currentState?.focus();
  }

  /// The selected scanned row, else everything scanned on the selected line.
  Future<void> _removeSelected(PickingState s) async {
    final pick = s.pick(s.selectedPick);
    final line = pick == null ? s.currentLine : s.line(pick.lineNum);
    if (line == null) return;
    if (await confirmRemoveSelected(context, line.itemCode)) {
      pick == null ? _ctrl.resetLine(line.lineNum) : _ctrl.removePick(pick.id);
    }
    _scanKey.currentState?.focus();
  }

  Future<void> _save(PickingState s) async {
    final l = context.l10n;
    await showTransactionReview(
      context,
      TransactionReviewPage(
        title: l.modulePicking,
        object: SapObject.pickList,
        issues: _ctrl.validate(),
        postLabel: l.savePick,
        confirmMessage: l.confirmSavePick,
        facts: [
          if (s.pickList.transferRequestNum case final request?) ...[
            ReviewFact(l.from, s.pickList.warehouseLabel, icon: Icons.logout_rounded),
            ReviewFact(l.to, s.pickList.toWarehouse, icon: Icons.login_rounded),
            ReviewFact(l.baseDocument, Fmt.doc(SapObject.transferRequest, request), icon: Icons.link_rounded, mono: true),
          ] else ...[
            ReviewFact(l.customer, s.pickList.customer.name, icon: Icons.business_rounded),
            ReviewFact(l.salesOrder, Fmt.doc(SapObject.salesOrder, s.pickList.salesOrderNum), icon: Icons.link_rounded, mono: true),
          ],
          ReviewFact(l.progress, l.linesDone(s.doneLines, s.pickList.lines.length), icon: Icons.checklist_rounded),
          ReviewFact(l.picker, ref.read(currentUserNameProvider), icon: Icons.person_outline_rounded),
        ],
        lines: [
          // Only what was scanned, one row per scan as on the scan screen.
          for (final pick in s.scans)
            ReviewLine(
              code: s.line(pick.lineNum).itemCode,
              description: s.items[s.line(pick.lineNum).itemCode]?.description ?? '',
              quantity: pick.quantity,
              uom: s.items[s.line(pick.lineNum).itemCode]?.uom ?? '',
              footer: LineLocations(
                  usesFrom: true, from: pick.bin.isEmpty ? null : pick.bin, missing: l.lineScanBin),
              chips: [
                if (pick.batch != null) LineChip(icon: Icons.layers_rounded, text: pick.batch!),
                if (pick.serial != null) LineChip(icon: Icons.tag_rounded, text: pick.serial!),
              ],
            ),
        ],
        returnTo: '/picking',
        onPost: _ctrl.save,
      ),
    );
    if (mounted) _scanKey.currentState?.focus();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final async = ref.watch(pickingControllerProvider(widget.absEntry));
    final s = async.value;
    final current = s?.currentLine;
    // The scanned row tapped to correct its bin.
    final row = s?.pick(s.binFor);

    ref.listen(pickingControllerProvider(widget.absEntry), (prev, next) {
      final a = prev?.value, b = next.value;
      if (b != null && (b.gone.isNotEmpty || b.unsure.isNotEmpty)) unawaited(_askAboutScans(b));
      // Only picks on the same list: a reload (after saving) animates nothing.
      if (a == null || b == null || !identical(a.pickList, b.pickList)) return;
      if (b.picks.length > a.picks.length) scrollToLastRow(_scroll);
      final completed = {for (final l in b.pickList.lines) if (!a.isDone(l) && b.isDone(l)) l.lineNum};
      final reopened = {for (final n in _leaving) if (!b.isDone(b.line(n))) n};
      if (completed.isEmpty && reopened.isEmpty) return;
      setState(() => _leaving
        ..addAll(completed)
        ..removeAll(reopened));
    });

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnChangeBin, Icons.place_rounded,
          s == null
              ? null
              : row != null
                  ? () => _changeRowBin(s, row)
                  : current == null
                      ? null
                      : () => _changeBin(s, current)),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnSave, Icons.save_rounded, s == null || !s.changed ? null : () => _save(s)),
      FnKey(LogicalKeyboardKey.delete, 'Del', l.fnClearLine, Icons.backspace_outlined,
          s?.pick(s.selectedPick) != null
              ? () => _ctrl.removePick(s!.selectedPick!)
              : current == null || !s!.scannedOn(current.lineNum)
                  ? null
                  : () => _ctrl.resetLine(current.lineNum)),
      FnKey(LogicalKeyboardKey.tab, 'Tab', l.fnSkip, Icons.skip_next_rounded, current == null ? null : _ctrl.skip),
    ];

    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        final paused = ref.read(pickDraftsProvider)[widget.absEntry];
        if (popped && paused != null) showPausedToast(context, paused.scans.length);
      },
      child: FunctionKeyScope(
        keys: keys,
        allowDelete: () => _scanKey.currentState?.isFieldEmpty ?? true,
        child: WorkflowScaffold(
          title: l.modulePicking,
          object: SapObject.pickList,
          subtitle: s == null ? null : '${Fmt.doc(SapObject.pickList, s.pickList.absEntry)} · ${s.pickList.sourceRef(l)}',
          actions: const [ScanIndicator()],
          header: s == null
              ? null
              : LocationHeader(
                  from: s.sourceBin != null
                      ? LocationRef(s.sourceWarehouse ?? s.pickList.warehouseCode, s.sourceBin)
                      : current == null
                          ? null
                          : LocationRef(s.warehouseOf(current.lineNum), s.chosenBin(current.lineNum)),
                  usesFrom: true,
                  locked: s.locked || s.sourceBin != null,
                  onPickFrom: current == null ? null : () => _changeBin(s, current),
                  onToggleLock: _ctrl.toggleBinLock,
                ),
          body: AsyncValueView(
            value: async,
            onRetry: () => ref.invalidate(pickingControllerProvider(widget.absEntry)),
            data: (s) {
              final shown = s.pickList.lines.where((l) => !s.isDone(l) || _leaving.contains(l.lineNum)).toList();
              final scans = s.scans;
              return Column(
                children: [
                  // Fixed, so its message stays in sight while the rows scroll.
                  ScanPanel(
                    key: _scanKey,
                    onScan: _ctrl.handleScan,
                    notice: s.notice,
                    hint: row != null
                        ? l.lineScanBin
                        : s.sourceBin != null || (current != null && s.binConfirmed)
                            ? l.scanItemHint
                            : null,
                  ),
                  Expanded(
                    child: CustomScrollView(
                      controller: _scroll,
                      slivers: [
                        SliverToBoxAdapter(
                          child: DocumentHeader(
                            object: s.pickList.source.$1,
                            docNum: s.pickList.source.$2,
                            title: s.pickList.title,
                            subtitle: s.pickList.shipTo.isEmpty ? null : s.pickList.shipTo,
                            progress: s.progress,
                            badges: [StatusBadge(label: s.pickList.priority.label(l), tone: s.pickList.priority.tone)],
                            meta: [
                              (Icons.checklist_rounded, l.linesDone(s.doneLines, s.pickList.lines.length)),
                              (Icons.warehouse_outlined, s.pickList.warehouseLabel),
                            ],
                          ),
                        ),
                        if (s.pickList.overPicked) SliverToBoxAdapter(child: _OverPickedCard(s.pickList)),
                        if (s.pickList.lines.isNotEmpty && s.doneLines == s.pickList.lines.length)
                          const SliverToBoxAdapter(child: _AllPickedCard()),
                        SliverToBoxAdapter(child: SectionHeader(title: l.pickLines, count: s.shownLines.length)),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.lg),
                          sliver: SliverList.builder(
                            itemCount: shown.length,
                            itemBuilder: (_, i) {
                              final line = shown[i];
                              final started = s.scannedOn(line.lineNum);
                              final done = s.isDone(line);
                              final p = context.palette;
                              final stock = done ? null : _ctrl.stockOfLine(line.lineNum);
                              final tile = Padding(
                                key: ValueKey(line.lineNum),
                                padding: const EdgeInsets.only(bottom: AppSpace.xs),
                                child: ItemLineTile(
                                  code: line.itemCode,
                                  description: s.items[line.itemCode]?.description ?? '',
                                  selected: s.current == line.lineNum,
                                  statusColor: done ? p.success : (started ? p.warning : p.borderStrong),
                                  leading: Icon(
                                    done ? Icons.check_circle_rounded : (started ? Icons.timelapse_rounded : Icons.radio_button_unchecked_rounded),
                                    color: done ? p.success : (started ? p.warning : p.textTertiary),
                                    size: 22,
                                  ),
                                  onTap: () {
                                    _ctrl.select(line.lineNum);
                                    _enterQty(s, line);
                                  },
                                  onLongPress: () => _enterQty(s, line),
                                  chips: [
                                    if (stock != null)
                                      AvailableChip(stock.onHand, tone: stock.enough ? Tone.neutral : Tone.warning),
                                  ],
                                  // ⊖ the warehouse, until a bin is scanned or
                                  // chosen for the line (old app).
                                  footer: LineLocations(
                                      usesFrom: true,
                                      from: s.chosenBin(line.lineNum) ?? s.warehouseOf(line.lineNum),
                                      missing: l.lineScanBin),
                                  // As in the old app, only what is left to
                                  // pick, counted down by each scan.
                                  trailing: QtyText(
                                    key: ValueKey('left-${line.lineNum}'),
                                    quantity: Fmt.qty(s.openOf(line.lineNum)),
                                    uom: s.items[line.itemCode]?.uom ?? '',
                                    color: done ? p.success : null,
                                  ),
                                ),
                              );
                              if (!done) return tile;
                              return _LeavingLine(
                                key: ValueKey('leaving-${line.lineNum}'),
                                onGone: () {
                                  if (mounted) setState(() => _leaving.remove(line.lineNum));
                                },
                                child: tile,
                              );
                            },
                          ),
                        ),
                        // Every scan is its own row (old app), the latest last.
                        // What SAP already holds only counts on its pick line.
                        if (scans.isNotEmpty) ...[
                          SliverToBoxAdapter(child: SectionHeader(title: l.scannedRows, count: scans.length)),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.lg),
                            sliver: SliverList.builder(
                              itemCount: scans.length,
                              itemBuilder: (_, i) {
                                final pick = scans[i];
                                return _PickTile(
                                  key: ValueKey('pick-${pick.id}'),
                                  pick: pick,
                                  item: s.items[s.line(pick.lineNum).itemCode],
                                  code: s.line(pick.lineNum).itemCode,
                                  selected: s.selectedPick == pick.id,
                                  max: _ctrl.maxOf(pick),
                                  available: _ctrl.stockOfPick(pick),
                                  problems: _ctrl.problemsOf(pick),
                                  over: s.overOf(pick.lineNum),
                                  onTap: () => _editPick(s, pick),
                                  onChangeBin: () => _changeRowBin(s, pick),
                                  onQty: (q) => _check(() => _ctrl.setPickQty(pick.id, q)),
                                  onRemove: () => _ctrl.removePick(pick.id),
                                );
                              },
                            ),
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
                  summary: l.linesDone(s.doneLines, s.pickList.lines.length),
                  detail: l.totalUnits(Fmt.qty(s.scannedTotal)),
                  saveTooltip: l.savePick,
                  onSave: s.changed ? () => _save(s) : null,
                  onRemoveAll: s.changed ? _removeAll : null,
                  onRemoveSelected: s.pick(s.selectedPick) != null || s.scannedOn(current?.lineNum)
                      ? () => _removeSelected(s)
                      : null,
                ),
        ),
      ),
    );
  }
}

/// One scanned row: its own bin, batch or serial, and quantity.
class _PickTile extends StatelessWidget {
  const _PickTile({
    super.key,
    required this.pick,
    required this.item,
    required this.code,
    required this.selected,
    required this.max,
    required this.available,
    required this.problems,
    required this.over,
    required this.onTap,
    required this.onChangeBin,
    required this.onQty,
    required this.onRemove,
  });

  final Pick pick;
  final Item? item;
  final String code;
  final bool selected;
  final double max;

  /// What the row's bin holds of its batch; null while it has no bin.
  final double? available;

  /// Why it can't be saved as it is, and how much too much its line holds.
  final List<ScanProblem> problems;
  final double over;
  final VoidCallback onTap;
  final VoidCallback onChangeBin;
  final ValueChanged<double> onQty;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final wrongBin = problems.any((v) => v != ScanProblem.overLine);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: SwipeToRemove(
        id: 'pick-${pick.id}',
        onRemove: onRemove,
        child: ItemLineTile(
          code: code,
          description: item?.description ?? '',
          selected: selected,
          statusColor: problems.isNotEmpty ? p.danger : (pick.bin.isEmpty ? p.warning : p.success),
          onTap: onTap,
          onLongPress: onTap,
          footer: LineLocations(
            usesFrom: true,
            from: pick.bin.isEmpty ? null : pick.bin,
            missing: context.l10n.lineScanBin,
            action: TextButton.icon(
              onPressed: onChangeBin,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: context.text.labelMedium,
              ),
              icon: const Icon(Icons.edit_location_alt_outlined, size: 16),
              label: Text(context.l10n.changeBin, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          chips: [
            if (pick.batch != null) LineChip(icon: Icons.layers_rounded, text: pick.batch!),
            if (pick.serial != null) LineChip(icon: Icons.tag_rounded, text: pick.serial!),
            if (available case final stock?) AvailableChip(stock, tone: wrongBin ? Tone.danger : Tone.neutral),
            for (final problem in problems) ScanProblemChip(problem, over: over, uom: item?.uom ?? ''),
          ],
          trailing: RowQuantity(
            value: pick.quantity,
            step: pick.step,
            max: max,
            uom: item?.uom ?? '',
            fixed: pick.serial != null,
            onChanged: onQty,
            onTapValue: onTap,
          ),
        ),
      ),
    );
  }
}

/// A fully picked line on its way off the list: it shows as done for a
/// moment, then fades and slides out while the lines below close the gap.
class _LeavingLine extends StatefulWidget {
  const _LeavingLine({super.key, required this.onGone, required this.child});
  final VoidCallback onGone;
  final Widget child;

  @override
  State<_LeavingLine> createState() => _LeavingLineState();
}

class _LeavingLineState extends State<_LeavingLine> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..forward().whenComplete(widget.onGone);

  /// Held as done for the first half, then out.
  late final _out = CurvedAnimation(parent: _c, curve: const Interval(0.5, 1, curve: Curves.easeInOutCubic));

  @override
  void dispose() {
    _out.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
        sizeFactor: ReverseAnimation(_out),
        alignment: Alignment.topCenter,
        child: FadeTransition(
          opacity: ReverseAnimation(_out),
          child: SlideTransition(
            position: Tween(begin: Offset.zero, end: const Offset(0.25, 0)).animate(_out),
            child: widget.child,
          ),
        ),
      );
}

/// Lines SAP holds more of than their document needs by now. Only SAP
/// Business One can lower what it holds.
class _OverPickedCard extends StatelessWidget {
  const _OverPickedCard(this.pickList);
  final PickList pickList;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
      child: InfoBanner(
        title: l.overPickedTitle,
        message: [
          l.overPickedMessage,
          for (final line in pickList.lines)
            if (line.overPicked > 0)
              '• ${l.overPickedLine(line.itemCode, Fmt.qty(line.pickedQty), Fmt.qty(line.requiredQty))}',
        ].join('\n'),
        tone: Tone.danger,
        icon: Icons.warning_amber_rounded,
      ),
    );
  }
}

class _AllPickedCard extends StatelessWidget {
  const _AllPickedCard();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
        child: InfoBanner(
          title: context.l10n.allPickedTitle,
          message: context.l10n.allPickedMessage,
          tone: Tone.success,
          icon: Icons.task_alt_rounded,
        ),
      );
}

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
import '../../../shared/models/location.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../application/picking_controller.dart';

/// Guided picking for one pick list: go to bin → scan bin → scan item.
class PickingPage extends ConsumerStatefulWidget {
  const PickingPage({super.key, required this.absEntry});
  final int absEntry;

  @override
  ConsumerState<PickingPage> createState() => _PickingPageState();
}

/// The line's ⊖ source bin, or every bin it was picked from with its
/// quantity (plus the bin its next picks come from) when that is more than
/// one. Null while the line has no bin yet.
String? _binText(PickingState s, PickLine line) {
  final current = s.bins[line.lineNum] ?? '';
  final picked = s.pickedBins(line.lineNum);
  if (picked.keys.every((b) => b == current)) return current.isEmpty ? null : current;
  return [
    for (final e in picked.entries) '${e.key} · ${Fmt.qty(e.value)}',
    if (current.isNotEmpty && !picked.containsKey(current)) current,
  ].join(', ');
}

/// The batches the line was picked in, with their quantity when more than one.
List<LineChip> _batchChips(PickingState s, PickLine line) {
  final batches = s.batchesOf(line.lineNum);
  return [
    for (final e in batches.entries)
      LineChip(icon: Icons.layers_rounded, text: batches.length == 1 ? e.key : '${e.key} · ${Fmt.qty(e.value)}'),
  ];
}

class _PickingPageState extends ConsumerState<PickingPage> {
  final _scanKey = GlobalKey<ScanPanelState>();

  /// Lines just fully picked: they stay on the list a moment, marked done,
  /// then slide away slowly so the picker sees where the line went.
  final _leaving = <int>{};

  PickingController get _ctrl => ref.read(pickingControllerProvider(widget.absEntry).notifier);

  Future<void> _changeBin(PickingState s, PickLine line) async {
    final stock = await ref.read(itemStockProvider(line.itemCode).future);
    if (!mounted) return;
    final loc = await showLocationPicker(
      context,
      title: context.l10n.changeSourceBin,
      initial: LocationRef(s.warehouseOf(line.lineNum), s.bins[line.lineNum]),
      fixedWarehouse: s.warehouseOf(line.lineNum),
      highlightBins: {for (final r in stock) r.binCode},
    );
    if (loc?.binCode != null) _ctrl.changeBin(line.lineNum, loc!.binCode!);
  }

  Future<void> _enterQty(PickingState s, PickLine line) async {
    // Nothing scanned on a batch-managed line yet: its first batch is scanned.
    if (_ctrl.needsBatchScan(line.lineNum)) {
      _ctrl.sayBatchRequired(line.lineNum);
      _scanKey.currentState?.focus();
      return;
    }
    final item = s.items[line.itemCode];
    final q = await showQuantityKeypad(
      context,
      title: line.itemCode,
      subtitle: item?.description,
      initial: s.pickedOf(line.lineNum),
      max: _ctrl.maxEntered(line.lineNum),
      maxLabel: context.l10n.requiredQty(Fmt.qty(line.requiredQty)),
      uom: item?.uom ?? '',
      allowDecimal: !(item?.isSerial ?? false),
      step: s.stepOf(line.lineNum),
    );
    if (q != null) _ctrl.setPicked(line.lineNum, q);
  }

  Future<void> _removeAll() async {
    if (await confirmRemoveAll(context)) _ctrl.resetAll();
    _scanKey.currentState?.focus();
  }

  Future<void> _removeSelected(PickLine line) async {
    if (await confirmRemoveSelected(context, line.itemCode)) _ctrl.resetLine(line.lineNum);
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
          ReviewFact(l.customer, s.pickList.customer.name, icon: Icons.business_rounded),
          ReviewFact(l.salesOrder, Fmt.doc(SapObject.salesOrder, s.pickList.salesOrderNum), icon: Icons.link_rounded, mono: true),
          ReviewFact(l.progress, l.linesDone(s.doneLines, s.pickList.lines.length), icon: Icons.checklist_rounded),
          ReviewFact(l.picker, ref.read(currentUserNameProvider), icon: Icons.person_outline_rounded),
        ],
        lines: [
          for (final line in s.pickList.lines)
            ReviewLine(
              code: line.itemCode,
              description: s.items[line.itemCode]?.description ?? '',
              quantity: s.pickedOf(line.lineNum),
              uom: s.items[line.itemCode]?.uom ?? '',
              footer: LineLocations(usesFrom: true, from: _binText(s, line), missing: l.lineScanBin),
              chips: [
                LineChip(
                  icon: Icons.flag_outlined,
                  text: l.requiredQty(Fmt.qty(line.requiredQty)),
                  tone: s.isDone(line) ? Tone.success : Tone.warning,
                ),
                ..._batchChips(s, line),
                for (final serial in s.serials[line.lineNum] ?? const <String>[])
                  LineChip(icon: Icons.tag_rounded, text: serial),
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

    ref.listen(pickingControllerProvider(widget.absEntry), (prev, next) {
      final a = prev?.value, b = next.value;
      // Only picks on the same list: a reload (after saving) animates nothing.
      if (a == null || b == null || !identical(a.pickList, b.pickList)) return;
      final completed = {for (final l in b.pickList.lines) if (!a.isDone(l) && b.isDone(l)) l.lineNum};
      final reopened = {for (final n in _leaving) if (!b.isDone(b.line(n))) n};
      if (completed.isEmpty && reopened.isEmpty) return;
      setState(() => _leaving
        ..addAll(completed)
        ..removeAll(reopened));
    });

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnChangeBin, Icons.place_rounded,
          s == null || current == null ? null : () => _changeBin(s, current)),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnSave, Icons.save_rounded, s == null || !s.changed ? null : () => _save(s)),
      FnKey(LogicalKeyboardKey.delete, 'Del', l.fnClearLine, Icons.backspace_outlined,
          current == null ? null : () => _ctrl.resetLine(current.lineNum)),
      FnKey(LogicalKeyboardKey.tab, 'Tab', l.fnSkip, Icons.skip_next_rounded, current == null ? null : _ctrl.skip),
    ];

    return FunctionKeyScope(
      keys: keys,
      allowDelete: () => _scanKey.currentState?.isFieldEmpty ?? true,
      child: WorkflowScaffold(
        title: l.modulePicking,
        object: SapObject.pickList,
        subtitle: s == null ? null : '${Fmt.doc(SapObject.pickList, s.pickList.absEntry)} · ${l.salesOrderRef(s.pickList.salesOrderNum)}',
        actions: const [ScanIndicator()],
        header: s == null
            ? null
            : LocationHeader(
                from: s.sourceBin != null
                    ? LocationRef(s.sourceWarehouse ?? s.pickList.warehouseCode, s.sourceBin)
                    : current == null
                        ? null
                        : LocationRef(s.warehouseOf(current.lineNum), s.bins[current.lineNum]),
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
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: DocumentHeader(
                    object: SapObject.salesOrder,
                    docNum: s.pickList.salesOrderNum,
                    title: s.pickList.customer.name,
                    subtitle: s.pickList.shipTo,
                    progress: s.progress,
                    badges: [StatusBadge(label: s.pickList.priority.label(l), tone: s.pickList.priority.tone)],
                    meta: [
                      (Icons.checklist_rounded, l.linesDone(s.doneLines, s.pickList.lines.length)),
                      (Icons.warehouse_outlined, s.pickList.warehouseLabel),
                    ],
                  ),
                ),
                if (s.pickList.lines.isNotEmpty && s.doneLines == s.pickList.lines.length)
                  const SliverToBoxAdapter(child: _AllPickedCard()),
                SliverToBoxAdapter(
                  child: ScanPanel(
                    key: _scanKey,
                    onScan: _ctrl.handleScan,
                    notice: s.notice,
                    hint: s.sourceBin != null || (current != null && s.binConfirmed)
                      ? l.scanItemHint
                      : current == null
                          ? null
                          : l.scanBinHint(s.bins[current.lineNum]!),
                  ),
                ),
                SliverToBoxAdapter(child: SectionHeader(title: l.pickLines, count: s.shownLines.length)),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.lg),
                  sliver: SliverList.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final line = shown[i];
                      final picked = s.pickedOf(line.lineNum);
                      final done = s.isDone(line);
                      final p = context.palette;
                      final tile = Padding(
                        key: ValueKey(line.lineNum),
                        padding: const EdgeInsets.only(bottom: AppSpace.xs),
                        child: ItemLineTile(
                          code: line.itemCode,
                          description: s.items[line.itemCode]?.description ?? '',
                          selected: s.current == line.lineNum,
                          statusColor: done ? p.success : (picked > 0 ? p.warning : p.borderStrong),
                          leading: Icon(
                            done ? Icons.check_circle_rounded : (picked > 0 ? Icons.timelapse_rounded : Icons.radio_button_unchecked_rounded),
                            color: done ? p.success : (picked > 0 ? p.warning : p.textTertiary),
                            size: 22,
                          ),
                          onTap: () {
                            _ctrl.select(line.lineNum);
                            _enterQty(s, line);
                          },
                          onLongPress: () => _enterQty(s, line),
                          footer: LineLocations(usesFrom: true, from: _binText(s, line), missing: l.lineScanBin),
                          chips: [
                            ..._batchChips(s, line),
                            if ((s.serials[line.lineNum] ?? const []).isNotEmpty)
                              LineChip(icon: Icons.tag_rounded, text: l.serialsCount(s.serials[line.lineNum]!.length)),
                          ],
                          trailing: QtyProgressText(
                            done: Fmt.qty(picked),
                            total: Fmt.qty(line.requiredQty),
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
              ],
            );
          },
        ),
        bottomBar: s == null
            ? null
            : ScanActionBar(
                keys: keys,
                summary: l.linesDone(s.doneLines, s.pickList.lines.length),
                detail: l.totalUnits(Fmt.qty(s.pickedTotal)),
                saveTooltip: l.savePick,
                onSave: s.changed ? () => _save(s) : null,
                onRemoveAll: s.pickedTotal > 0 ? _removeAll : null,
                onRemoveSelected: current != null && s.pickedOf(current.lineNum) > 0 ? () => _removeSelected(current) : null,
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

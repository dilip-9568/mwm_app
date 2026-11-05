import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/mock_data/demo_barcodes.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/widgets/document_card.dart';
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

class _PickingPageState extends ConsumerState<PickingPage> {
  final _scanKey = GlobalKey<ScanPanelState>();

  PickingController get _ctrl => ref.read(pickingControllerProvider(widget.absEntry).notifier);

  List<DemoBarcode> _demo(DemoBarcodes d, PickingState s) {
    final out = <DemoBarcode>[];
    final line = s.currentLine;
    if (line != null) {
      final bin = s.bins[line.lineNum]!;
      if (!s.binConfirmed) out.add(d.bin(bin));
      final open = (line.requiredQty - s.pickedOf(line.lineNum)).round();
      final item = s.items[line.itemCode];
      if (item != null && item.isSerial) {
        final taken = s.serials.values.expand((x) => x).toSet();
        final free = d.serialsAt(item.code, bin).where((x) => !taken.contains(x));
        if (free.isNotEmpty) out.add(d.gs1(item.code, serial: free.first));
      } else if (open > 0) {
        out.add(d.gs1(line.itemCode, batch: line.batch, count: open));
      }
    }
    return [...out, d.bin('01-C-04-03'), d.item('PKG-6001'), d.invalid];
  }

  Future<void> _changeBin(PickingState s, PickLine line) async {
    final stock = await ref.read(itemStockProvider(line.itemCode).future);
    if (!mounted) return;
    final loc = await showLocationPicker(
      context,
      title: context.l10n.changeSourceBin,
      initial: LocationRef(s.pickList.warehouseCode, s.bins[line.lineNum]),
      fixedWarehouse: s.pickList.warehouseCode,
      highlightBins: {for (final r in stock) if (line.batch == null || r.batch == line.batch) r.binCode},
    );
    if (loc?.binCode != null) _ctrl.changeBin(line.lineNum, loc!.binCode!);
  }

  Future<void> _enterQty(PickingState s, PickLine line) async {
    final item = s.items[line.itemCode];
    final q = await showQuantityKeypad(
      context,
      title: line.itemCode,
      subtitle: item?.description,
      initial: s.pickedOf(line.lineNum),
      max: line.requiredQty,
      maxLabel: context.l10n.requiredQty(Fmt.qty(line.requiredQty)),
      uom: item?.uom ?? '',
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
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TransactionReviewPage(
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
              chips: [
                LineChip(icon: Icons.place_outlined, text: s.bins[line.lineNum]!),
                LineChip(
                  icon: Icons.flag_outlined,
                  text: l.requiredQty(Fmt.qty(line.requiredQty)),
                  tone: s.isDone(line) ? Tone.success : Tone.warning,
                ),
                if (line.batch != null) LineChip(icon: Icons.layers_rounded, text: line.batch!),
                for (final serial in s.serials[line.lineNum] ?? const <String>[])
                  LineChip(icon: Icons.tag_rounded, text: serial),
              ],
            ),
        ],
        onPost: _ctrl.save,
      ),
    ));
    if (mounted) _scanKey.currentState?.focus();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final async = ref.watch(pickingControllerProvider(widget.absEntry));
    final demo = ref.watch(demoBarcodesProvider);
    final s = async.value;
    final current = s?.currentLine;

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnChangeBin, Icons.place_rounded,
          s == null || current == null ? null : () => _changeBin(s, current)),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.demoScan()),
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
                from: current == null ? null : LocationRef(s.pickList.warehouseCode, s.bins[current.lineNum]),
                usesFrom: true,
                locked: current != null && s.binConfirmed,
                onPickFrom: current == null ? null : () => _changeBin(s, current),
                onToggleLock: _ctrl.toggleBinLock,
              ),
        body: AsyncValueView(
          value: async,
          onRetry: () => ref.invalidate(pickingControllerProvider(widget.absEntry)),
          data: (s) => CustomScrollView(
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
                    (Icons.warehouse_outlined, s.pickList.warehouseCode),
                  ],
                ),
              ),
              SliverToBoxAdapter(
                child: current == null
                    ? const _AllPickedCard()
                    : _TaskCard(
                        state: s,
                        line: current,
                        onChangeBin: () => _changeBin(s, current),
                        onSkip: _ctrl.skip,
                        onQty: () => _enterQty(s, current),
                      ),
              ),
              SliverToBoxAdapter(
                child: ScanPanel(
                  key: _scanKey,
                  onScan: _ctrl.handleScan,
                  demoBarcodes: _demo(demo, s),
                  notice: s.notice,
                  hint: current == null ? null : (s.binConfirmed ? l.scanItemHint : l.scanBinHint(s.bins[current.lineNum]!)),
                ),
              ),
              SliverToBoxAdapter(child: SectionHeader(title: l.pickLines, count: s.pickList.lines.length)),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.lg),
                sliver: SliverList.builder(
                  itemCount: s.pickList.lines.length,
                  itemBuilder: (_, i) {
                    final line = s.pickList.lines[i];
                    final picked = s.pickedOf(line.lineNum);
                    final done = s.isDone(line);
                    final p = context.palette;
                    return Padding(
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
                        onTap: () => _ctrl.select(line.lineNum),
                        onLongPress: () => _enterQty(s, line),
                        chips: [
                          LineChip(icon: Icons.place_outlined, text: s.bins[line.lineNum]!),
                          if (line.batch != null) LineChip(icon: Icons.layers_rounded, text: line.batch!),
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
                  },
                ),
              ),
            ],
          ),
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

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.state,
    required this.line,
    required this.onChangeBin,
    required this.onSkip,
    required this.onQty,
  });

  final PickingState state;
  final PickLine line;
  final VoidCallback onChangeBin;
  final VoidCallback onSkip;
  final VoidCallback onQty;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final item = state.items[line.itemCode];
    final bin = state.bins[line.lineNum]!;
    final picked = state.pickedOf(line.lineNum);
    final confirmed = state.binConfirmed;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
      child: AnimatedContainer(
        duration: AppDurations.base,
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.heroStart, p.heroEnd]),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(l.nextPick.toUpperCase(), style: context.text.labelSmall?.copyWith(color: Colors.white60)),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: AnimatedSwitcher(
                      duration: AppDurations.base,
                      child: confirmed
                          ? Row(
                              key: const ValueKey('ok'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.verified_rounded, size: 15, color: p.success),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    l.binConfirmedLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.labelMedium?.copyWith(color: p.success),
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              l.scanBinToConfirm,
                              key: const ValueKey('pending'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.labelMedium?.copyWith(color: p.warning),
                            ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                Icon(Icons.place_rounded, color: confirmed ? p.success : Colors.white, size: 28),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      bin,
                      style: context.text.displaySmall?.copyWith(color: Colors.white, fontFamily: 'monospace', fontSize: 30),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onChangeBin,
                  style: TextButton.styleFrom(foregroundColor: Colors.white70),
                  child: Text(l.changeBin),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Container(height: 1, color: Colors.white12),
            const SizedBox(height: AppSpace.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(line.itemCode, style: context.text.labelMedium?.copyWith(color: BrandColors.cyan, fontFamily: 'monospace')),
                      Text(
                        item?.description ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(color: Colors.white),
                      ),
                      if (line.batch != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${l.batch}: ${line.batch}',
                            style: context.text.bodySmall?.copyWith(color: Colors.white70, fontFamily: 'monospace'),
                          ),
                        ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: onQty,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        RichText(
                          text: TextSpan(
                            style: context.text.headlineMedium?.copyWith(color: Colors.white, fontFeatures: AppTheme.tabular),
                            children: [
                              TextSpan(text: Fmt.qty(picked)),
                              TextSpan(
                                text: ' / ${Fmt.qty(line.requiredQty)}',
                                style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w500, fontSize: 18),
                              ),
                            ],
                          ),
                        ),
                        Text(item?.uom ?? '', style: context.text.bodySmall?.copyWith(color: Colors.white60)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            ThinProgress(value: line.requiredQty == 0 ? 0 : picked / line.requiredQty, color: BrandColors.cyan, height: 4),
            const SizedBox(height: AppSpace.xs),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onSkip,
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                icon: const Icon(Icons.skip_next_rounded, size: 18),
                label: Text(l.skipLine),
              ),
            ),
          ],
        ),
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

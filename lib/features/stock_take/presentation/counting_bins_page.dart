import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/scanner/scan_notice.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/document_card.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/location.dart';
import '../../../core/widgets/posting.dart';
import '../../../core/widgets/scan/scan_indicator.dart';
import '../../../core/widgets/scan/scan_panel.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/validation/validators.dart';
import '../application/stock_take_controller.dart';

/// The page counting [bin]; [scanned] when its label was just scanned.
String binCountPath(int docEntry, String bin, {bool scanned = false}) =>
    '/stock-take/$docEntry/bin/${Uri.encodeComponent(bin)}${scanned ? '?scanned=1' : ''}';

/// Bin overview of one counting document.
class CountingBinsPage extends ConsumerStatefulWidget {
  const CountingBinsPage({super.key, required this.docEntry});
  final int docEntry;

  @override
  ConsumerState<CountingBinsPage> createState() => _CountingBinsPageState();
}

class _CountingBinsPageState extends ConsumerState<CountingBinsPage> {
  ScanNotice? _notice = ScanNotice(ScanTone.info, NoticeCode.ready);

  Future<ScanTone> _onScan(InventoryCounting c, String raw) async {
    final scanned = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!mounted) return ScanTone.error;
    // Legacy rule: a warehouse code stands for its default bin.
    if (scanned.lacksDefaultBin) {
      setState(() => _notice = ScanNotice(ScanTone.error, NoticeCode.noDefaultBin, {'warehouse': scanned.warehouse!.code}));
      return ScanTone.error;
    }
    final res = scanned.asLocationScan;
    // A warehouse without bins is counted under its own code.
    final location = res.bin?.code ?? (res.target == ScanTarget.warehouse ? res.warehouse?.code : null);
    if (location != null && c.bins.contains(location)) {
      setState(() => _notice = ScanNotice(ScanTone.success, NoticeCode.binConfirmed, {'bin': location}));
      _open(location, scanned: true);
      return ScanTone.success;
    }
    setState(() => _notice = switch (res.target) {
          ScanTarget.unknown => ScanNotice(ScanTone.error, res.unknownNotice, res.unknownArgs),
          ScanTarget.item || ScanTarget.serial || ScanTarget.pallet =>
            ScanNotice(ScanTone.error, NoticeCode.scanBinFirst, {'item': res.item?.code ?? res.code}),
          ScanTarget.bin || ScanTarget.warehouse => ScanNotice(ScanTone.error, NoticeCode.wrongBin,
              {'expected': c.bins.firstWhere((b) => !c.countedBins.contains(b), orElse: () => c.bins.first)}),
        });
    return ScanTone.error;
  }

  /// A bin opened by a tap still has to be scanned before items count.
  void _open(String bin, {bool scanned = false}) => context.push(binCountPath(widget.docEntry, bin, scanned: scanned));

  Future<void> _complete(InventoryCounting c) async {
    final l = context.l10n;
    final catalog = await ref.read(inventoryRepositoryProvider).items(c.lines.map((x) => x.itemCode));
    if (!mounted) return;
    final counted = c.lines.where((x) => x.isCounted).toList()
      ..sort((a, b) {
        final byBin = a.binCode.compareTo(b.binCode);
        return byBin != 0 ? byBin : a.lineNum.compareTo(b.lineNum);
      });
    await showTransactionReview(
      context,
      TransactionReviewPage(
        title: c.title,
        object: SapObject.inventoryCounting,
        issues: DocumentValidators.countingCompletion(c),
        postLabel: l.completeCounting,
        confirmMessage: l.confirmCompleteCounting,
        facts: [
          ReviewFact(l.warehouse, c.warehouseCode, icon: Icons.warehouse_outlined),
          ReviewFact(l.binsLabel, l.binsCounted(c.countedBins.length, c.bins.length), icon: Icons.grid_view_rounded),
          ReviewFact(l.varianceLines, '${counted.where((x) => x.variance != 0).length}', icon: Icons.difference_rounded),
          ReviewFact(l.counter, ref.read(currentUserNameProvider), icon: Icons.person_outline_rounded),
        ],
        lines: [
          for (final line in counted)
            ReviewLine(
              code: line.itemCode,
              description: catalog[line.itemCode]?.description ?? '',
              quantity: line.countedQty!,
              uom: catalog[line.itemCode]?.uom ?? '',
              // The counted bin, shown like every other review's ⊖ bin.
              footer: LineLocations(usesFrom: true, from: line.binCode, missing: l.lineScanBin),
              chips: [
                LineChip(icon: Icons.inventory_outlined, text: context.l10n.expectedQty(Fmt.qty(line.expectedQty))),
                if (line.variance != 0)
                  LineChip(
                    icon: Icons.difference_rounded,
                    text: '${line.variance > 0 ? '+' : ''}${Fmt.qty(line.variance)}',
                    tone: line.variance > 0 ? Tone.info : Tone.danger,
                  ),
              ],
            ),
        ],
        returnTo: '/stock-take',
        onPost: () => completeCounting(ref, c.docEntry),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final async = ref.watch(countingProvider(widget.docEntry));
    final whs = ref.watch(warehouseMapProvider);
    final c = async.value;
    final items = c == null
        ? const <String, Item>{}
        : ref.watch(itemsProvider(ItemCodes(c.lines.map((x) => x.itemCode)))).value ?? const <String, Item>{};
    String total(Iterable<CountLine> lines) =>
        totalByUnit([for (final x in lines) if (x.isCounted) (x.itemCode, x.countedQty!)], items);

    return WorkflowScaffold(
      title: l.moduleStockTake,
      object: SapObject.inventoryCounting,
      subtitle: c == null ? null : Fmt.doc(SapObject.inventoryCounting, c.docNum),
      actions: const [ScanIndicator()],
      body: AsyncValueView(
        value: async,
        onRetry: () => ref.invalidate(countingProvider(widget.docEntry)),
        data: (c) {
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: DocumentHeader(
                  object: SapObject.inventoryCounting,
                  docNum: c.docNum,
                  title: c.title,
                  subtitle: '${c.warehouseCode} · ${whs[c.warehouseCode]?.name ?? ''} · ${Fmt.date(c.countDate)}',
                  progress: c.progress,
                  meta: [
                    (Icons.grid_view_rounded, l.binsCounted(c.countedBins.length, c.bins.length)),
                    (Icons.format_list_bulleted_rounded, l.itemsCount(c.lines.length)),
                    (Icons.scale_rounded, l.countedTotal(total(c.lines))),
                  ],
                ),
              ),
              if (c.completed)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
                    child: InfoBanner(message: l.countingCompletedHint, tone: Tone.success, title: l.statusCompleted),
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: ScanPanel(
                    onScan: (raw) => _onScan(c, raw),
                    notice: _notice,
                    hint: l.scanBinToCount,
                  ),
                ),
              SliverToBoxAdapter(child: SectionHeader(title: l.binsLabel, count: c.bins.length)),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.lg),
                sliver: SliverList.builder(
                  itemCount: c.bins.length,
                  itemBuilder: (_, i) {
                    final bin = c.bins[i];
                    final lines = c.lines.where((x) => x.binCode == bin).toList();
                    final counted = c.countedBins.contains(bin);
                    final variance = lines.where((x) => x.isCounted && x.variance != 0).length;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.xs),
                      child: AppCard(
                        onTap: c.completed ? null : () => _open(bin),
                        padding: const EdgeInsets.all(AppSpace.sm),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: counted ? p.successSoft : p.surfaceAlt,
                                borderRadius: BorderRadius.circular(AppRadius.md),
                                border: Border.all(color: counted ? p.success.withValues(alpha: 0.3) : p.border),
                              ),
                              child: Icon(
                                counted ? Icons.check_rounded : Icons.grid_view_rounded,
                                color: counted ? p.success : p.textTertiary,
                              ),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          bin,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.text.titleMedium?.copyWith(fontFamily: 'monospace'),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpace.xs),
                                      StatusBadge(
                                        label: counted ? l.counted : l.notCounted,
                                        tone: counted ? Tone.success : Tone.neutral,
                                        dot: true,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          l.itemsCountedOf(lines.where((x) => x.isCounted).length, lines.length),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.text.bodySmall,
                                        ),
                                      ),
                                      if (variance > 0) ...[
                                        const SizedBox(width: AppSpace.xs),
                                        StatusBadge(label: l.varianceCount(variance), tone: Tone.warning),
                                      ],
                                    ],
                                  ),
                                  if (lines.any((x) => x.isCounted))
                                    Text(
                                      l.countedTotal(total(lines)),
                                      key: ValueKey('bin-total-$bin'),
                                      style: context.text.labelLarge,
                                    ),
                                ],
                              ),
                            ),
                            if (!c.completed) Icon(Icons.chevron_right_rounded, color: p.textTertiary),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      bottomBar: c == null || c.completed
          ? null
          : BottomActionBar(
              child: Row(
                children: [
                  Expanded(
                    child: BarSummary(
                      primary: l.binsCounted(c.countedBins.length, c.bins.length),
                      secondary: Fmt.percent(c.progress),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: FilledButton.icon(
                      onPressed: c.countedBins.isEmpty ? null : () => _complete(c),
                      icon: const Icon(Icons.task_alt_rounded, size: 20),
                      label: FittedBox(fit: BoxFit.scaleDown, child: Text(l.completeCounting)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

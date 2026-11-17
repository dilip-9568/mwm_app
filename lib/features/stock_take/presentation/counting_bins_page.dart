import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/mock_data/demo_barcodes.dart';
import '../../../core/scanner/scan_notice.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/document_card.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/posting.dart';
import '../../../core/widgets/scan/scan_indicator.dart';
import '../../../core/widgets/scan/scan_panel.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/validation/validators.dart';
import '../application/stock_take_controller.dart';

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
    if (res.target == ScanTarget.bin && c.bins.contains(res.bin!.code)) {
      setState(() => _notice = ScanNotice(ScanTone.success, NoticeCode.binConfirmed, {'bin': res.bin!.code}));
      _open(res.bin!.code);
      return ScanTone.success;
    }
    setState(() => _notice = res.target == ScanTarget.unknown
        ? ScanNotice(ScanTone.error, NoticeCode.unknownBarcode, {'code': res.code})
        : ScanNotice(ScanTone.error, NoticeCode.wrongBin, {'expected': c.bins.firstWhere((b) => !c.countedBins.contains(b), orElse: () => c.bins.first)}));
    return ScanTone.error;
  }

  void _open(String bin) => context.push('/stock-take/${widget.docEntry}/bin/${Uri.encodeComponent(bin)}');

  Future<void> _complete(InventoryCounting c) async {
    final l = context.l10n;
    final catalog = await ref.read(itemCatalogProvider.future);
    if (!mounted) return;
    final counted = c.lines.where((x) => x.isCounted).toList();
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TransactionReviewPage(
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
              chips: [
                LineChip(icon: Icons.place_outlined, text: line.binCode),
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
        onPost: () => completeCounting(ref, c.docEntry),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final async = ref.watch(countingProvider(widget.docEntry));
    final demo = ref.watch(demoBarcodesProvider);
    final whs = ref.watch(warehouseMapProvider);
    final c = async.value;

    return WorkflowScaffold(
      title: l.moduleStockTake,
      object: SapObject.inventoryCounting,
      subtitle: c == null ? null : Fmt.doc(SapObject.inventoryCounting, c.docNum),
      actions: const [ScanIndicator()],
      body: AsyncValueView(
        value: async,
        onRetry: () => ref.invalidate(countingProvider(widget.docEntry)),
        data: (c) {
          final pendingBins = c.bins.where((b) => !c.countedBins.contains(b)).toList();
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
                    demoBarcodes: [
                      for (final b in pendingBins.take(2)) demo.bin(b),
                      demo.bin('02-B-04-03'),
                      demo.invalid,
                    ],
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
                                  Text(bin, style: context.text.titleMedium?.copyWith(fontFamily: 'monospace')),
                                  Text(l.itemsCount(lines.length), style: context.text.bodySmall),
                                ],
                              ),
                            ),
                            if (variance > 0) ...[
                              StatusBadge(label: l.varianceCount(variance), tone: Tone.warning),
                              const SizedBox(width: 6),
                            ],
                            StatusBadge(
                              label: counted ? l.counted : l.notCounted,
                              tone: counted ? Tone.success : Tone.neutral,
                              dot: true,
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
                  FilledButton.icon(
                    onPressed: c.countedBins.isEmpty ? null : () => _complete(c),
                    icon: const Icon(Icons.task_alt_rounded, size: 20),
                    label: Text(l.completeCounting),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Small expected/counted figure used by the bin count list.
class CountFigure extends StatelessWidget {
  const CountFigure({super.key, required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(value, style: context.text.titleMedium?.copyWith(color: color, fontFeatures: AppTheme.tabular)),
          Text(label, style: context.text.bodySmall?.copyWith(fontSize: 10.5)),
        ],
      );
}

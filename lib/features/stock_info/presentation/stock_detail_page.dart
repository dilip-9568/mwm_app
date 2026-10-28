import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/progress.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/stock.dart';
import '../../../shared/state/data_providers.dart';

enum _LocationSort { bin, quantity, expiry }

/// Stock of one item by warehouse → bin → batch/serial.
class StockDetailPage extends ConsumerStatefulWidget {
  const StockDetailPage({super.key, required this.itemCode});
  final String itemCode;

  @override
  ConsumerState<StockDetailPage> createState() => _StockDetailPageState();
}

class _StockDetailPageState extends ConsumerState<StockDetailPage> {
  _LocationSort _sort = _LocationSort.bin;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final catalog = ref.watch(itemCatalogProvider);
    final item = catalog.value?[widget.itemCode];
    final summary = ref.watch(itemSummaryProvider(widget.itemCode));
    final stock = ref.watch(itemStockProvider(widget.itemCode));
    final whs = ref.watch(warehouseMapProvider);

    return WorkflowScaffold(
      title: widget.itemCode,
      subtitle: item?.description,
      actions: [
        if (item != null)
          IconButton(
            tooltip: l.moduleBarcodeInfo,
            onPressed: () => context.push('/barcode-info?code=${item.gtin}'),
            icon: const Icon(Icons.qr_code_2_rounded),
          ),
      ],
      body: catalog.isLoading
          ? const SkeletonList(count: 4)
          : item == null
              ? EmptyState(icon: Icons.search_off_rounded, title: l.noItemsFound, message: widget.itemCode)
              : RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(itemStockProvider(widget.itemCode));
                    await ref.read(itemSummaryProvider(widget.itemCode).future);
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.xxl),
                    children: [
                      _ItemHeader(item: item),
                      const SizedBox(height: AppSpace.sm),
                      summary.when(
                        data: (s) => _Totals(item: item, onHand: s.onHand, committed: s.committed, byWarehouse: s.byWarehouse, names: {for (final w in whs.values) w.code: w.name}),
                        loading: () => const SkeletonBox(height: 160, radius: AppRadius.lg),
                        error: (_, _) => const ErrorState(),
                      ),
                      SectionHeader(
                        title: l.locations,
                        padding: const EdgeInsets.only(top: AppSpace.lg, bottom: AppSpace.xs),
                        trailing: SegmentedButton<_LocationSort>(
                          showSelectedIcon: false,
                          style: const ButtonStyle(visualDensity: VisualDensity.compact),
                          segments: [
                            ButtonSegment(value: _LocationSort.bin, label: Text(l.sortBin)),
                            ButtonSegment(value: _LocationSort.quantity, label: Text(l.sortQuantity)),
                            if (item.isBatch) ButtonSegment(value: _LocationSort.expiry, label: Text(l.expiry)),
                          ],
                          selected: {_sort},
                          onSelectionChanged: (v) => setState(() => _sort = v.first),
                        ),
                      ),
                      AsyncValueView(
                        value: stock,
                        loading: const SizedBox(height: 240, child: SkeletonList(count: 3, padding: EdgeInsets.zero)),
                        data: (records) => records.isEmpty
                            ? EmptyState(icon: Icons.inventory_2_outlined, title: l.noStock, message: l.noStockHint, compact: true)
                            : _Locations(item: item, records: records, sort: _sort, warehouseNames: {for (final w in whs.values) w.code: w.name}),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _ItemHeader extends StatelessWidget {
  const _ItemHeader({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconTile(icon: Icons.inventory_2_rounded, size: 48),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CodeText(item.code, color: context.palette.accent, style: context.text.titleSmall),
                    Text(item.description, style: context.text.titleMedium),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusBadge(label: item.group, icon: Icons.category_outlined),
              StatusBadge(label: item.management.label(l), tone: item.management == ItemManagement.none ? Tone.neutral : Tone.info),
              StatusBadge(label: item.uom, icon: Icons.straighten_rounded),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          KeyValueRow(label: 'GTIN', value: item.gtin, mono: true),
          KeyValueRow(label: l.reorderLevel, value: '${Fmt.qty(item.reorderLevel)} ${item.uom}'),
          KeyValueRow(label: l.unitPrice, value: Fmt.money(item.unitPrice)),
          if (item.shelfLifeDays != null) KeyValueRow(label: l.shelfLife, value: l.daysCount(item.shelfLifeDays!)),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({
    required this.item,
    required this.onHand,
    required this.committed,
    required this.byWarehouse,
    required this.names,
  });

  final Item item;
  final double onHand;
  final double committed;
  final Map<String, double> byWarehouse;
  final Map<String, String> names;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final available = onHand - committed;
    final low = onHand < item.reorderLevel;
    final entries = byWarehouse.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Metric(value: Fmt.qty(onHand), label: l.onHand, color: low ? p.danger : null)),
              Expanded(child: Metric(value: Fmt.qty(committed), label: l.committed)),
              Expanded(child: Metric(value: Fmt.qty(available), label: l.available, color: available <= 0 ? p.danger : p.success)),
            ],
          ),
          if (low) ...[
            const SizedBox(height: AppSpace.sm),
            InfoBanner(message: l.belowReorder(Fmt.qty(item.reorderLevel)), tone: Tone.danger, icon: Icons.trending_down_rounded),
          ],
          if (entries.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            Text(l.byWarehouse.toUpperCase(), style: context.text.labelSmall),
            const SizedBox(height: AppSpace.xs),
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text('${e.key} · ${names[e.key] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                    ),
                    Expanded(child: ThinProgress(value: onHand == 0 ? 0 : e.value / onHand, height: 8, color: p.accent)),
                    SizedBox(
                      width: 64,
                      child: Text(
                        Fmt.qty(e.value),
                        textAlign: TextAlign.end,
                        style: context.text.titleSmall?.copyWith(fontFeatures: AppTheme.tabular),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Locations extends StatelessWidget {
  const _Locations({required this.item, required this.records, required this.sort, required this.warehouseNames});
  final Item item;
  final List<StockRecord> records;
  final _LocationSort sort;
  final Map<String, String> warehouseNames;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final byWhs = <String, List<StockRecord>>{};
    for (final r in records) {
      byWhs.putIfAbsent(r.warehouseCode, () => []).add(r);
    }
    final whsCodes = byWhs.keys.toList()..sort();
    return Column(
      children: [
        for (final code in whsCodes)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xs),
            child: AppCard(
              padding: EdgeInsets.zero,
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: whsCodes.length <= 2,
                  shape: const Border(),
                  leading: const IconTile(icon: Icons.warehouse_rounded, tone: Tone.info, size: 36),
                  title: Text('$code · ${warehouseNames[code] ?? ''}', style: context.text.titleSmall),
                  subtitle: Text(
                    '${l.binsCount(byWhs[code]!.map((r) => r.binCode).toSet().length)} · ${Fmt.qty(byWhs[code]!.fold<double>(0, (s, r) => s + r.quantity))} ${item.uom}',
                    style: context.text.bodySmall,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(AppSpace.sm, 0, AppSpace.sm, AppSpace.sm),
                  children: [
                    for (final r in _sorted(byWhs[code]!))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                          decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(AppRadius.sm)),
                          child: Row(
                            children: [
                              Icon(Icons.place_outlined, size: 16, color: p.textTertiary),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(r.binCode, style: context.text.titleSmall?.copyWith(fontFamily: 'monospace')),
                                    const SizedBox(height: 2),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: [
                                        if (r.batch != null) LineChip(icon: Icons.layers_rounded, text: r.batch!),
                                        if (r.serial != null) LineChip(icon: Icons.tag_rounded, text: r.serial!),
                                        if (r.expiry != null)
                                          LineChip(
                                            icon: Icons.event_rounded,
                                            text: Fmt.date(r.expiry!),
                                            tone: r.expiry!.isBefore(DateTime.now().add(const Duration(days: 60))) ? Tone.warning : Tone.neutral,
                                          ),
                                        if (r.receivedOn != null)
                                          LineChip(icon: Icons.move_to_inbox_outlined, text: Fmt.shortDate(r.receivedOn!)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                Fmt.qty(r.quantity),
                                style: context.text.titleMedium?.copyWith(fontFeatures: AppTheme.tabular),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  List<StockRecord> _sorted(List<StockRecord> list) {
    final out = [...list];
    out.sort((a, b) => switch (sort) {
          _LocationSort.bin => a.binCode.compareTo(b.binCode),
          _LocationSort.quantity => b.quantity.compareTo(a.quantity),
          _LocationSort.expiry => (a.expiry ?? DateTime(2100)).compareTo(b.expiry ?? DateTime(2100)),
        });
    return out;
  }
}

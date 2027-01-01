import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/modules.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/search_filter.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/item.dart';
import '../../../shared/repositories/inventory_repository.dart';
import '../../../shared/state/data_providers.dart';
import '../application/stock_info_providers.dart';

/// Item search with stock totals, filters and sorting.
class StockListPage extends ConsumerStatefulWidget {
  const StockListPage({super.key});

  @override
  ConsumerState<StockListPage> createState() => _StockListPageState();
}

class _StockListPageState extends ConsumerState<StockListPage> {
  StockQuery _query = const StockQuery();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _search(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = _query.copyWith(text: v));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final results = ref.watch(stockSearchProvider(_query));
    final warehouses = ref.watch(warehousesProvider).value ?? const [];

    return WorkflowScaffold(
      title: l.moduleStockInfo,
      subtitle: l.moduleStockInfoSub,
      actions: [
        PopupMenuButton<String>(
          tooltip: l.warehouse,
          icon: Badge(
            isLabelVisible: _query.warehouse != null,
            backgroundColor: p.accent,
            smallSize: 8,
            child: const Icon(Icons.warehouse_outlined),
          ),
          onSelected: (v) => setState(
            () => _query = v.isEmpty ? _query.copyWith(allWarehouses: true) : _query.copyWith(warehouse: v),
          ),
          itemBuilder: (_) => [
            CheckedPopupMenuItem(value: '', checked: _query.warehouse == null, child: Text(l.allWarehouses)),
            for (final w in warehouses)
              CheckedPopupMenuItem(value: w.code, checked: _query.warehouse == w.code, child: Text('${w.code} · ${w.name}')),
          ],
        ),
        SortMenuButton<StockSort>(
          options: StockSort.values,
          selected: _query.sort,
          onSelected: (s) => setState(() => _query = _query.copyWith(sort: s)),
          label: (s) => switch (s) {
            StockSort.code => l.sortItemCode,
            StockSort.description => l.sortDescription,
            StockSort.quantity => l.sortQuantity,
          },
        ),
      ],
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.sm),
            child: AppSearchField(hint: l.searchItems, onChanged: _search),
          ),
          FilterChipBar<StockFilter>(
            options: StockFilter.values,
            selected: _query.filter,
            onSelected: (f) => setState(() => _query = _query.copyWith(filter: f)),
            label: (f) => switch (f) {
              StockFilter.all => l.filterAll,
              StockFilter.lowStock => l.kpiLowStock,
              StockFilter.batch => l.mgmtBatch,
              StockFilter.serial => l.mgmtSerial,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: results,
              onRetry: () => ref.invalidate(stockSearchProvider(_query)),
              data: (rows) {
                if (rows.isEmpty) {
                  return EmptyState(icon: Icons.search_off_rounded, title: l.noItemsFound, message: l.noResultsHint);
                }
                final low = rows.where((r) => r.isLow).length;
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.xxs),
                      child: Row(
                        children: [
                          Text(l.itemsCount(rows.length), style: context.text.labelMedium),
                          if (_query.warehouse != null) ...[
                            const SizedBox(width: 6),
                            StatusBadge(label: '${l.warehouse} ${_query.warehouse}', tone: Tone.accent),
                          ],
                          const Spacer(),
                          if (low > 0) StatusBadge(label: l.lowStockCount(low), tone: Tone.danger, dot: true),
                        ],
                      ),
                    ),
                    if (rows.length >= searchLimit)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                        child: Text(l.searchLimited(searchLimit), style: context.text.bodySmall),
                      ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.xl),
                        itemCount: rows.length,
                        itemBuilder: (_, i) => Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.xs),
                          child: _StockRow(row: rows[i]),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StockRow extends StatelessWidget {
  const _StockRow({required this.row});
  final ItemStockRow row;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final item = row.item;
    return ItemLineTile(
      code: item.code,
      description: item.description,
      statusColor: row.isLow ? p.danger : null,
      onTap: () => context.push(stockInfoPath(item.code)),
      chips: [
        LineChip(icon: Icons.category_outlined, text: item.group),
        if (item.management != ItemManagement.none)
          LineChip(icon: item.isBatch ? Icons.layers_rounded : Icons.tag_rounded, text: item.isBatch ? l.mgmtBatch : l.mgmtSerial, tone: Tone.info),
        if (row.warehouses.isNotEmpty) LineChip(icon: Icons.warehouse_outlined, text: row.warehouses.join(' · ')),
      ],
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            Fmt.qty(row.onHand),
            style: context.text.titleMedium?.copyWith(
              fontFeatures: AppTheme.tabular,
              color: row.isLow ? p.danger : p.textPrimary,
            ),
          ),
          Text(item.uom, style: context.text.bodySmall?.copyWith(fontSize: 11)),
        ],
      ),
    );
  }
}

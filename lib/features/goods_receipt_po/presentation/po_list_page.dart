import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/widgets/document_card.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/search_filter.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/state/data_providers.dart';
import '../application/grpo_controller.dart';

enum _PoFilter { all, due, partial, whs01, whs02 }

enum _PoSort { due, vendor, number }

/// Purchase orders waiting for receipt.
class PoListPage extends ConsumerStatefulWidget {
  const PoListPage({super.key});

  @override
  ConsumerState<PoListPage> createState() => _PoListPageState();
}

class _PoListPageState extends ConsumerState<PoListPage> {
  String _query = '';
  _PoFilter _filter = _PoFilter.all;
  _PoSort _sort = _PoSort.due;

  List<PurchaseOrder> _apply(List<PurchaseOrder> all) {
    final now = DateTime.now();
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59);
    final q = _query.trim().toLowerCase();
    final list = all.where((po) {
      final keep = switch (_filter) {
        _PoFilter.all => true,
        _PoFilter.due => po.dueDate.isBefore(endOfToday),
        _PoFilter.partial => po.status == PoStatus.partiallyReceived,
        _PoFilter.whs01 => po.warehouseCode == '01',
        _PoFilter.whs02 => po.warehouseCode == '02',
      };
      if (!keep) return false;
      return q.isEmpty ||
          '${po.docNum}'.contains(q) ||
          po.vendor.name.toLowerCase().contains(q) ||
          po.vendor.cardCode.toLowerCase().contains(q) ||
          (po.vendorRef?.toLowerCase().contains(q) ?? false) ||
          po.lines.any((l) => l.itemCode.toLowerCase().contains(q));
    }).toList();
    list.sort((a, b) => switch (_sort) {
          _PoSort.due => a.dueDate.compareTo(b.dueDate),
          _PoSort.vendor => a.vendor.name.compareTo(b.vendor.name),
          _PoSort.number => a.docNum.compareTo(b.docNum),
        });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final orders = ref.watch(openPurchaseOrdersProvider);
    final whs = ref.watch(warehouseMapProvider);

    return WorkflowScaffold(
      title: l.moduleGoodsReceiptPo,
      subtitle: l.selectPurchaseOrder,
      object: SapObject.goodsReceiptPo,
      actions: [
        SortMenuButton<_PoSort>(
          options: _PoSort.values,
          selected: _sort,
          onSelected: (s) => setState(() => _sort = s),
          label: (s) => switch (s) {
            _PoSort.due => l.sortDueDate,
            _PoSort.vendor => l.sortVendor,
            _PoSort.number => l.sortDocNumber,
          },
        ),
      ],
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.sm),
            child: AppSearchField(hint: l.searchPurchaseOrders, onChanged: (v) => setState(() => _query = v)),
          ),
          FilterChipBar<_PoFilter>(
            options: _PoFilter.values,
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
            label: (f) => switch (f) {
              _PoFilter.all => l.filterAll,
              _PoFilter.due => l.filterDue,
              _PoFilter.partial => l.statusPartiallyReceived,
              _PoFilter.whs01 => '${l.warehouse} 01',
              _PoFilter.whs02 => '${l.warehouse} 02',
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: orders,
              onRetry: () => ref.invalidate(openPurchaseOrdersProvider),
              data: (all) {
                final list = _apply(all);
                if (list.isEmpty) {
                  return EmptyState(icon: Icons.inventory_rounded, title: l.noPurchaseOrders, message: l.noResultsHint);
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(openPurchaseOrdersProvider.future),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(AppSpace.md),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                    itemBuilder: (_, i) {
                      final po = list[i];
                      return DocumentCard(
                        object: SapObject.purchaseOrder,
                        docNum: po.docNum,
                        title: po.vendor.name,
                        subtitle: '${po.vendor.cardCode} · ${po.vendor.city}${po.vendorRef == null ? '' : ' · ${po.vendorRef}'}',
                        status: StatusBadge(label: po.status.label(l), tone: po.status.tone, dot: true),
                        flags: [DueBadge(due: po.dueDate)],
                        progress: po.progress,
                        progressLabel: '${Fmt.qty(po.receivedTotal)} / ${Fmt.qty(po.orderedTotal)}',
                        meta: [
                          (Icons.format_list_bulleted_rounded, l.linesCount(po.lines.length)),
                          (Icons.warehouse_outlined, '${po.warehouseCode} · ${whs[po.warehouseCode]?.name ?? ''}'),
                        ],
                        onTap: () => context.push('/goods-receipt-po/${po.docEntry}'),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

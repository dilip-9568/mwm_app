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
import '../../../shared/state/scan_drafts.dart';
import '../../../shared/transaction/doc_draft.dart';
import '../../../shared/widgets/paused_scans.dart';
import '../application/grpo_controller.dart';

enum _PoFilter { all, paused, due, partial }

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

  bool _found(List<String> texts) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || texts.any((t) => t.toLowerCase().contains(q));
  }

  List<PurchaseOrder> _apply(List<PurchaseOrder> all, Map<int, DocDraft<ReceiptRow>> drafts) {
    final now = DateTime.now();
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59);
    final list = all.where((po) {
      final keep = switch (_filter) {
        _PoFilter.all => true,
        _PoFilter.paused => drafts.containsKey(po.docEntry),
        _PoFilter.due => po.dueDate.isBefore(endOfToday),
        _PoFilter.partial => po.status == PoStatus.partiallyReceived,
      };
      return keep &&
          _found(['${po.docNum}', po.vendor.name, po.vendor.cardCode, ?po.vendorRef, for (final l in po.lines) l.itemCode]);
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
    final drafts = ref.watch(receiptDraftsProvider);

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
              _PoFilter.paused => l.statusPaused,
              _PoFilter.due => l.filterDue,
              _PoFilter.partial => l.statusPartiallyReceived,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: orders,
              onRetry: () => ref.invalidate(openPurchaseOrdersProvider),
              data: (all) {
                final list = _apply(all, drafts);
                final open = {for (final po in all) po.docEntry};
                final closed = [
                  if (_filter == _PoFilter.all || _filter == _PoFilter.paused)
                    for (final d in drafts.values)
                      if (!open.contains(d.docEntry) && _found(['${d.docNum}', d.title, ...d.items.values])) d,
                ]..sort((a, b) => a.docNum.compareTo(b.docNum));
                if (list.isEmpty && closed.isEmpty) {
                  return _filter == _PoFilter.paused
                      ? EmptyState(
                          icon: Icons.pause_circle_outline_rounded, title: l.noPausedDocs, message: l.noPausedDocsHint)
                      : EmptyState(icon: Icons.inventory_rounded, title: l.noPurchaseOrders, message: l.noResultsHint);
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(openPurchaseOrdersProvider.future),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(AppSpace.md),
                    itemCount: closed.length + list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                    itemBuilder: (_, i) {
                      if (i < closed.length) {
                        final d = closed[i];
                        return ClosedDraftCard(
                          object: SapObject.purchaseOrder,
                          docNum: d.docNum,
                          title: d.title,
                          changedAt: d.changedAt,
                          scans: scanLines([for (final r in d.rows) (itemCode: d.items[r.lineNum] ?? '', row: r)]),
                          message: l.pausedOrderClosedMessage,
                          openLabel: l.openOrder,
                          onOpen: () => context.push('/goods-receipt-po/${d.docEntry}'),
                          onDelete: () => ref
                              .read(receiptDraftsProvider.notifier)
                              .remove(ref.read(scanDraftOwnerProvider), d.docEntry),
                        );
                      }
                      final po = list[i - closed.length];
                      return DocumentCard(
                        object: SapObject.purchaseOrder,
                        docNum: po.docNum,
                        title: po.vendor.name,
                        subtitle: [po.vendor.cardCode, po.vendor.city, po.vendorRef ?? '']
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                        status: StatusBadge(label: po.status.label(l), tone: po.status.tone, dot: true),
                        flags: [
                          if (drafts[po.docEntry] case final draft?) PausedBadge(draft.rows.length),
                          DueBadge(due: po.dueDate),
                        ],
                        progress: po.progress,
                        progressLabel: '${Fmt.qty(po.receivedTotal)} / ${Fmt.qty(po.orderedTotal)}',
                        meta: [
                          (Icons.format_list_bulleted_rounded, l.linesCount(po.lines.length)),
                          (Icons.warehouse_outlined,
                              po.warehouses.length > 1 ? po.warehouseLabel : '${po.warehouseCode} · ${whs[po.warehouseCode]?.name ?? ''}'),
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

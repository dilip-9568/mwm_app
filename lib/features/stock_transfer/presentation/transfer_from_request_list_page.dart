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
import '../application/transfer_from_request_controller.dart';

enum _Filter { all, due, partial }

/// Open transfer requests that can be fulfilled with a stock transfer.
class TransferFromRequestListPage extends ConsumerStatefulWidget {
  const TransferFromRequestListPage({super.key});

  @override
  ConsumerState<TransferFromRequestListPage> createState() => _TransferFromRequestListPageState();
}

class _TransferFromRequestListPageState extends ConsumerState<TransferFromRequestListPage> {
  String _query = '';
  _Filter _filter = _Filter.all;

  bool _matches(TransferRequest r) {
    final now = DateTime.now();
    final keep = switch (_filter) {
      _Filter.all => true,
      _Filter.due => r.dueDate.isBefore(DateTime(now.year, now.month, now.day, 23, 59)),
      _Filter.partial => r.status == RequestStatus.partiallyTransferred,
    };
    final q = _query.trim().toLowerCase();
    return keep &&
        (q.isEmpty ||
            '${r.docNum}'.contains(q) ||
            r.requester.toLowerCase().contains(q) ||
            r.remarks.toLowerCase().contains(q) ||
            r.lines.any((l) => l.itemCode.toLowerCase().contains(q)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final requests = ref.watch(openTransferRequestsProvider);
    final whs = ref.watch(warehouseMapProvider);
    return WorkflowScaffold(
      title: l.moduleTransferFromRequest,
      subtitle: l.selectTransferRequest,
      object: SapObject.stockTransfer,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.sm),
            child: AppSearchField(hint: l.searchRequests, onChanged: (v) => setState(() => _query = v)),
          ),
          FilterChipBar<_Filter>(
            options: _Filter.values,
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
            label: (f) => switch (f) {
              _Filter.all => l.filterAll,
              _Filter.due => l.filterDue,
              _Filter.partial => l.statusPartiallyTransferred,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: requests,
              onRetry: () => ref.invalidate(openTransferRequestsProvider),
              data: (all) {
                final list = all.where(_matches).toList();
                if (list.isEmpty) {
                  return EmptyState(icon: Icons.move_down_rounded, title: l.noRequests, message: l.noResultsHint);
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(AppSpace.md),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                  itemBuilder: (_, i) {
                    final r = list[i];
                    return DocumentCard(
                      object: SapObject.transferRequest,
                      docNum: r.docNum,
                      title: '${whs[r.fromWarehouse]?.name ?? r.fromWarehouse} → ${whs[r.toWarehouse]?.name ?? r.toWarehouse}',
                      subtitle: '${r.fromWarehouse} → ${r.toWarehouse} · ${r.remarks.isEmpty ? r.requester : r.remarks}',
                      status: StatusBadge(label: r.status.label(l), tone: r.status.tone, dot: true),
                      flags: [DueBadge(due: r.dueDate)],
                      progress: r.progress,
                      progressLabel: '${Fmt.qty(r.transferredTotal)} / ${Fmt.qty(r.quantityTotal)}',
                      meta: [
                        (Icons.format_list_bulleted_rounded, l.linesCount(r.lines.length)),
                        (Icons.person_outline_rounded, r.requester),
                      ],
                      onTap: () => context.push('/transfer-from-request/${r.docEntry}'),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

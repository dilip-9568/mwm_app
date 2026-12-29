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
import '../../../shared/widgets/paused_scans.dart';
import '../application/transfer_from_request_controller.dart';

enum _Filter { all, paused, due, partial }

/// Open transfer requests that can be fulfilled with a stock transfer.
class TransferFromRequestListPage extends ConsumerStatefulWidget {
  const TransferFromRequestListPage({super.key});

  @override
  ConsumerState<TransferFromRequestListPage> createState() => _TransferFromRequestListPageState();
}

class _TransferFromRequestListPageState extends ConsumerState<TransferFromRequestListPage> {
  String _query = '';
  _Filter _filter = _Filter.all;

  bool _found(List<String> texts) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || texts.any((t) => t.toLowerCase().contains(q));
  }

  bool _matches(TransferRequest r, {required bool paused}) {
    final now = DateTime.now();
    final keep = switch (_filter) {
      _Filter.all => true,
      _Filter.paused => paused,
      _Filter.due => r.dueDate.isBefore(DateTime(now.year, now.month, now.day, 23, 59)),
      _Filter.partial => r.status == RequestStatus.partiallyTransferred,
    };
    return keep && _found(['${r.docNum}', r.requester, r.remarks, for (final l in r.lines) l.itemCode]);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final requests = ref.watch(openTransferRequestsProvider);
    final whs = ref.watch(warehouseMapProvider);
    final drafts = ref.watch(transferDraftsProvider);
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
              _Filter.paused => l.statusPaused,
              _Filter.due => l.filterDue,
              _Filter.partial => l.statusPartiallyTransferred,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: requests,
              onRetry: () => ref.invalidate(openTransferRequestsProvider),
              data: (all) {
                final list = [for (final r in all) if (_matches(r, paused: drafts.containsKey(r.docEntry))) r];
                final open = {for (final r in all) r.docEntry};
                final closed = [
                  if (_filter == _Filter.all || _filter == _Filter.paused)
                    for (final d in drafts.values)
                      if (!open.contains(d.docEntry) && _found(['${d.docNum}', d.title, ...d.items.values])) d,
                ]..sort((a, b) => a.docNum.compareTo(b.docNum));
                if (list.isEmpty && closed.isEmpty) {
                  return _filter == _Filter.paused
                      ? EmptyState(
                          icon: Icons.pause_circle_outline_rounded, title: l.noPausedDocs, message: l.noPausedDocsHint)
                      : EmptyState(icon: Icons.move_down_rounded, title: l.noRequests, message: l.noResultsHint);
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(AppSpace.md),
                  itemCount: closed.length + list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                  itemBuilder: (_, i) {
                    if (i < closed.length) {
                      final d = closed[i];
                      return ClosedDraftCard(
                        object: SapObject.transferRequest,
                        docNum: d.docNum,
                        title: d.title,
                        changedAt: d.changedAt,
                        scans: scanLines([for (final r in d.rows) (itemCode: d.items[r.lineNum] ?? '', row: r)]),
                        message: l.pausedRequestClosedMessage,
                        openLabel: l.openRequest,
                        onOpen: () => context.push('/transfer-from-request/${d.docEntry}'),
                        onDelete: () => ref
                            .read(transferDraftsProvider.notifier)
                            .remove(ref.read(scanDraftOwnerProvider), d.docEntry),
                      );
                    }
                    final r = list[i - closed.length];
                    return DocumentCard(
                      object: SapObject.transferRequest,
                      docNum: r.docNum,
                      title: '${whs[r.fromWarehouse]?.name ?? r.fromWarehouse} → ${whs[r.toWarehouse]?.name ?? r.toWarehouse}',
                      subtitle: '${r.fromWarehouse} → ${r.toWarehouse} · ${r.remarks.isEmpty ? r.requester : r.remarks}',
                      status: StatusBadge(label: r.status.label(l), tone: r.status.tone, dot: true),
                      flags: [
                        if (drafts[r.docEntry] case final draft?) PausedBadge(draft.rows.length),
                        DueBadge(due: r.dueDate),
                      ],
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

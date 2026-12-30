import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/modules.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/widgets/document_card.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/progress.dart';
import '../../../core/widgets/search_filter.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../application/transfer_request_providers.dart';

enum _Filter { open, mine, closed, all }

/// Inventory Transfer Requests (OWTQ): browse requests and create new ones.
class TransferRequestListPage extends ConsumerStatefulWidget {
  const TransferRequestListPage({super.key});

  @override
  ConsumerState<TransferRequestListPage> createState() => _TransferRequestListPageState();
}

class _TransferRequestListPageState extends ConsumerState<TransferRequestListPage> {
  _Filter _filter = _Filter.open;
  String _query = '';

  bool _matches(TransferRequest r) {
    final keep = switch (_filter) {
      _Filter.open => r.status != RequestStatus.closed,
      _Filter.mine => r.createdOnDevice,
      _Filter.closed => r.status == RequestStatus.closed,
      _Filter.all => true,
    };
    if (!keep) return false;
    final q = _query.toLowerCase();
    return q.isEmpty ||
        '${r.docNum}'.contains(q) ||
        r.requester.toLowerCase().contains(q) ||
        r.remarks.toLowerCase().contains(q) ||
        r.fromWarehouse.contains(q) ||
        r.toWarehouse.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final requests = ref.watch(transferRequestsProvider);
    final whs = ref.watch(warehouseMapProvider);

    return WorkflowScaffold(
      title: l.moduleTransferRequest,
      subtitle: l.moduleTransferRequestSub,
      object: SapObject.transferRequest,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/transfer-request/new'),
        icon: const Icon(Icons.add_rounded),
        label: Text(l.newTransferRequest),
      ),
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
              _Filter.open => l.filterOpen,
              _Filter.mine => l.filterCreatedHere,
              _Filter.closed => l.filterClosed,
              _Filter.all => l.filterAll,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: requests,
              onRetry: () => ref.invalidate(transferRequestsProvider),
              data: (all) {
                final list = all.where(_matches).toList();
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.pending_actions_rounded,
                    title: l.noRequests,
                    message: l.noRequestsHint,
                    action: FilledButton.icon(
                      onPressed: () => context.push('/transfer-request/new'),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(l.newTransferRequest),
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(transferRequestsProvider.future),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 96),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                    itemBuilder: (_, i) {
                      final r = list[i];
                      return DocumentCard(
                        object: SapObject.transferRequest,
                        docNum: r.docNum,
                        title: '${r.fromWarehouse} ${whs[r.fromWarehouse]?.name ?? ''} → ${r.toWarehouse} ${whs[r.toWarehouse]?.name ?? ''}',
                        subtitle: r.remarks.isEmpty ? r.requester : '${r.remarks} · ${r.requester}',
                        status: StatusBadge(label: r.status.label(l), tone: r.status.tone, dot: true),
                        flags: [if (r.createdOnDevice) StatusBadge(label: l.createdHere, tone: Tone.info)],
                        progress: r.progress,
                        meta: [
                          (Icons.format_list_bulleted_rounded, l.linesCount(r.lines.length)),
                          (Icons.event_rounded, Fmt.due(r.dueDate, l)),
                        ],
                        onTap: () => _showDetails(r),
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

  void _showDetails(TransferRequest r) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _RequestDetailsSheet(request: r),
    );
  }
}

class _RequestDetailsSheet extends ConsumerWidget {
  const _RequestDetailsSheet({required this.request});
  final TransferRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final r = request;
    final catalog = ref.watch(itemsProvider(ItemCodes(r.lines.map((x) => x.itemCode)))).value ?? const {};
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.xl),
        children: [
          Row(
            children: [
              Expanded(child: Text(Fmt.doc(SapObject.transferRequest, r.docNum), style: context.text.titleLarge?.copyWith(fontFamily: 'monospace'))),
              StatusBadge(label: r.status.label(l), tone: r.status.tone, dot: true),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          AppCard(
            child: Column(
              children: [
                KeyValueRow(label: l.from, value: r.fromWarehouse),
                KeyValueRow(label: l.to, value: r.toWarehouse),
                KeyValueRow(label: l.requester, value: r.requester),
                KeyValueRow(label: l.documentDate, value: Fmt.date(r.docDate)),
                KeyValueRow(label: l.dueDate, value: Fmt.date(r.dueDate)),
                if (r.remarks.isNotEmpty) KeyValueRow(label: l.remarks, value: r.remarks),
              ],
            ),
          ),
          SectionHeader(title: l.lines, count: r.lines.length, padding: const EdgeInsets.only(top: AppSpace.lg, bottom: AppSpace.xs)),
          for (final line in r.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs),
              child: ItemLineTile(
                code: line.itemCode,
                description: catalog[line.itemCode]?.description ?? '',
                statusColor: line.openQty <= 0 ? context.palette.success : null,
                trailing: QtyProgressText(
                  done: Fmt.qty(line.transferredQty),
                  total: Fmt.qty(line.quantity),
                  uom: catalog[line.itemCode]?.uom ?? '',
                ),
                footer: ThinProgress(value: line.quantity == 0 ? 0 : line.transferredQty / line.quantity, height: 4),
              ),
            ),
          const SizedBox(height: AppSpace.md),
          // Leads to a Stock Transfer: not for a user who may not post one.
          if (r.status != RequestStatus.closed && AppModule.transferFromRequest.allowed(ref.watch(sessionProvider)))
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                context.push('/transfer-from-request/${r.docEntry}');
              },
              icon: const Icon(Icons.move_down_rounded),
              label: Text(l.transferNow),
            ),
          Text(
            l.totalUnits(Fmt.qty(r.quantityTotal)),
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(fontFeatures: AppTheme.tabular),
          ),
        ],
      ),
    );
  }
}

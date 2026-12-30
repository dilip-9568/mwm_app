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

enum _Filter { all, paused, picked, partial }

/// Pick lists with goods picked for a transfer request, ready for their stock
/// transfer.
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

  bool _matches(PickList p, {required bool paused}) =>
      switch (_filter) {
        _Filter.all => true,
        _Filter.paused => paused,
        _Filter.picked => p.status == PickStatus.picked,
        _Filter.partial => p.status == PickStatus.partiallyPicked,
      } &&
      _found(['${p.absEntry}', for (final n in p.requestNums) '$n', p.title, for (final l in p.lines) l.itemCode]);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lists = ref.watch(pickedTransfersProvider);
    final whs = ref.watch(warehouseMapProvider);
    final drafts = ref.watch(transferDraftsProvider);
    String name(String code) => whs[code]?.name ?? code;
    return WorkflowScaffold(
      title: l.moduleTransferFromRequest,
      subtitle: l.selectPickList,
      object: SapObject.stockTransfer,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.sm),
            child: AppSearchField(hint: l.searchPickedTransfers, onChanged: (v) => setState(() => _query = v)),
          ),
          FilterChipBar<_Filter>(
            options: _Filter.values,
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
            label: (f) => switch (f) {
              _Filter.all => l.filterAll,
              _Filter.paused => l.statusPaused,
              _Filter.picked => l.statusPicked,
              _Filter.partial => l.statusPartiallyPicked,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: lists,
              onRetry: () => ref.invalidate(pickedTransfersProvider),
              data: (all) {
                final list = [for (final p in all) if (_matches(p, paused: drafts.containsKey(p.absEntry))) p];
                final open = {for (final p in all) p.absEntry};
                final closed = [
                  if (_filter == _Filter.all || _filter == _Filter.paused)
                    for (final d in drafts.values)
                      if (!open.contains(d.docEntry) && _found(['${d.docNum}', d.title, ...d.items.values])) d,
                ]..sort((a, b) => a.docNum.compareTo(b.docNum));
                if (list.isEmpty && closed.isEmpty) {
                  return _filter == _Filter.paused
                      ? EmptyState(
                          icon: Icons.pause_circle_outline_rounded, title: l.noPausedDocs, message: l.noPausedDocsHint)
                      : EmptyState(icon: Icons.move_down_rounded, title: l.noPickedTransfers, message: l.noPickedTransfersHint);
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(AppSpace.md),
                  itemCount: closed.length + list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                  itemBuilder: (_, i) {
                    if (i < closed.length) {
                      final d = closed[i];
                      return ClosedDraftCard(
                        object: SapObject.pickList,
                        docNum: d.docNum,
                        title: d.title,
                        changedAt: d.changedAt,
                        scans: scanLines([for (final r in d.rows) (itemCode: d.items[r.lineNum] ?? '', row: r)]),
                        message: l.pausedTransferClosedMessage,
                        openLabel: l.openPickList,
                        onOpen: () => context.push('/transfer-from-request/${d.docEntry}'),
                        onDelete: () => ref
                            .read(transferDraftsProvider.notifier)
                            .remove(ref.read(scanDraftOwnerProvider), d.docEntry),
                      );
                    }
                    final p = list[i - closed.length];
                    return DocumentCard(
                      object: SapObject.pickList,
                      docNum: p.absEntry,
                      title: '${p.warehouses.map(name).join(', ')} → ${p.toWarehouses.map(name).join(', ')}',
                      subtitle: '${p.requestsRef(l)} · ${p.title}',
                      status: StatusBadge(label: p.status.label(l), tone: p.status.tone, dot: true),
                      flags: [if (drafts[p.absEntry] case final draft?) PausedBadge(draft.rows.length)],
                      progress: p.progress,
                      progressLabel: '${Fmt.qty(p.pickedTotal)} / ${Fmt.qty(p.requiredTotal)}',
                      meta: [
                        (Icons.format_list_bulleted_rounded, l.linesCount(p.lines.length)),
                        (Icons.event_rounded, Fmt.date(p.pickDate)),
                      ],
                      onTap: () => context.push('/transfer-from-request/${p.absEntry}'),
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

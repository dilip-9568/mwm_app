import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/widgets/document_card.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/search_filter.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/documents.dart';
import '../application/picking_controller.dart';

enum _PickFilter { all, high, partial, whs01, whs02 }

class PickListPage extends ConsumerStatefulWidget {
  const PickListPage({super.key});

  @override
  ConsumerState<PickListPage> createState() => _PickListPageState();
}

class _PickListPageState extends ConsumerState<PickListPage> {
  String _query = '';
  _PickFilter _filter = _PickFilter.all;

  bool _matches(PickList p) {
    final keep = switch (_filter) {
      _PickFilter.all => true,
      _PickFilter.high => p.priority == Priority.high,
      _PickFilter.partial => p.status == PickStatus.partiallyPicked,
      _PickFilter.whs01 => p.warehouseCode == '01',
      _PickFilter.whs02 => p.warehouseCode == '02',
    };
    final q = _query.trim().toLowerCase();
    return keep &&
        (q.isEmpty ||
            '${p.absEntry}'.contains(q) ||
            '${p.salesOrderNum}'.contains(q) ||
            p.customer.name.toLowerCase().contains(q) ||
            p.lines.any((l) => l.itemCode.toLowerCase().contains(q)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lists = ref.watch(openPickListsProvider);
    return WorkflowScaffold(
      title: l.modulePicking,
      subtitle: l.selectPickList,
      object: SapObject.pickList,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.sm),
            child: AppSearchField(hint: l.searchPickLists, onChanged: (v) => setState(() => _query = v)),
          ),
          FilterChipBar<_PickFilter>(
            options: _PickFilter.values,
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
            label: (f) => switch (f) {
              _PickFilter.all => l.filterAll,
              _PickFilter.high => l.priorityHigh,
              _PickFilter.partial => l.statusPartiallyPicked,
              _PickFilter.whs01 => '${l.warehouse} 01',
              _PickFilter.whs02 => '${l.warehouse} 02',
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: lists,
              onRetry: () => ref.invalidate(openPickListsProvider),
              data: (all) {
                final list = all.where(_matches).toList();
                if (list.isEmpty) {
                  return EmptyState(icon: Icons.playlist_add_check_rounded, title: l.noPickLists, message: l.noPickListsHint);
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(openPickListsProvider.future),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(AppSpace.md),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                    itemBuilder: (_, i) {
                      final p = list[i];
                      return DocumentCard(
                        object: SapObject.pickList,
                        docNum: p.absEntry,
                        title: p.customer.name,
                        subtitle: '${l.salesOrderRef(p.salesOrderNum)} · ${p.shipTo}',
                        status: StatusBadge(label: p.status.label(l), tone: p.status.tone, dot: true),
                        flags: [if (p.priority != Priority.normal) StatusBadge(label: p.priority.label(l), tone: p.priority.tone)],
                        progress: p.progress,
                        progressLabel: l.linesDone(p.completedLines, p.lines.length),
                        meta: [
                          (Icons.format_list_bulleted_rounded, l.linesCount(p.lines.length)),
                          (Icons.warehouse_outlined, p.warehouseCode),
                        ],
                        onTap: () => context.push('/picking/${p.absEntry}'),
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

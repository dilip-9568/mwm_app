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
import '../application/stock_take_controller.dart';

enum _Filter { active, completed, all }

/// Inventory counting documents (OINC).
class CountingListPage extends ConsumerStatefulWidget {
  const CountingListPage({super.key});

  @override
  ConsumerState<CountingListPage> createState() => _CountingListPageState();
}

class _CountingListPageState extends ConsumerState<CountingListPage> {
  _Filter _filter = _Filter.active;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final countings = ref.watch(countingsProvider);
    final whs = ref.watch(warehouseMapProvider);
    return WorkflowScaffold(
      title: l.moduleStockTake,
      subtitle: l.selectCounting,
      object: SapObject.inventoryCounting,
      body: Column(
        children: [
          const SizedBox(height: AppSpace.xs),
          FilterChipBar<_Filter>(
            options: _Filter.values,
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
            label: (f) => switch (f) {
              _Filter.active => l.filterOpen,
              _Filter.completed => l.statusCompleted,
              _Filter.all => l.filterAll,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: countings,
              onRetry: () => ref.invalidate(countingsProvider),
              data: (all) {
                final list = all
                    .where((c) => switch (_filter) {
                          _Filter.active => !c.completed,
                          _Filter.completed => c.completed,
                          _Filter.all => true,
                        })
                    .toList();
                if (list.isEmpty) {
                  return EmptyState(icon: Icons.fact_check_outlined, title: l.noCountings, message: l.noResultsHint);
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(AppSpace.md),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    return DocumentCard(
                      object: SapObject.inventoryCounting,
                      docNum: c.docNum,
                      title: c.title,
                      subtitle: '${c.warehouseCode} · ${whs[c.warehouseCode]?.name ?? ''}',
                      status: StatusBadge(label: c.status.label(l), tone: c.status.tone, dot: true),
                      progress: c.progress,
                      progressLabel: l.binsCounted(c.countedBins.length, c.bins.length),
                      meta: [
                        (Icons.grid_view_rounded, l.binsCount(c.bins.length)),
                        (Icons.format_list_bulleted_rounded, l.itemsCount(c.lines.length)),
                        (Icons.event_rounded, Fmt.date(c.countDate)),
                      ],
                      onTap: () => context.push('/stock-take/${c.docEntry}'),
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

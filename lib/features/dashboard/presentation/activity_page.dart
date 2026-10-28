import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/search_filter.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/documents.dart';
import '../application/dashboard_providers.dart';
import 'widgets/activity_widgets.dart';

enum _ActivityFilter { all, goodsIn, goodsOut, movement, counting }

class ActivityPage extends ConsumerStatefulWidget {
  const ActivityPage({super.key});

  @override
  ConsumerState<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends ConsumerState<ActivityPage> {
  _ActivityFilter _filter = _ActivityFilter.all;

  bool _matches(ActivityEntry e) => switch (_filter) {
        _ActivityFilter.all => true,
        _ActivityFilter.goodsIn => e.object == SapObject.goodsReceipt || e.object == SapObject.goodsReceiptPo,
        _ActivityFilter.goodsOut =>
          e.object == SapObject.goodsIssue || e.object == SapObject.delivery || e.object == SapObject.pickList,
        _ActivityFilter.movement => e.object == SapObject.stockTransfer || e.object == SapObject.transferRequest,
        _ActivityFilter.counting => e.object == SapObject.inventoryCounting,
      };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final activity = ref.watch(recentActivityProvider);
    return WorkflowScaffold(
      title: l.activityTitle,
      subtitle: l.activitySubtitle,
      body: Column(
        children: [
          const SizedBox(height: AppSpace.xs),
          FilterChipBar<_ActivityFilter>(
            options: _ActivityFilter.values,
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
            label: (f) => switch (f) {
              _ActivityFilter.all => l.filterAll,
              _ActivityFilter.goodsIn => l.sectionGoodsIn,
              _ActivityFilter.goodsOut => l.sectionGoodsOut,
              _ActivityFilter.movement => l.sectionStockMovement,
              _ActivityFilter.counting => l.moduleStockTake,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: activity,
              onRetry: () => ref.invalidate(recentActivityProvider),
              data: (all) {
                final list = all.where(_matches).toList();
                if (list.isEmpty) {
                  return EmptyState(icon: Icons.history_rounded, title: l.noActivity, message: l.noActivityHint);
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(AppSpace.md),
                  itemCount: list.length,
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.xs),
                    child: AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                      child: ActivityRow(entry: list[i]),
                    ),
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

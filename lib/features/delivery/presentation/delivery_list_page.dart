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
import '../application/delivery_controller.dart';

enum _DeliveryFilter { all, picked, partial, invoice }

/// Pick lists that are (partially) picked and ready to be delivered.
class DeliveryListPage extends ConsumerStatefulWidget {
  const DeliveryListPage({super.key});

  @override
  ConsumerState<DeliveryListPage> createState() => _DeliveryListPageState();
}

class _DeliveryListPageState extends ConsumerState<DeliveryListPage> {
  String _query = '';
  _DeliveryFilter _filter = _DeliveryFilter.all;

  bool _matches(PickList p) {
    final keep = switch (_filter) {
      _DeliveryFilter.all => true,
      _DeliveryFilter.picked => p.status == PickStatus.picked,
      _DeliveryFilter.partial => p.status == PickStatus.partiallyPicked,
      _DeliveryFilter.invoice => p.reserveInvoiceNum != null,
    };
    final q = _query.trim().toLowerCase();
    return keep &&
        (q.isEmpty ||
            p.customer.name.toLowerCase().contains(q) ||
            '${p.salesOrderNum}'.contains(q) ||
            '${p.absEntry}'.contains(q) ||
            '${p.reserveInvoiceNum ?? ''}'.contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lists = ref.watch(deliverablePickListsProvider);
    return WorkflowScaffold(
      title: l.moduleDelivery,
      subtitle: l.moduleDeliverySub,
      object: SapObject.delivery,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.sm),
            child: AppSearchField(hint: l.searchDeliveries, onChanged: (v) => setState(() => _query = v)),
          ),
          FilterChipBar<_DeliveryFilter>(
            options: _DeliveryFilter.values,
            selected: _filter,
            onSelected: (f) => setState(() => _filter = f),
            label: (f) => switch (f) {
              _DeliveryFilter.all => l.filterAll,
              _DeliveryFilter.picked => l.statusPicked,
              _DeliveryFilter.partial => l.statusPartiallyPicked,
              _DeliveryFilter.invoice => l.docReserveInvoice,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: lists,
              onRetry: () => ref.invalidate(deliverablePickListsProvider),
              data: (all) {
                final list = all.where(_matches).toList();
                if (list.isEmpty) {
                  return EmptyState(icon: Icons.local_shipping_outlined, title: l.noDeliveries, message: l.noDeliveriesHint);
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(AppSpace.md),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                  itemBuilder: (_, i) {
                    final p = list[i];
                    return DocumentCard(
                      object: SapObject.pickList,
                      docNum: p.absEntry,
                      title: p.customer.name,
                      subtitle: p.shipTo,
                      status: StatusBadge(label: p.status.label(l), tone: p.status.tone, dot: true),
                      flags: [
                        if (p.reserveInvoiceNum != null)
                          StatusBadge(label: Fmt.doc(SapObject.reserveInvoice, p.reserveInvoiceNum!), tone: Tone.info),
                      ],
                      progress: p.progress,
                      progressLabel: '${Fmt.qty(p.pickedTotal)} / ${Fmt.qty(p.requiredTotal)}',
                      meta: [
                        (Icons.receipt_long_outlined, Fmt.doc(SapObject.salesOrder, p.salesOrderNum)),
                        (Icons.format_list_bulleted_rounded, l.linesCount(p.lines.length)),
                      ],
                      onTap: () => context.push('/delivery/${p.absEntry}'),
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

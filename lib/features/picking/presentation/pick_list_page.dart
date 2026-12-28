import 'dart:async';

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
import '../application/pick_drafts.dart';
import '../application/picking_controller.dart';
import 'scans_dialog.dart';

enum _PickFilter { all, paused, high, partial }

class PickListPage extends ConsumerStatefulWidget {
  const PickListPage({super.key});

  @override
  ConsumerState<PickListPage> createState() => _PickListPageState();
}

class _PickListPageState extends ConsumerState<PickListPage> {
  String _query = '';
  _PickFilter _filter = _PickFilter.all;

  bool _matches(PickList p, {required bool paused}) =>
      switch (_filter) {
        _PickFilter.all => true,
        _PickFilter.paused => paused,
        _PickFilter.high => p.priority == Priority.high,
        _PickFilter.partial => p.status == PickStatus.partiallyPicked,
      } &&
      _found(['${p.absEntry}', '${p.salesOrderNum}', p.customer.name, for (final l in p.lines) l.itemCode]);

  bool _found(List<String> texts) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || texts.any((t) => t.toLowerCase().contains(q));
  }

  /// A paused list SAP does not offer for picking any more.
  Future<void> _openClosed(PickDraft draft) async {
    final l = context.l10n;
    final open = await showScansDialog(
      context,
      title: Fmt.doc(SapObject.pickList, draft.absEntry),
      message: l.pausedClosedMessage,
      scans: [for (final p in draft.scans) (itemCode: draft.items[p.lineNum] ?? '', pick: p)],
      confirmLabel: l.openPickList,
      otherLabel: l.deleteScans,
    );
    if (open == null || !mounted) return;
    if (open) return unawaited(context.push('/picking/${draft.absEntry}'));
    await ref.read(pickDraftsProvider.notifier).remove(ref.read(pickDraftOwnerProvider), draft.absEntry);
  }

  Widget _pausedBadge(PickDraft draft) => StatusBadge(
      label: context.l10n.pausedScans(draft.scans.length), tone: Tone.accent, icon: Icons.pause_circle_outline_rounded);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lists = ref.watch(openPickListsProvider);
    final drafts = ref.watch(pickDraftsProvider);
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
              _PickFilter.paused => l.statusPaused,
              _PickFilter.high => l.priorityHigh,
              _PickFilter.partial => l.statusPartiallyPicked,
            },
          ),
          Expanded(
            child: AsyncValueView(
              value: lists,
              onRetry: () => ref.invalidate(openPickListsProvider),
              data: (all) {
                final list = [for (final p in all) if (_matches(p, paused: drafts.containsKey(p.absEntry))) p];
                final open = {for (final p in all) p.absEntry};
                final closed = [
                  if (_filter == _PickFilter.all || _filter == _PickFilter.paused)
                    for (final d in drafts.values)
                      if (!open.contains(d.absEntry) && _found(['${d.absEntry}', d.customer, ...d.items.values])) d,
                ]..sort((a, b) => a.absEntry.compareTo(b.absEntry));
                if (list.isEmpty && closed.isEmpty) {
                  return _filter == _PickFilter.paused
                      ? EmptyState(
                          icon: Icons.pause_circle_outline_rounded, title: l.noPausedLists, message: l.noPausedListsHint)
                      : EmptyState(
                          icon: Icons.playlist_add_check_rounded, title: l.noPickLists, message: l.noPickListsHint);
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(openPickListsProvider.future),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(AppSpace.md),
                    itemCount: closed.length + list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
                    itemBuilder: (_, i) {
                      if (i < closed.length) {
                        final d = closed[i];
                        return DocumentCard(
                          object: SapObject.pickList,
                          docNum: d.absEntry,
                          title: d.customer,
                          status: StatusBadge(label: l.statusNotOpenInSap, tone: Tone.warning),
                          flags: [_pausedBadge(d)],
                          meta: [(Icons.schedule_rounded, Fmt.dateTime(d.changedAt))],
                          onTap: () => _openClosed(d),
                        );
                      }
                      final p = list[i - closed.length];
                      return DocumentCard(
                        object: SapObject.pickList,
                        docNum: p.absEntry,
                        title: p.customer.name,
                        subtitle: '${l.salesOrderRef(p.salesOrderNum)} · ${p.shipTo}',
                        status: StatusBadge(label: p.status.label(l), tone: p.status.tone, dot: true),
                        flags: [
                          if (drafts[p.absEntry] case final draft?) _pausedBadge(draft),
                          if (p.overPicked)
                            StatusBadge(label: l.overPickedTitle, tone: Tone.danger, icon: Icons.warning_amber_rounded),
                          if (p.priority != Priority.normal) StatusBadge(label: p.priority.label(l), tone: p.priority.tone),
                        ],
                        progress: p.progress,
                        progressLabel: l.linesDone(p.completedLines, p.lines.length),
                        meta: [
                          (Icons.format_list_bulleted_rounded, l.linesCount(p.lines.length)),
                          (Icons.warehouse_outlined, p.warehouseLabel),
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

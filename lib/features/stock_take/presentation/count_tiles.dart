import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/location.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/item.dart';
import '../application/stock_take_controller.dart';

/// A low card, so that many fit on a handheld: item number and what is to be
/// noted, with the quantity beside them.
class CompactCountTile extends StatelessWidget {
  const CompactCountTile({
    super.key,
    required this.code,
    required this.details,
    required this.quantity,
    this.selected = false,
    this.statusColor,
    this.onTap,
  });

  final String code;

  /// Side by side; below each other only where they do not fit.
  final List<Widget> details;
  final Widget quantity;
  final bool selected;
  final Color? statusColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      radius: AppRadius.md,
      padding: EdgeInsets.zero,
      selected: selected,
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: statusColor ?? Colors.transparent,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(AppRadius.md)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            code,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(fontFamily: 'monospace', color: p.accent),
                          ),
                          const SizedBox(height: 3),
                          Wrap(spacing: 4, runSpacing: 4, children: details),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    quantity,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A line of the counting document, as the cards of the other scan pages, with
/// what SAP expects beside what is counted.
class CountLineTile extends StatelessWidget {
  const CountLineTile({super.key, required this.state, required this.line, required this.onTap});
  final BinCountState state;
  final CountLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final counted = state.countedOf(line.lineNum);
    final variance = counted == null ? 0.0 : counted - line.expectedQty;
    return ItemLineTile(
      code: line.itemCode,
      description: state.items[line.itemCode]?.description ?? '',
      selected: state.selected == line.lineNum && state.selectedRow == null,
      statusColor:
          counted == null ? p.borderStrong : (line.unexpected || variance != 0 ? p.warning : p.success),
      onTap: onTap,
      footer: LineLocations(usesFrom: true, from: line.binCode, missing: l.lineScanBin),
      chips: [
        if (line.unexpected) LineChip(icon: Icons.new_releases_outlined, text: l.unexpected, tone: Tone.warning),
        if (counted == null) LineChip(icon: Icons.radio_button_unchecked_rounded, text: l.notCounted),
        if (variance != 0 && !state.blind)
          LineChip(
            icon: Icons.difference_rounded,
            text: '${variance > 0 ? '+' : ''}${Fmt.qty(variance)}',
            tone: variance > 0 ? Tone.info : Tone.danger,
          ),
      ],
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!state.blind && !line.unexpected) ...[
            CountFigure(label: l.expected, value: Fmt.qty(line.expectedQty)),
            const SizedBox(width: AppSpace.sm),
          ],
          CountFigure(
            label: l.counted,
            value: counted == null ? '–' : Fmt.qty(counted),
            color: counted == null ? p.textTertiary : p.accent,
          ),
        ],
      ),
    );
  }
}

/// Small expected/counted figure used by the bin count list.
class CountFigure extends StatelessWidget {
  const CountFigure({super.key, required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(value, style: context.text.titleMedium?.copyWith(color: color, fontFeatures: AppTheme.tabular)),
          Text(label, style: context.text.bodySmall?.copyWith(fontSize: 10.5)),
        ],
      );
}

/// "60 Kg (3)": the total of one item and batch, from three containers.
String groupQuantity(CountGroup g, Item? item) => '${Fmt.qty(g.quantity)} ${_unitAndContainers(g, item)}'.trim();

String _unitAndContainers(CountGroup g, Item? item) => [
      if ((item?.uom ?? '').isNotEmpty) item!.uom,
      if (g.containers case final n?) '($n)',
    ].join(' ');

/// Everything counted of one item and batch (or one serial).
class CountGroupTile extends StatelessWidget {
  const CountGroupTile({
    super.key,
    required this.group,
    required this.item,
    required this.selected,
    required this.onTap,
    required this.onMore,
    required this.onLess,
    required this.onRemove,
    required this.confirmRemove,
  });

  final CountGroup group;
  final Item? item;
  final bool selected;
  final VoidCallback onTap;

  /// One container more or less.
  final VoidCallback onMore;
  final VoidCallback onLess;
  final VoidCallback onRemove;

  /// Asked before a swipe removes more than one scan.
  final Future<bool> Function() confirmRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    // A scan always names its batch or serial; only a count SAP holds
    // without them has none.
    final missingBatch = (item?.isBatch ?? false) && group.batch == null;
    final missingSerial = (item?.isSerial ?? false) && group.serial == null;
    return SwipeToRemove(
      id: 'group-${group.id}-${group.rows.last.id}',
      onRemove: onRemove,
      confirm: group.rows.length > 1 ? confirmRemove : null,
      child: CompactCountTile(
        code: group.itemCode,
        selected: selected,
        statusColor: missingBatch || missingSerial ? p.danger : p.success,
        onTap: onTap,
        details: [
          if (missingBatch)
            LineChip(icon: Icons.layers_rounded, text: l.batchMissing, tone: Tone.danger)
          else if (missingSerial)
            LineChip(icon: Icons.tag_rounded, text: l.serialMissing, tone: Tone.danger)
          else if (group.batch != null)
            LineChip(icon: Icons.layers_rounded, text: group.batch!)
          else if (group.serial != null)
            LineChip(icon: Icons.tag_rounded, text: group.serial!)
          else
            Text(
              item?.description ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall,
            ),
          if (group.expiry != null) LineChip(icon: Icons.event_rounded, text: Fmt.shortDate(group.expiry!)),
        ],
        // "60" between − and +, "Kg (3)" below.
        quantity: RowQuantity(
          value: group.quantity,
          step: group.step,
          uom: _unitAndContainers(group, item),
          fixed: group.serial != null,
          onChanged: (q) => q > group.quantity ? onMore() : onLess(),
          onTapValue: onTap,
        ),
      ),
    );
  }
}

/// The single scans behind one card. Each is changed or removed on its own.
class CountScansSheet extends ConsumerWidget {
  const CountScansSheet({super.key, required this.arg, required this.groupId, required this.onEdit});
  final (int, String) arg;
  final String groupId;
  final void Function(CountRow row) onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final s = ref.watch(binCountProvider(arg)).value;
    final group = s?.groups.where((g) => g.id == groupId).firstOrNull;
    if (s == null || group == null) return const SizedBox.shrink();
    final item = s.items[group.itemCode];
    final ctrl = ref.read(binCountProvider(arg).notifier);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.md, AppSpace.md, AppSpace.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(group.itemCode, style: context.text.titleMedium),
                Text(
                  [?group.batch, groupQuantity(group, item)].join(' · '),
                  style: context.text.bodyMedium,
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.xs, AppSpace.md),
              itemCount: group.rows.length,
              itemBuilder: (_, i) {
                final row = group.rows[i];
                return Padding(
                  key: ValueKey('row-${row.id}'),
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          switch (row.source) {
                            CountSource.saved => l.savedEarlier,
                            CountSource.typed => l.typedCount,
                            CountSource.scanned => '${i + 1}',
                          },
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyMedium,
                        ),
                      ),
                      RowQuantity(
                        value: row.quantity,
                        step: row.step,
                        uom: item?.uom ?? '',
                        fixed: row.serial != null,
                        onChanged: (q) => ctrl.setRowQty(row.id, q),
                        onTapValue: () => onEdit(row),
                      ),
                      IconButton(
                        tooltip: l.remove,
                        icon: Icon(Icons.delete_outline_rounded, color: context.palette.danger),
                        onPressed: () {
                          // The last one takes its card, and this sheet, along.
                          if (group.rows.length == 1) Navigator.pop(context);
                          ctrl.removeRow(row.id);
                        },
                      ),
                    ],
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

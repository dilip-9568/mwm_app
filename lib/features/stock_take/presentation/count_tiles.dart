import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/item.dart';
import '../application/stock_take_controller.dart';

/// A card of exactly two rows, so that many fit on a handheld: item number and
/// quantity, then batch or description and what is to be noted.
class CompactCountTile extends StatelessWidget {
  const CompactCountTile({
    super.key,
    required this.code,
    required this.quantity,
    required this.second,
    this.badge,
    this.selected = false,
    this.statusColor,
    this.onTap,
  });

  final String code;
  final Widget quantity;
  final Widget second;
  final Widget? badge;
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
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            code,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(fontFamily: 'monospace', color: p.accent),
                          ),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        // A long quantity shrinks; it is never cut off.
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: FittedBox(fit: BoxFit.scaleDown, child: quantity),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(child: Align(alignment: Alignment.centerLeft, child: second)),
                        if (badge != null) ...[const SizedBox(width: AppSpace.xs), badge!],
                      ],
                    ),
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

/// A line of the counting document: counted of expected.
class CountLineTile extends StatelessWidget {
  const CountLineTile({super.key, required this.state, required this.line, required this.onTap});
  final BinCountState state;
  final CountLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final item = state.items[line.itemCode];
    final counted = state.countedOf(line.lineNum);
    final variance = counted == null ? 0.0 : counted - line.expectedQty;
    final figures = context.text.titleMedium?.copyWith(fontFeatures: AppTheme.tabular);
    return CompactCountTile(
      code: line.itemCode,
      selected: state.selected == line.lineNum && state.selectedRow == null,
      statusColor:
          counted == null ? p.borderStrong : (line.unexpected || variance != 0 ? p.warning : p.success),
      onTap: onTap,
      quantity: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: counted == null ? '–' : Fmt.qty(counted),
              style: TextStyle(color: counted == null ? p.textTertiary : p.accent),
            ),
            if (!state.blind && !line.unexpected)
              TextSpan(text: ' / ${Fmt.qty(line.expectedQty)}', style: TextStyle(color: p.textSecondary)),
            TextSpan(text: ' ${item?.uom ?? ''}', style: context.text.bodySmall),
          ],
        ),
        maxLines: 1,
        style: figures,
      ),
      second: Text(
        item?.description ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.text.bodySmall,
      ),
      badge: line.unexpected
          ? StatusBadge(label: l.unexpected, tone: Tone.warning)
          : counted == null
              ? StatusBadge(label: l.notCounted)
              : variance != 0 && !state.blind
                  ? StatusBadge(
                      label: '${variance > 0 ? '+' : ''}${Fmt.qty(variance)}',
                      tone: variance > 0 ? Tone.info : Tone.danger,
                    )
                  : null,
    );
  }
}

/// "60 Kg (3)": the total of one item and batch, from three containers.
String groupQuantity(CountGroup g, Item? item) => [
      Fmt.qty(g.quantity),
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
    required this.onRemove,
    required this.confirmRemove,
  });

  final CountGroup group;
  final Item? item;
  final bool selected;
  final VoidCallback onTap;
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
        quantity: Text(
          groupQuantity(group, item),
          maxLines: 1,
          style: context.text.titleMedium?.copyWith(fontFeatures: AppTheme.tabular),
        ),
        second: missingBatch
            ? LineChip(icon: Icons.layers_rounded, text: l.batchMissing, tone: Tone.danger)
            : missingSerial
                ? LineChip(icon: Icons.tag_rounded, text: l.serialMissing, tone: Tone.danger)
                : group.batch != null
                    ? LineChip(icon: Icons.layers_rounded, text: group.batch!)
                    : group.serial != null
                        ? LineChip(icon: Icons.tag_rounded, text: group.serial!)
                        : Text(
                            item?.description ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall,
                          ),
        badge: group.expiry == null
            ? null
            : LineChip(icon: Icons.event_rounded, text: Fmt.shortDate(group.expiry!)),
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

import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../utilities/context_ext.dart';
import '../utilities/formatters.dart';
import 'quantity.dart';
import 'status_badge.dart';

/// Small inline attribute chip (batch, serial, bin, expiry…).
class LineChip extends StatelessWidget {
  const LineChip({super.key, required this.icon, required this.text, this.tone = Tone.neutral});
  final IconData icon;
  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = tone == Tone.neutral ? p.textSecondary : tone.fg(p);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tone == Tone.neutral ? p.surfaceAlt : tone.bg(p),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelMedium?.copyWith(color: fg, fontSize: 11, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}

/// What the bin of a row or line holds of its item (and batch), so whoever
/// takes stock out sees how much is there.
class AvailableChip extends StatelessWidget {
  const AvailableChip(this.quantity, {super.key, this.tone = Tone.neutral});
  final double quantity;
  final Tone tone;

  @override
  Widget build(BuildContext context) => LineChip(
        icon: Icons.inventory_2_outlined,
        text: context.l10n.availableShort(Fmt.qty(quantity)),
        tone: tone,
      );
}

/// Item row used by every transaction and document line list.
class ItemLineTile extends StatelessWidget {
  const ItemLineTile({
    super.key,
    required this.code,
    required this.description,
    this.leading,
    this.chips = const [],
    this.trailing,
    this.footer,
    this.selected = false,
    this.statusColor,
    this.onTap,
    this.onLongPress,
  });

  final String code;
  final String description;
  final Widget? leading;
  final List<Widget> chips;
  final Widget? trailing;

  /// Optional full-width widget below (e.g. a progress bar).
  final Widget? footer;
  final bool selected;

  /// Colour of the left status edge.
  final Color? statusColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppDurations.fast,
      decoration: BoxDecoration(
        color: selected ? p.accentSoft.withValues(alpha: 0.55) : p.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: selected ? p.accent : p.border, width: selected ? 1.4 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedContainer(duration: AppDurations.base, width: 4, color: statusColor ?? Colors.transparent),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.sm, AppSpace.sm, AppSpace.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            if (leading != null) ...[leading!, const SizedBox(width: AppSpace.sm)],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    code,
                                    style: context.text.labelMedium?.copyWith(
                                      fontFamily: 'monospace',
                                      color: p.accent,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.titleSmall,
                                  ),
                                  if (chips.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Wrap(spacing: 4, runSpacing: 4, children: chips),
                                  ],
                                ],
                              ),
                            ),
                            if (trailing != null) ...[const SizedBox(width: AppSpace.xs), trailing!],
                          ],
                        ),
                        if (footer != null) ...[const SizedBox(height: AppSpace.xs), footer!],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "12 / 40 pcs" style progress quantity.
class QtyProgressText extends StatelessWidget {
  const QtyProgressText({super.key, required this.done, required this.total, required this.uom, this.color});
  final String done;
  final String total;
  final String uom;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        RichText(
          text: TextSpan(
            style: context.text.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            children: [
              TextSpan(text: done, style: TextStyle(color: color ?? p.textPrimary)),
              TextSpan(text: ' / $total', style: TextStyle(color: p.textTertiary, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
        Text(uom, style: context.text.bodySmall?.copyWith(fontSize: 11)),
      ],
    );
  }
}

/// A quantity on its own with its unit: on a document line, what is left to
/// scan (old app), counted down by each scan.
class QtyText extends StatelessWidget {
  const QtyText({super.key, required this.quantity, required this.uom, this.color});
  final String quantity;
  final String uom;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            quantity,
            style: context.text.titleMedium
                ?.copyWith(color: color, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          Text(uom, style: context.text.bodySmall?.copyWith(fontSize: 11)),
        ],
      );
}

/// Swipe left to remove a scanned row.
class SwipeToRemove extends StatelessWidget {
  const SwipeToRemove({super.key, required this.id, required this.onRemove, required this.child, this.confirm});
  final String id;

  /// Asked before the row goes; false keeps it.
  final Future<bool> Function()? confirm;
  final VoidCallback onRemove;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Dismissible(
      key: ValueKey('dismiss-$id'),
      direction: DismissDirection.endToStart,
      confirmDismiss: confirm == null ? null : (_) => confirm!(),
      onDismissed: (_) => onRemove(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpace.lg),
        decoration: BoxDecoration(color: p.dangerSoft, borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Icon(Icons.delete_outline_rounded, color: p.danger),
      ),
      child: child,
    );
  }
}

/// Quantity of one scanned row of a document, with its unit below. +/− stop
/// above 0 (a row is removed by swiping, Del or typing 0); [fixed] shows a
/// serial's 1.
class RowQuantity extends StatelessWidget {
  const RowQuantity({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onTapValue,
    this.step = 1,
    this.max,
    this.uom = '',
    this.fixed = false,
  });

  final double value;
  final double step;
  final double? max;
  final String uom;
  final bool fixed;
  final ValueChanged<double> onChanged;
  final VoidCallback onTapValue;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (fixed)
            Text(Fmt.qty(value), style: context.text.titleMedium)
          else
            QuantityStepper(
              value: value, step: step, min: 0.001, max: max, onChanged: onChanged, onTapValue: onTapValue),
          const SizedBox(height: 2),
          Text(uom, style: context.text.bodySmall?.copyWith(fontSize: 11)),
        ],
      );
}

/// Scrolls a document's list to its end, where the row just scanned is (the
/// old app's `ScrollTo(last, End)`). Rows not built yet have an estimated
/// height, so the end is checked again each time it is reached.
void scrollToLastRow(ScrollController controller) {
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    if (!controller.hasClients) return;
    await controller.animateTo(
      controller.position.maxScrollExtent,
      duration: AppDurations.fast,
      curve: Curves.easeOut,
    );
    while (true) {
      // The rows there are measured only once the frame is drawn.
      await WidgetsBinding.instance.endOfFrame;
      if (!controller.hasClients || controller.offset >= controller.position.maxScrollExtent) return;
      controller.jumpTo(controller.position.maxScrollExtent);
    }
  });
}

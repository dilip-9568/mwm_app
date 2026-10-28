import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../utilities/context_ext.dart';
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
    this.dimmed = false,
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
  final bool dimmed;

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
                  child: Opacity(
                    opacity: dimmed ? 0.55 : 1,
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

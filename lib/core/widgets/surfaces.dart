import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/context_ext.dart';
import 'status_badge.dart';

/// Bordered surface used for every grouped block of content.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.md),
    this.onTap,
    this.onLongPress,
    this.selected = false,
    this.borderColor,
    this.color,
    this.radius = AppRadius.lg,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final Color? borderColor;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final br = BorderRadius.circular(radius);
    return AnimatedContainer(
      duration: AppDurations.fast,
      decoration: BoxDecoration(
        color: color ?? (selected ? p.accentSoft.withValues(alpha: 0.55) : p.surface),
        borderRadius: br,
        border: Border.all(color: borderColor ?? (selected ? p.accent : p.cardBorder), width: selected ? 1.4 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: br,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing, this.padding, this.count});

  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry? padding;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.lg, AppSpace.md, AppSpace.xs),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(color: p.textTertiary),
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 6),
            Text('$count', style: context.text.labelSmall?.copyWith(color: p.accent)),
          ],
          const Spacer(),
          if (trailing != null) Flexible(flex: 2, child: Align(alignment: Alignment.centerRight, child: trailing!)),
        ],
      ),
    );
  }
}

/// Rounded-square icon container used in tiles and list rows.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.tone = Tone.accent, this.size = 40, this.iconSize});

  final IconData icon;
  final Tone tone;
  final double size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: tone.bg(p), borderRadius: BorderRadius.circular(size * 0.3)),
      child: Icon(icon, size: iconSize ?? size * 0.5, color: tone.fg(p)),
    );
  }
}

class KeyValueRow extends StatelessWidget {
  const KeyValueRow({super.key, required this.label, required this.value, this.mono = false, this.valueColor});

  final String label;
  final String value;
  final bool mono;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 4, child: Text(label, style: context.text.bodySmall)),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            flex: 6,
            child: SelectableText(
              value,
              textAlign: TextAlign.end,
              style: context.text.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: valueColor ?? p.textPrimary,
                fontFamily: mono ? 'monospace' : null,
                fontFeatures: AppTheme.tabular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A compact metric: value on top, label below.
class Metric extends StatelessWidget {
  const Metric({super.key, required this.value, required this.label, this.color, this.alignEnd = false});

  final String value;
  final String label;
  final Color? color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: context.text.titleLarge?.copyWith(color: color, fontFeatures: AppTheme.tabular, height: 1.1),
        ),
        const SizedBox(height: 2),
        Text(label, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.message, this.tone = Tone.info, this.icon, this.title, this.action});

  final String message;
  final String? title;
  final Tone tone;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = tone.fg(p);
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: tone.bg(p),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: fg.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? _icon(tone), size: 18, color: fg),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(title!, style: context.text.titleSmall?.copyWith(color: fg)),
                  ),
                Text(message, style: context.text.bodySmall?.copyWith(color: p.textPrimary)),
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: AppSpace.xs), action!],
        ],
      ),
    );
  }

  static IconData _icon(Tone t) => switch (t) {
        Tone.success => Icons.check_circle_rounded,
        Tone.warning => Icons.warning_amber_rounded,
        Tone.danger => Icons.error_rounded,
        _ => Icons.info_rounded,
      };
}

/// Monospace code label (item codes, bins, barcodes).
class CodeText extends StatelessWidget {
  const CodeText(this.text, {super.key, this.style, this.color});
  final String text;
  final TextStyle? style;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: (style ?? context.text.labelMedium)?.copyWith(
          fontFamily: 'monospace',
          color: color ?? context.palette.textSecondary,
          letterSpacing: 0,
        ),
      );
}

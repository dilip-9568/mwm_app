import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_palette.dart';
import '../../app/theme/tokens.dart';
import '../../shared/repositories/providers.dart';
import '../../shared/models/documents.dart';
import '../utilities/context_ext.dart';

/// Semantic tone shared by badges, banners, notices and icons.
enum Tone { neutral, accent, success, warning, danger, info }

extension ToneColors on Tone {
  Color fg(AppPalette p) => switch (this) {
        Tone.neutral => p.textSecondary,
        Tone.accent => p.accent,
        Tone.success => p.success,
        Tone.warning => p.warning,
        Tone.danger => p.danger,
        Tone.info => p.info,
      };

  Color bg(AppPalette p) => switch (this) {
        Tone.neutral => p.surfaceAlt,
        Tone.accent => p.accentSoft,
        Tone.success => p.successSoft,
        Tone.warning => p.warningSoft,
        Tone.danger => p.dangerSoft,
        Tone.info => p.infoSoft,
      };
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, this.tone = Tone.neutral, this.icon, this.dot = false});

  final String label;
  final Tone tone;
  final IconData? icon;

  /// Shows a small status dot instead of an icon.
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = tone.fg(p);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: tone.bg(p), borderRadius: BorderRadius.circular(AppRadius.xs)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(width: 6, height: 6, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w600, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// Marks content as demo/simulated data.
/// Marks demo data. Hidden while signed in to SAP unless [always] is set
/// (e.g. for the simulated scanner, which stays a demo feature).
class DemoBadge extends ConsumerWidget {
  const DemoBadge({super.key, this.label, this.always = false});
  final String? label;
  final bool always;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!always && ref.watch(liveDataProvider)) return const SizedBox.shrink();
    final p = context.palette;
    return Tooltip(
      message: context.l10n.demoTooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.xs),
          border: Border.all(color: p.warning.withValues(alpha: 0.5)),
          color: p.warningSoft,
        ),
        child: Text(
          label ?? context.l10n.demo,
          style: context.text.labelSmall?.copyWith(color: p.warning, letterSpacing: 0.8, fontSize: 10),
        ),
      ),
    );
  }
}

/// Compact SAP document reference such as `OPDN 52311`.
class SapDocChip extends StatelessWidget {
  const SapDocChip({super.key, required this.object, this.docNum});
  final SapObject object;
  final int? docNum;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        border: Border.all(color: p.border),
      ),
      child: Text(
        docNum == null ? object.table : '${object.table} $docNum',
        style: context.text.labelSmall?.copyWith(
          color: p.textSecondary,
          fontFamily: 'monospace',
          letterSpacing: 0.2,
          fontSize: 10.5,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../../shared/models/documents.dart';
import '../utilities/context_ext.dart';
import '../utilities/formatters.dart';
import 'progress.dart';
import 'status_badge.dart';
import 'surfaces.dart';

/// List card for SAP documents (purchase orders, pick lists, requests…).
class DocumentCard extends StatelessWidget {
  const DocumentCard({
    super.key,
    required this.object,
    required this.docNum,
    required this.title,
    required this.status,
    required this.onTap,
    this.subtitle,
    this.progress,
    this.progressLabel,
    this.meta = const [],
    this.flags = const [],
  });

  final SapObject object;
  final int docNum;
  final String title;
  final String? subtitle;
  final Widget status;
  final double? progress;
  final String? progressLabel;
  final List<(IconData, String)> meta;

  /// Extra badges shown next to the document number.
  final List<Widget> flags;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      Fmt.doc(object, docNum),
                      style: context.text.labelMedium
                          ?.copyWith(fontFamily: 'monospace', color: p.accent, fontWeight: FontWeight.w600),
                    ),
                    ...flags,
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              status,
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
          if (subtitle != null)
            Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.md,
              runSpacing: 4,
              children: [
                for (final (icon, text) in meta)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 14, color: p.textTertiary),
                      const SizedBox(width: 4),
                      Text(text, style: context.text.labelMedium),
                    ],
                  ),
              ],
            ),
          ],
          if (progress != null) ...[
            const SizedBox(height: AppSpace.sm),
            Row(
              children: [
                Expanded(child: ThinProgress(value: progress!)),
                const SizedBox(width: AppSpace.sm),
                Text(progressLabel ?? Fmt.percent(progress!), style: context.text.labelMedium),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact header for document processing screens.
class DocumentHeader extends StatelessWidget {
  const DocumentHeader({
    super.key,
    required this.object,
    required this.docNum,
    required this.title,
    required this.progress,
    this.subtitle,
    this.meta = const [],
    this.badges = const [],
  });

  final SapObject object;
  final int docNum;
  final String title;
  final String? subtitle;
  final double progress;
  final List<(IconData, String)> meta;
  final List<Widget> badges;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, 0),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpace.sm),
        child: Row(
          children: [
            ProgressRing(
              value: progress,
              size: 50,
              child: Text(
                Fmt.percent(progress),
                style: context.text.labelSmall?.copyWith(color: p.textPrimary, letterSpacing: 0),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        Fmt.doc(object, docNum),
                        style: context.text.labelMedium?.copyWith(fontFamily: 'monospace', color: p.accent),
                      ),
                      ...badges,
                    ],
                  ),
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                  if (subtitle != null)
                    Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: AppSpace.sm,
                      runSpacing: 2,
                      children: [
                        for (final (icon, text) in meta)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 13, color: p.textTertiary),
                              const SizedBox(width: 3),
                              // A long entry wraps instead of running off the screen.
                              Flexible(child: Text(text, style: context.text.labelMedium?.copyWith(fontSize: 11.5))),
                            ],
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small coloured "due" label used on document cards.
class DueBadge extends StatelessWidget {
  const DueBadge({super.key, required this.due});
  final DateTime due;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    final tone = days < 0 ? Tone.danger : (days == 0 ? Tone.warning : Tone.neutral);
    return StatusBadge(label: Fmt.due(due, context.l10n), tone: tone, icon: Icons.schedule_rounded);
  }
}

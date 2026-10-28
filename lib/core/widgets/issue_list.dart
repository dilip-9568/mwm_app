import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../../shared/validation/validators.dart';
import '../utilities/context_ext.dart';
import '../utilities/message_text.dart';

/// Renders validation issues (errors first) in a compact card.
class IssueList extends StatelessWidget {
  const IssueList({super.key, required this.issues});
  final List<ValidationIssue> issues;

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final sorted = [...issues]..sort((a, b) => a.severity.index.compareTo(b.severity.index));
    final hasErrors = issues.hasErrors;
    final color = hasErrors ? p.danger : p.warning;
    return Container(
      decoration: BoxDecoration(
        color: hasErrors ? p.dangerSoft : p.warningSoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      padding: const EdgeInsets.all(AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hasErrors ? context.l10n.issuesBlocking : context.l10n.issuesWarnings,
            style: context.text.titleSmall?.copyWith(color: color),
          ),
          const SizedBox(height: AppSpace.xxs),
          for (final i in sorted)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    i.isError ? Icons.error_outline_rounded : Icons.warning_amber_rounded,
                    size: 16,
                    color: i.isError ? p.danger : p.warning,
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(child: Text(issueText(context.l10n, i), style: context.text.bodySmall?.copyWith(color: p.textPrimary))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

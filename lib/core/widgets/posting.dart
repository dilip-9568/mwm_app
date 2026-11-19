import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../shared/models/documents.dart';
import '../../shared/models/transaction.dart';
import '../../shared/repositories/providers.dart';
import '../../shared/repositories/service_layer/service_layer_client.dart';
import '../../shared/validation/validators.dart';
import '../scanner/scan_feedback.dart';
import '../utilities/context_ext.dart';
import '../utilities/formatters.dart';
import '../utilities/labels.dart';
import 'feedback.dart';
import 'issue_list.dart';
import 'item_line_tile.dart';
import 'status_badge.dart';
import 'surfaces.dart';
import 'workflow_scaffold.dart';

class ReviewFact {
  const ReviewFact(this.label, this.value, {this.icon, this.mono = false});
  final String label;
  final String value;
  final IconData? icon;
  final bool mono;
}

class ReviewLine {
  const ReviewLine({
    required this.code,
    required this.description,
    required this.quantity,
    required this.uom,
    this.chips = const [],
  });

  final String code;
  final String description;
  final double quantity;
  final String uom;
  final List<Widget> chips;
}

/// Transaction summary: document type, line and quantity totals, facts.
class TransactionSummaryCard extends StatelessWidget {
  const TransactionSummaryCard({
    super.key,
    required this.object,
    required this.title,
    required this.lineCount,
    required this.quantity,
    this.facts = const [],
  });

  final SapObject object;
  final String title;
  final int lineCount;
  final double quantity;
  final List<ReviewFact> facts;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.heroStart, p.heroEnd],
        ),
      ),
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(12)),
                child: Icon(object.icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleMedium?.copyWith(color: Colors.white)),
                    Text(
                      '${object.table} · ${l.objectType} ${object.objType}',
                      style: context.text.bodySmall?.copyWith(color: Colors.white60, fontFamily: 'monospace'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          Row(
            children: [
              Expanded(child: _HeroMetric(value: '$lineCount', label: l.lines)),
              Container(width: 1, height: 36, color: Colors.white12),
              const SizedBox(width: AppSpace.md),
              Expanded(child: _HeroMetric(value: Fmt.qty(quantity), label: l.totalQuantity)),
            ],
          ),
          if (facts.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            Container(height: 1, color: Colors.white12),
            const SizedBox(height: AppSpace.sm),
            for (final f in facts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    if (f.icon != null) ...[Icon(f.icon, size: 15, color: Colors.white54), const SizedBox(width: 6)],
                    Text(f.label, style: context.text.bodySmall?.copyWith(color: Colors.white60)),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        f.value,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                          fontFamily: f.mono ? 'monospace' : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: context.text.headlineMedium?.copyWith(color: Colors.white, fontFeatures: AppTheme.tabular),
          ),
          Text(label, style: context.text.bodySmall?.copyWith(color: Colors.white60)),
        ],
      );
}

/// Generic posting preview used by every workflow.
///
/// Shows the summary, validation issues and lines, then runs [onPost]
/// behind a confirmation. On success it is replaced by
/// [PostingSuccessPage]; "New transaction" pops back to the workflow.
class TransactionReviewPage extends StatefulWidget {
  const TransactionReviewPage({
    super.key,
    required this.title,
    required this.object,
    required this.lines,
    required this.issues,
    required this.onPost,
    this.facts = const [],
    this.form,
    this.postLabel,
    this.confirmMessage,
  });

  final String title;
  final SapObject object;
  final List<ReviewFact> facts;
  final List<ReviewLine> lines;
  final List<ValidationIssue> issues;
  final Widget? form;
  final String? postLabel;
  final String? confirmMessage;
  final Future<PostingResult> Function() onPost;

  @override
  State<TransactionReviewPage> createState() => _TransactionReviewPageState();
}

class _TransactionReviewPageState extends State<TransactionReviewPage> {
  bool _posting = false;

  Future<void> _post() async {
    final l = context.l10n;
    final live = ProviderScope.containerOf(context, listen: false).read(liveDataProvider);
    final ok = await showConfirmDialog(
      context,
      title: l.confirmPostTitle,
      message: widget.confirmMessage ?? l.confirmPostMessage(widget.object.label(l)),
      confirmLabel: widget.postLabel ?? l.post,
      icon: Icons.cloud_upload_rounded,
      extra: live ? null : InfoBanner(message: l.simulatedPostingNote, tone: Tone.warning, icon: Icons.science_rounded),
    );
    if (!ok || !mounted) return;
    setState(() => _posting = true);
    final feedback = ProviderScope.containerOf(context, listen: false).read(scanFeedbackProvider);
    try {
      final result = await widget.onPost();
      if (!mounted) return;
      unawaited(feedback.signal(FeedbackSignal.success));
      await Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          transitionDuration: AppDurations.slow,
          pageBuilder: (_, _, _) => PostingSuccessPage(result: result),
          transitionsBuilder: (_, a, _, child) => FadeTransition(
            opacity: a,
            child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: child),
          ),
        ),
      );
    } on SapException catch (e) {
      unawaited(feedback.signal(FeedbackSignal.failed));
      if (!mounted) return;
      setState(() => _posting = false);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: Icon(Icons.error_rounded, color: context.palette.danger),
          title: Text(l.postingRejectedTitle),
          content: SelectableText(e.message),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(l.ok))],
        ),
      );
    } catch (_) {
      unawaited(feedback.signal(FeedbackSignal.failed));
      if (!mounted) return;
      setState(() => _posting = false);
      showToast(context, l.postingFailed, tone: Tone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final total = widget.lines.fold<double>(0, (s, x) => s + x.quantity);
    final blocked = widget.issues.hasErrors;
    return PopScope(
      canPop: !_posting,
      child: Stack(
        children: [
          WorkflowScaffold(
            title: l.reviewTitle,
            subtitle: widget.title,
            object: widget.object,
            body: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.xl),
              children: [
                TransactionSummaryCard(
                  object: widget.object,
                  title: widget.title,
                  lineCount: widget.lines.length,
                  quantity: total,
                  facts: widget.facts,
                ),
                if (widget.issues.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.md),
                  IssueList(issues: widget.issues),
                ],
                if (widget.form != null) ...[const SizedBox(height: AppSpace.md), widget.form!],
                SectionHeader(title: l.lines, count: widget.lines.length, padding: const EdgeInsets.only(top: AppSpace.lg, bottom: AppSpace.xs)),
                for (final line in widget.lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.xs),
                    child: ItemLineTile(
                      code: line.code,
                      description: line.description,
                      chips: line.chips,
                      trailing: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(Fmt.qty(line.quantity), style: context.text.titleMedium?.copyWith(fontFeatures: AppTheme.tabular)),
                          Text(line.uom, style: context.text.bodySmall?.copyWith(fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            bottomBar: BottomActionBar(
              child: FilledButton.icon(
                onPressed: blocked || _posting ? null : _post,
                icon: const Icon(Icons.cloud_upload_rounded),
                label: Text(blocked ? l.resolveIssuesFirst : (widget.postLabel ?? l.postDocument)),
              ),
            ),
          ),
          if (_posting) const _PostingOverlay(),
        ],
      ),
    );
  }
}

class _PostingOverlay extends StatelessWidget {
  const _PostingOverlay();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Positioned.fill(
      child: ColoredBox(
        color: p.background.withValues(alpha: 0.82),
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(AppSpace.xl),
            margin: const EdgeInsets.all(AppSpace.xl),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: p.border),
              boxShadow: [BoxShadow(color: p.shadow, blurRadius: 30)],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3)),
                const SizedBox(height: AppSpace.md),
                Text(context.l10n.postingInProgress, style: context.text.titleMedium),
                const SizedBox(height: 4),
                Text(context.l10n.simulatedShort, style: context.text.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Confirmation screen after a simulated posting.
class PostingSuccessPage extends StatefulWidget {
  const PostingSuccessPage({super.key, required this.result});
  final PostingResult result;

  @override
  State<PostingSuccessPage> createState() => _PostingSuccessPageState();
}

class _PostingSuccessPageState extends State<PostingSuccessPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final r = widget.result;
    final fade = CurvedAnimation(parent: _c, curve: const Interval(0.45, 1, curve: Curves.easeOut));
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.55),
            radius: 1.1,
            colors: [p.success.withValues(alpha: 0.12), p.background],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Column(
                  children: [
                    const Spacer(),
                    SizedBox(
                      width: 104,
                      height: 104,
                      child: AnimatedBuilder(
                        animation: _c,
                        builder: (_, _) => CustomPaint(painter: _CheckPainter(_c.value, p.success)),
                      ),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    FadeTransition(
                      opacity: fade,
                      child: Column(
                        children: [
                          Text(l.postedTitle, style: context.text.headlineSmall, textAlign: TextAlign.center),
                          const SizedBox(height: AppSpace.xs),
                          Text(l.postedSubtitle(r.object.label(l)), style: context.text.bodyMedium?.copyWith(color: p.textSecondary), textAlign: TextAlign.center),
                          const SizedBox(height: AppSpace.lg),
                          AppCard(
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    IconTile(icon: r.object.icon, tone: Tone.success),
                                    const SizedBox(width: AppSpace.sm),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(r.object.label(l), style: context.text.bodySmall),
                                          Text(
                                            Fmt.doc(r.object, r.docNum),
                                            style: context.text.titleLarge?.copyWith(fontFamily: 'monospace'),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const DemoBadge(),
                                  ],
                                ),
                                const SizedBox(height: AppSpace.sm),
                                const Divider(),
                                const SizedBox(height: AppSpace.xxs),
                                KeyValueRow(label: l.postedAt, value: Fmt.dateTime(r.postedAt)),
                                KeyValueRow(label: l.lines, value: '${r.lineCount}'),
                                KeyValueRow(label: l.totalQuantity, value: Fmt.qty(r.quantity)),
                                if (r.summary.isNotEmpty) KeyValueRow(label: l.reference, value: r.summary),
                              ],
                            ),
                          ),
                          if (!ProviderScope.containerOf(context, listen: false).read(liveDataProvider)) ...[
                            const SizedBox(height: AppSpace.md),
                            InfoBanner(message: l.simulatedPostingNote, tone: Tone.warning, icon: Icons.science_rounded),
                          ],
                        ],
                      ),
                    ),
                    const Spacer(),
                    FadeTransition(
                      opacity: fade,
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => context.go('/home'),
                              icon: const Icon(Icons.dashboard_rounded, size: 18),
                              label: Text(l.toDashboard),
                            ),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: Text(l.continueWorking),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final circleT = Curves.easeOutCubic.transform((t / 0.55).clamp(0, 1));
    final checkT = Curves.easeOutCubic.transform(((t - 0.4) / 0.45).clamp(0, 1));
    canvas.drawCircle(c, r * (0.85 + 0.15 * circleT), Paint()..color = color.withValues(alpha: 0.12 * circleT));
    canvas.drawCircle(c, r * 0.72 * circleT, Paint()..color = color);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.92),
      -pi / 2,
      2 * pi * circleT,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: 0.35),
    );
    if (checkT <= 0) return;
    final path = Path()
      ..moveTo(c.dx - r * 0.3, c.dy + r * 0.02)
      ..lineTo(c.dx - r * 0.08, c.dy + r * 0.24)
      ..lineTo(c.dx + r * 0.32, c.dy - r * 0.2);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * checkT),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.12
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.t != t || old.color != color;
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../shared/models/documents.dart';
import '../../shared/models/transaction.dart';
import '../../shared/repositories/document_repositories.dart';
import '../../shared/repositories/service_layer/service_layer_client.dart';
import '../../shared/state/session_controller.dart';
import '../../shared/validation/validators.dart';
import '../scanner/scan_feedback.dart';
import '../utilities/sap_trace.dart';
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
    this.footer,
  });

  final String code;
  final String description;
  final double quantity;
  final String uom;
  final List<Widget> chips;

  /// Shown under the chips, e.g. the row's ⊖/⊕ bins.
  final Widget? footer;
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

/// Opens the review [page] on top of a workflow page.
///
/// Takes a finished page instead of a builder on purpose: after posting, the
/// navigation rebuilds this route once more while the workflow page below is
/// already deactivated, so a builder using that page's `ref` would throw.
Future<void> showTransactionReview(BuildContext context, TransactionReviewPage page) {
  final workflow = ModalRoute.of(context);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => _WorkflowRoute(route: workflow, child: page)),
  );
}

/// Hands the review the route of the workflow page it was opened from.
class _WorkflowRoute extends InheritedWidget {
  const _WorkflowRoute({required this.route, required super.child});
  final ModalRoute<Object?>? route;

  static ModalRoute<Object?>? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_WorkflowRoute>()?.route;

  @override
  bool updateShouldNotify(_WorkflowRoute old) => old.route != route;
}

/// Stops a posting of [object] the sign-in check found the user may not
/// make, as a refusal by SAP would. SAP itself does not always refuse one
/// (see SlAuthRepository.deniedPostings), and a hidden menu alone does not
/// stop a user who reaches the page another way. Every save to SAP calls it.
void checkMayPost(ProviderContainer container, SapObject object) {
  if (!(container.read(sessionProvider)?.deniedPostings.contains(object) ?? false)) return;
  SapTrace.event('USER', 'post ${object.name} blocked: not permitted for this user (sign-in check)');
  throw const SapException('Not permitted for this user (sign-in check).', code: -6006, status: 403);
}

/// Generic posting preview used by every workflow.
///
/// Shows the summary, validation issues and lines, then runs [onPost]
/// behind a confirmation. On success it shows a toast naming the created
/// document, then:
/// * with [returnTo] (the workflow's document list): closes the review and
///   the workflow page, back to the list the document was opened from, so the
///   dashboard stays below it and the back arrow keeps working. Only when
///   nothing is below the workflow page does it `go(returnTo)` instead;
/// * without it: closes the review back to the (now cleared) workflow page.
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
    this.returnTo,
  });

  final String title;
  final SapObject object;
  final List<ReviewFact> facts;
  final List<ReviewLine> lines;
  final List<ValidationIssue> issues;
  final Widget? form;
  final String? postLabel;
  final String? confirmMessage;
  final String? returnTo;
  final Future<PostingResult> Function() onPost;

  @override
  State<TransactionReviewPage> createState() => _TransactionReviewPageState();
}

class _TransactionReviewPageState extends State<TransactionReviewPage> {
  bool _posting = false;

  Future<void> _post() async {
    final l = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l.confirmPostTitle,
      message: widget.confirmMessage ?? l.confirmPostMessage(widget.object.label(l)),
      confirmLabel: widget.postLabel ?? l.post,
      icon: Icons.cloud_upload_rounded,
    );
    if (!ok || !mounted) return;
    setState(() => _posting = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final feedback = container.read(scanFeedbackProvider);
    try {
      checkMayPost(container, widget.object);
      final result = await SapTrace.action(
          'post ${widget.object.name} "${widget.title}" lines=${widget.lines.length}', widget.onPost,
          posting: true);
      if (!mounted) return;
      unawaited(feedback.signal(FeedbackSignal.success));
      // The toast lives on the app-wide messenger, so it survives the
      // navigation; it stays a few seconds so the number can be read (the
      // old app's "Everything done: <number>").
      final number = '${result.docNum}';
      showToast(
        context,
        switch (result.object) {
          _ when result.alreadySaved => l.alreadyInSap,
          SapObject.delivery => l.postedDeliveryMessage(number),
          SapObject.pickList when result.partial => l.postedPickListPartialMessage(number),
          SapObject.pickList => l.postedPickListMessage(number),
          final other => l.postedDocMessage(other.label(l), number),
        },
        tone: Tone.success,
        icon: Icons.check_circle_rounded,
        duration: const Duration(seconds: 5),
      );
      final returnTo = widget.returnTo;
      final workflow = _WorkflowRoute.of(context);
      final nav = Navigator.of(context);
      if (returnTo == null) {
        nav.pop();
      } else if (workflow != null && !workflow.isFirst) {
        nav
          ..pop() // review
          ..pop(); // workflow page
      } else {
        context.go(returnTo);
      }
    } on PostedBeforeException catch (e) {
      unawaited(feedback.signal(FeedbackSignal.failed));
      SapTrace.event('USER', 'shown "saved before as No ${e.result.docNum}"');
      if (!mounted) return;
      setState(() => _posting = false);
      await _explain(Icons.info_rounded, l.savedBeforeTitle,
          l.savedBeforeMessage(e.result.object.label(l), '${e.result.docNum}'));
      // The rows shown here are not those of the list any more.
      if (mounted) Navigator.of(context).pop();
    } on SapException catch (e) {
      unawaited(feedback.signal(FeedbackSignal.failed));
      SapTrace.event('USER', 'shown error "${SapTrace.oneLine(e.notPermitted ? 'no permission' : e.message, 200)}"');
      if (!mounted) return;
      setState(() => _posting = false);
      final document = widget.object.label(l);
      final (icon, title, message) = switch (e) {
        // Stock is read again to save: the document itself was not refused.
        QueryNotPermittedException() => (Icons.lock_outline_rounded, l.noPermissionTitle, l.noStockRight),
        // SAP's own text for a refused posting ("Failed to initialize
        // object data") means nothing to a user; it stays in the error log.
        _ when e.relatedNotPermitted =>
          (Icons.lock_outline_rounded, l.noPermissionTitle, l.noPermissionForDocumentData(document)),
        _ when e.notPermitted => (Icons.lock_outline_rounded, l.noPermissionTitle, l.noPermissionToPost(document)),
        UnansweredException(saved: SavedInSap.no) => (Icons.cloud_off_rounded, l.notSavedTitle, l.notSavedMessage),
        UnansweredException(saved: SavedInSap.unknown) =>
          (Icons.cloud_off_rounded, l.noAnswerTitle, l.noAnswerCheckSapMessage),
        // The workflows on a base document look in SAP before they post again
        // too. A code: SAP refused what was sent a second time.
        _ when e.failure != null => (
            Icons.cloud_off_rounded,
            l.noAnswerTitle,
            [l.noAnswerMessage, if (e.code != null) e.message].join('\n\n'),
          ),
        _ => (Icons.error_rounded, l.postingRejectedTitle, e.message),
      };
      await _explain(icon, title, message);
    } catch (_) {
      unawaited(feedback.signal(FeedbackSignal.failed));
      if (!mounted) return;
      setState(() => _posting = false);
      showToast(context, l.postingFailed, tone: Tone.danger);
    }
  }

  Future<void> _explain(IconData icon, String title, String message) => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: Icon(icon, color: context.palette.danger),
          title: Text(title),
          content: SelectableText(message),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.ok))],
        ),
      );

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
                      footer: line.footer,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

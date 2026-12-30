import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../../core/utilities/context_ext.dart';
import '../../core/utilities/formatters.dart';
import '../../core/widgets/document_card.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/item_line_tile.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surfaces.dart';
import '../models/documents.dart';
import '../state/scan_drafts.dart';
import '../transaction/doc_draft.dart';

/// A scan as named in a question: its item, its bins with batch or serial,
/// and how much.
typedef ScanLine = ({String itemCode, String place, double quantity});

/// A question about scans kept on the device, naming each of them. True for
/// [confirmLabel], false for [otherLabel]; null when closed without an answer,
/// which [mustAnswer] does not allow.
Future<bool?> showScansDialog(
  BuildContext context, {
  required String title,
  required String message,
  required List<ScanLine> scans,
  List<String> details = const [],
  required String confirmLabel,
  String? otherLabel,
  bool mustAnswer = false,
}) =>
    showDialog<bool>(
      context: context,
      barrierDismissible: !mustAnswer,
      builder: (ctx) {
        final p = ctx.palette;
        return PopScope(
          canPop: !mustAnswer,
          child: AlertDialog(
            scrollable: true,
            icon: const Center(child: IconTile(icon: Icons.pause_circle_outline_rounded, tone: Tone.warning, size: 48)),
            title: Text(title, textAlign: TextAlign.center),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(message, textAlign: TextAlign.center),
                for (final d in details)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.sm),
                    child: Text(d, style: ctx.text.titleSmall, textAlign: TextAlign.center),
                  ),
                const SizedBox(height: AppSpace.sm),
                for (final (:itemCode, :place, :quantity) in scans) ...[
                  Divider(height: AppSpace.sm, color: p.border),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(itemCode, style: ctx.text.titleSmall),
                            Text(place, style: ctx.text.bodySmall),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Text(Fmt.qty(quantity), style: ctx.text.titleSmall),
                    ],
                  ),
                ],
              ],
            ),
            actionsPadding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.lg),
            // One below the other: the answers are too long to share a row.
            actions: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(confirmLabel)),
                  if (otherLabel != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: Text(otherLabel)),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );

/// Asks what only the user can settle about the scans of a paused receipt or
/// transfer: the [gone] ones are named before [onGone] drops them, and
/// [onSettled] is told whether SAP holds the [unsure] ones.
Future<void> askAboutScans<R extends DocRow<R>>(
  BuildContext context, {
  required List<({String itemCode, R row})> gone,
  required List<({String itemCode, R row})> unsure,
  required List<String> openNow,
  required VoidCallback onGone,
  required ValueChanged<bool> onSettled,
}) async {
  final l = context.l10n;
  if (gone.isNotEmpty) {
    await showScansDialog(
      context,
      title: l.docScansGoneTitle,
      message: l.scansGoneMessage,
      scans: scanLines(gone),
      confirmLabel: l.ok,
      mustAnswer: true,
    );
    if (!context.mounted) return;
    onGone();
  }
  if (unsure.isNotEmpty) {
    final keep = await showScansDialog(
      context,
      title: l.scansUnsureTitle,
      message: l.docScansUnsureMessage,
      details: openNow,
      scans: scanLines(unsure),
      confirmLabel: l.scansNotInSap,
      otherLabel: l.scansAreInSap,
      mustAnswer: true,
    );
    if (keep != null && context.mounted) onSettled(!keep);
  }
}

List<ScanLine> scanLines<R extends DocRow<R>>(Iterable<({String itemCode, R row})> rows) =>
    [for (final (:itemCode, :row) in rows) (itemCode: itemCode, place: row.place, quantity: row.quantity)];

/// Said when a document is left with [scans] scans on it.
void showPausedToast(BuildContext context, int scans) =>
    showToast(context, context.l10n.pausedToast(scans), icon: Icons.pause_circle_rounded);

/// Marks a paused document in the overview, with its number of scans.
class PausedBadge extends StatelessWidget {
  const PausedBadge(this.scans, {super.key});
  final int scans;

  @override
  Widget build(BuildContext context) =>
      StatusBadge(label: context.l10n.pausedScans(scans), tone: Tone.accent, icon: Icons.pause_circle_outline_rounded);
}

/// A paused document the overview does not get from SAP any more. Its scans
/// are only here, so tapping it asks whether to open it or to delete them.
class ClosedDraftCard extends StatelessWidget {
  const ClosedDraftCard({
    super.key,
    required this.object,
    required this.docNum,
    required this.title,
    required this.changedAt,
    required this.scans,
    required this.message,
    required this.openLabel,
    required this.onOpen,
    required this.onDelete,
  });

  final SapObject object;
  final int docNum;
  final String title;
  final DateTime changedAt;
  final List<ScanLine> scans;

  /// Why SAP does not offer it.
  final String message;
  final String openLabel;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  Future<void> _ask(BuildContext context) async {
    final open = await showScansDialog(
      context,
      title: Fmt.doc(object, docNum),
      message: message,
      scans: scans,
      confirmLabel: openLabel,
      otherLabel: context.l10n.deleteScans,
    );
    if (open == null || !context.mounted) return;
    open ? onOpen() : onDelete();
  }

  @override
  Widget build(BuildContext context) => DocumentCard(
        object: object,
        docNum: docNum,
        title: title,
        status: StatusBadge(label: context.l10n.statusNotOpenInSap, tone: Tone.warning),
        flags: [PausedBadge(scans.length)],
        meta: [(Icons.schedule_rounded, Fmt.dateTime(changedAt))],
        onTap: () => _ask(context),
      );
}

/// On a scanned row: why it can't be saved as it is. [over] is how much too
/// much its line holds.
class ScanProblemChip extends StatelessWidget {
  const ScanProblemChip(this.problem, {super.key, required this.over, required this.uom});
  final ScanProblem problem;
  final double over;
  final String uom;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return LineChip(
      icon: Icons.warning_amber_rounded,
      tone: Tone.danger,
      text: switch (problem) {
        ScanProblem.overLine => l.pickOverLine('${Fmt.qty(over)} $uom'.trim()),
        ScanProblem.binShort => l.pickBinShort,
        ScanProblem.notInBin => l.pickNotInBin,
        ScanProblem.notPicked => l.scanNotPicked,
      },
    );
  }
}

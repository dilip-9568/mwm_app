import 'package:flutter/material.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../application/pick.dart';

/// A question about scans kept on the device, naming each of them. True for
/// [confirmLabel], false for [otherLabel]; null when closed without an answer,
/// which [mustAnswer] does not allow.
Future<bool?> showScansDialog(
  BuildContext context, {
  required String title,
  required String message,
  required List<({String itemCode, Pick pick})> scans,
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
                for (final (:itemCode, :pick) in scans) ...[
                  Divider(height: AppSpace.sm, color: p.border),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(itemCode, style: ctx.text.titleSmall),
                            Text(
                              [pick.bin, ?pick.batch, ?pick.serial].where((v) => v.isNotEmpty).join(' · '),
                              style: ctx.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Text(Fmt.qty(pick.quantity), style: ctx.text.titleSmall),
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

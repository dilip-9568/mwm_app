import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/repositories/service_layer/service_layer_client.dart';
import '../utilities/context_ext.dart';
import 'status_badge.dart';
import 'surfaces.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action, this.compact = false});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? AppSpace.lg : AppSpace.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 52 : 68,
              height: compact ? 52 : 68,
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                shape: BoxShape.circle,
                border: Border.all(color: p.border),
              ),
              child: Icon(icon, size: compact ? 24 : 30, color: p.textTertiary),
            ),
            const SizedBox(height: AppSpace.md),
            Text(title, textAlign: TextAlign.center, style: context.text.titleMedium),
            if (message != null) ...[
              const SizedBox(height: AppSpace.xxs),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(message!, textAlign: TextAlign.center, style: context.text.bodySmall),
              ),
            ],
            if (action != null) ...[const SizedBox(height: AppSpace.md), action!],
          ],
        ),
      ),
    );
  }
}

/// A screen's data could not be loaded. A refusal by SAP says so with
/// SAP's own text; a missing authorization gets its own title, so users
/// know to ask their SAP administrator instead of retrying.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, this.onRetry, this.error});
  final VoidCallback? onRetry;
  final Object? error;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final sap = switch (error) {
      final SapException e when !e.unreachable => e,
      _ => null,
    };
    return EmptyState(
        icon: sap?.notPermitted ?? false ? Icons.lock_outline_rounded : Icons.cloud_off_rounded,
        title: sap?.notPermitted ?? false ? l.noPermissionTitle : l.errorTitle,
        message: switch (sap) {
          null => l.errorMessage,
          // SAP names an unrelated object in these replies; the text stays
          // in the error log.
          final e when e.notPermitted => refusalText(l, e),
          final e => e.message,
        },
        action: onRetry == null
            ? null
            : OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l.retry),
              ),
      );
  }
}

/// What the user lacks in SAP when it refused a read with [e]: named when
/// it is known, i.e. for a saved query.
String refusalText(AppLocalizations l, SapException e) =>
    e is QueryNotPermittedException ? l.noStockRight : l.noPermissionMessage;

void showToast(
  BuildContext context,
  String message, {
  Tone tone = Tone.neutral,
  IconData? icon,
  Duration duration = const Duration(milliseconds: 2600),
}) {
  final p = context.palette;
  final color = switch (tone) {
    Tone.success => p.success,
    Tone.warning => p.warning,
    Tone.danger => p.danger,
    _ => Colors.white70,
  };
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: duration,
      content: Row(
        children: [
          Icon(
            icon ??
                switch (tone) {
                  Tone.success => Icons.check_circle_rounded,
                  Tone.warning => Icons.warning_amber_rounded,
                  Tone.danger => Icons.error_rounded,
                  _ => Icons.info_rounded,
                },
            color: color,
            size: 20,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: Text(message)),
        ],
      ),
    ));
}

/// Confirmation dialog. Returns true when confirmed.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  IconData icon = Icons.help_outline_rounded,
  Tone tone = Tone.accent,
  bool destructive = false,
  Widget? extra,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final p = ctx.palette;
      final effectiveTone = destructive ? Tone.danger : tone;
      return AlertDialog(
        icon: IconTile(icon: icon, tone: effectiveTone, size: 48),
        title: Text(title, textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            if (extra != null) ...[const SizedBox(height: AppSpace.md), extra],
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(ctx.l10n.cancel),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: FilledButton(
                  style: destructive ? FilledButton.styleFrom(backgroundColor: p.danger) : null,
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(confirmLabel),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
  return result ?? false;
}

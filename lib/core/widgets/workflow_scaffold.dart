import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/tokens.dart';
import '../../shared/models/documents.dart';
import '../utilities/context_ext.dart';
import 'feedback.dart';
import 'scan/function_keys.dart';
import 'status_badge.dart';

/// Standard scaffold for workflow screens: title, SAP object reference,
/// optional location [header], body and a pinned bottom
/// action bar.
class WorkflowScaffold extends StatelessWidget {
  const WorkflowScaffold({
    super.key,
    required this.title,
    required this.body,
    this.object,
    this.subtitle,
    this.actions = const [],
    this.header,
    this.bottomBar,
    this.floatingActionButton,
  });

  final String title;
  final SapObject? object;
  final String? subtitle;
  final List<Widget> actions;

  /// Strip under the title, e.g. the ⊖/⊕ [LocationHeader].
  final PreferredSizeWidget? header;
  final Widget body;
  final Widget? bottomBar;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (object != null || subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  children: [
                    if (object != null) ...[SapDocChip(object: object!), const SizedBox(width: 6)],
                    if (subtitle != null)
                      Flexible(
                        child: Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          ...actions,
          const SizedBox(width: AppSpace.xxs),
        ],
        bottom: header,
      ),
      // Without a bottom bar the page would reach behind the Android buttons,
      // which then cover the end of a list. A bottom bar leaves that room
      // itself, and nothing is added here.
      body: SafeArea(top: false, left: false, right: false, child: body),
      bottomNavigationBar: bottomBar,
      floatingActionButton: floatingActionButton,
    );
  }
}

/// Pinned bottom bar with an optional summary and primary actions.
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({super.key, required this.child, this.top});

  final Widget child;

  /// Optional row above the buttons (e.g. function keys).
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.border)),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 20, offset: const Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (top != null) Padding(padding: const EdgeInsets.only(top: AppSpace.xs), child: top!),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.sm),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

/// Standard bottom bar of every scanning screen, mirroring the legacy
/// app's `ScanRowsView`: a one-line summary over three equal buttons —
/// Save · Remove all · Remove selected row. A null callback greys the
/// button out, as the legacy app did for unavailable actions.
class ScanActionBar extends StatelessWidget {
  const ScanActionBar({
    super.key,
    required this.summary,
    required this.detail,
    required this.onSave,
    required this.onRemoveAll,
    required this.onRemoveSelected,
    this.keys,
    this.saveTooltip,
    this.saving = false,
  });

  final String summary;
  final String detail;
  final VoidCallback? onSave;
  final VoidCallback? onRemoveAll;
  final VoidCallback? onRemoveSelected;

  /// Function-key strip shown above the summary.
  final List<FnKey>? keys;

  /// Overrides the Save tooltip, e.g. "Review delivery".
  final String? saveTooltip;

  /// Shows a spinner in the Save button.
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return BottomActionBar(
      top: keys == null ? null : FunctionKeyBar(keys: keys!),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: AnimatedSwitcher(
                  duration: AppDurations.fast,
                  child: Align(
                    key: ValueKey(summary),
                    alignment: Alignment.centerLeft,
                    child: Text(summary, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Text(detail, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              _ScanActionButton(
                key: const ValueKey('scan-action-save'),
                tooltip: saveTooltip ?? l.save,
                onPressed: saving ? null : onSave,
                child: saving
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                    : const Icon(Icons.save_rounded),
              ),
              const SizedBox(width: AppSpace.xs),
              _ScanActionButton(
                key: const ValueKey('scan-action-remove-all'),
                tooltip: l.removeAll,
                onPressed: onRemoveAll,
                child: const Icon(Icons.delete_sweep_rounded),
              ),
              const SizedBox(width: AppSpace.xs),
              _ScanActionButton(
                key: const ValueKey('scan-action-remove-selected'),
                tooltip: l.removeSelected,
                onPressed: onRemoveSelected,
                child: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScanActionButton extends StatelessWidget {
  const _ScanActionButton({super.key, required this.tooltip, required this.onPressed, required this.child});

  final String tooltip;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Tooltip(
          message: tooltip,
          child: FilledButton(
            onPressed: onPressed == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onPressed!();
                  },
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
              iconSize: 26,
            ),
            child: Semantics(label: tooltip, child: child),
          ),
        ),
      );
}

/// Asks "Remove all rows?" with the legacy wording; true when confirmed.
Future<bool> confirmRemoveAll(BuildContext context) {
  final l = context.l10n;
  return showConfirmDialog(
    context,
    title: l.removeAllTitle,
    message: l.removeAllMessage,
    confirmLabel: l.removeAll,
    icon: Icons.delete_sweep_rounded,
    destructive: true,
  );
}

/// Asks "Remove selected row?" for [item]; true when confirmed.
Future<bool> confirmRemoveSelected(BuildContext context, String item) {
  final l = context.l10n;
  return showConfirmDialog(
    context,
    title: l.removeSelectedTitle,
    message: l.removeSelectedMessage(item),
    confirmLabel: l.remove,
    icon: Icons.delete_outline_rounded,
    destructive: true,
  );
}

/// Lines/quantity summary shown at the left of a bottom bar.
class BarSummary extends StatelessWidget {
  const BarSummary({super.key, required this.primary, required this.secondary});
  final String primary;
  final String secondary;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: AppDurations.fast,
            child: Text(primary, key: ValueKey(primary), style: context.text.titleMedium),
          ),
          Text(secondary, style: context.text.bodySmall),
        ],
      );
}

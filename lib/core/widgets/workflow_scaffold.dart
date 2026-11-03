import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../../shared/models/documents.dart';
import '../utilities/context_ext.dart';
import 'status_badge.dart';

/// Standard scaffold for workflow screens: title, SAP object reference,
/// demo marker, optional location [header], body and a pinned bottom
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
          const Padding(padding: EdgeInsets.only(right: AppSpace.xxs), child: Center(child: DemoBadge())),
          ...actions,
          const SizedBox(width: AppSpace.xxs),
        ],
        bottom: header,
      ),
      body: body,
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

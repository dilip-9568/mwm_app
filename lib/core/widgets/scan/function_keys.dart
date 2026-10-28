import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/tokens.dart';
import '../../utilities/context_ext.dart';

/// One hardware function key and its on-screen equivalent.
class FnKey {
  const FnKey(this.key, this.caption, this.label, this.icon, this.onPressed);

  final LogicalKeyboardKey key;

  /// Key cap text, e.g. `F1`, `Del`, `Tab`.
  final String caption;
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
}

/// Routes physical F1/F2/F3/Delete/Tab presses to [keys].
///
/// Delete is only intercepted when [allowDelete] returns true (e.g. the
/// scan field is empty) so normal text editing keeps working.
class FunctionKeyScope extends StatelessWidget {
  const FunctionKeyScope({super.key, required this.keys, required this.child, this.allowDelete});

  final List<FnKey> keys;
  final Widget child;
  final bool Function()? allowDelete;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        for (final k in keys) {
          if (k.key != event.logicalKey || k.onPressed == null) continue;
          if (k.key == LogicalKeyboardKey.delete && !(allowDelete?.call() ?? true)) {
            return KeyEventResult.ignored;
          }
          k.onPressed!();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}

/// Compact on-screen function key strip.
class FunctionKeyBar extends StatelessWidget {
  const FunctionKeyBar({super.key, required this.keys});
  final List<FnKey> keys;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
        itemCount: keys.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final k = keys[i];
          final enabled = k.onPressed != null;
          return Tooltip(
            message: '${k.caption} · ${k.label}',
            child: Material(
              color: p.surface,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                onTap: k.onPressed == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        k.onPressed!();
                      },
                child: Container(
                  padding: const EdgeInsets.only(left: 4, right: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: p.border),
                  ),
                  child: Opacity(
                    opacity: enabled ? 1 : 0.4,
                    child: Row(
                      children: [
                        Container(
                          constraints: const BoxConstraints(minWidth: 28),
                          height: 24,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            color: p.surfaceAlt,
                            borderRadius: BorderRadius.circular(5),
                            border: Border(bottom: BorderSide(color: p.borderStrong, width: 2)),
                          ),
                          child: Text(
                            k.caption,
                            style: context.text.labelSmall?.copyWith(
                              color: p.textPrimary,
                              letterSpacing: 0,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(k.icon, size: 15, color: p.textSecondary),
                        const SizedBox(width: 4),
                        Text(k.label, style: context.text.labelMedium?.copyWith(color: p.textPrimary)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

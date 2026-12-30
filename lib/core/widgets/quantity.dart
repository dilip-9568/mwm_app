import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/context_ext.dart';
import '../utilities/formatters.dart';
import 'app_sheet.dart';

/// Compact − value + control. Tapping the value opens the keypad.
/// +/− move by [step]: on scan rows the quantity of the scanned 2D label,
/// so a 2.5 kg tin goes 2.5 → 5 → 7.5.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max,
    this.step = 1,
    this.onTapValue,
    this.enabled = true,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double? max;
  final double step;
  final VoidCallback? onTapValue;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final down = _round(value - step);
    final up = _round(value + step);
    final canDec = enabled && down >= min;
    final canInc = enabled && (max == null || up <= max!);
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepButton(
            icon: Icons.remove_rounded,
            tooltip: context.l10n.decrease,
            onTap: canDec
                ? () {
                    HapticFeedback.selectionClick();
                    onChanged(down);
                  }
                : null,
          ),
          InkWell(
            onTap: enabled ? onTapValue : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Center(
                  child: AnimatedSwitcher(
                    duration: AppDurations.fast,
                    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                    child: Text(
                      Fmt.qty(value),
                      key: ValueKey(value),
                      style: context.text.titleSmall?.copyWith(fontFeatures: AppTheme.tabular),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _StepButton(
            icon: Icons.add_rounded,
            tooltip: context.l10n.increase,
            onTap: canInc
                ? () {
                    HapticFeedback.selectionClick();
                    onChanged(up);
                  }
                : null,
          ),
        ],
      ),
    );
  }

  /// To the 3 decimals [Fmt.qty] shows, so 0.1 + 0.2 lands on 0.3.
  static double _round(double v) => (v * 1000).roundToDouble() / 1000;
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap, required this.tooltip});
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(icon, size: 18, color: onTap == null ? p.textTertiary.withValues(alpha: 0.5) : p.textPrimary),
        ),
      ),
    );
  }
}

/// Opens a large industrial keypad for quantity entry.
/// Returns null when cancelled. Decimals (e.g. 2.5) are allowed unless
/// [allowDecimal] is false, which callers pass for serial-managed items.
/// The quick-add chips +1, +5, +10 and +100 count packs of [step], the
/// quantity of the scanned 2D label: for a 2.5 kg tin +1 adds 2.5, 2.5 → 5.
Future<double?> showQuantityKeypad(
  BuildContext context, {
  required String title,
  String? subtitle,
  double initial = 0,
  double? max,
  String? maxLabel,
  String uom = '',
  bool allowDecimal = true,
  double step = 1,
}) {
  return showAppSheet<double>(
    context,
    builder: (_) => _KeypadSheet(
      title: title,
      subtitle: subtitle,
      initial: initial,
      max: max,
      maxLabel: maxLabel,
      uom: uom,
      allowDecimal: allowDecimal,
      step: step > 0 ? step : 1,
    ),
  );
}

class _KeypadSheet extends StatefulWidget {
  const _KeypadSheet({
    required this.title,
    required this.subtitle,
    required this.initial,
    required this.max,
    required this.maxLabel,
    required this.uom,
    required this.allowDecimal,
    required this.step,
  });

  final String title;
  final String? subtitle;
  final double initial;
  final double? max;
  final String? maxLabel;
  final String uom;
  final bool allowDecimal;
  final double step;

  @override
  State<_KeypadSheet> createState() => _KeypadSheetState();
}

class _KeypadSheetState extends State<_KeypadSheet> {
  late String _input = widget.initial == 0 ? '' : _plain(widget.initial);
  bool _fresh = true;

  /// Locale-independent number text used for the editable input.
  /// Rounded to [_maxDecimals] so sums like 2.3 + 1 never show float noise.
  static String _plain(double v) {
    final s = v.toStringAsFixed(_maxDecimals);
    return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
  }

  /// Matches what [Fmt.qty] displays, so no hidden digits are entered.
  static const _maxDecimals = 3;

  double get _value => double.tryParse(_input) ?? 0;
  bool get _tooHigh => widget.max != null && _value > widget.max!;

  void _press(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      // The first digit replaces the quantity shown; ⌫ takes its last digit
      // off, so 25 becomes 2 and is not cleared.
      if (_fresh && k != '⌫') _input = '';
      _fresh = false;
      if (k == '⌫') {
        if (_input.isNotEmpty) _input = _input.substring(0, _input.length - 1);
        if (_input.endsWith('.')) _input = _input.substring(0, _input.length - 1);
      } else if (k == '.') {
        if (widget.allowDecimal && !_input.contains('.')) _input = _input.isEmpty ? '0.' : '$_input.';
      } else if (_input.contains('.') && _input.length - _input.indexOf('.') > _maxDecimals) {
        return;
      } else if (_input.length < 9) {
        _input = _input == '0' ? k : '$_input$k';
      }
    });
  }

  void _add(double d) {
    HapticFeedback.selectionClick();
    setState(() {
      _fresh = false;
      final next = _value + d;
      _input = _plain(next);
    });
  }

  static const double _maxKeyHeight = 54;
  static const double _minKeyHeight = 40;

  /// Below this the keys would have to shrink: spacing is given up first, so
  /// the row with the 0 stays in view on short handhelds.
  static const double _roomyHeight = 550;

  Widget _key(BuildContext context, String k, double height) {
    if (k.isEmpty) return SizedBox(height: height);
    final p = context.palette;
    return Material(
      color: p.surfaceAlt,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => _press(k),
        onLongPress: k == '⌫' ? () => setState(() => _input = '') : null,
        child: SizedBox(
          height: height,
          child: Center(
            child: k == '⌫'
                ? Icon(Icons.backspace_outlined, color: p.textSecondary)
                : Text(k, style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w500)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => _content(context, compact: constraints.maxHeight < _roomyHeight),
      );

  Widget _content(BuildContext context, {required bool compact}) {
    final p = context.palette;
    final l = context.l10n;
    final chipTapTarget = compact ? MaterialTapTargetSize.shrinkWrap : null;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, compact ? AppSpace.sm : AppSpace.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: context.text.titleLarge),
          if (widget.subtitle != null) Text(widget.subtitle!, style: context.text.bodySmall),
          const SizedBox(height: AppSpace.md),
          AnimatedContainer(
            duration: AppDurations.fast,
            padding: EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: compact ? AppSpace.xs : AppSpace.md),
            decoration: BoxDecoration(
              color: _tooHigh ? p.dangerSoft : p.surfaceAlt,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: _tooHigh ? p.danger : p.border, width: _tooHigh ? 1.5 : 1),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    _input.isEmpty ? '0' : _input,
                    style: context.text.displaySmall?.copyWith(
                      fontFeatures: AppTheme.tabular,
                      color: _fresh ? p.textTertiary : (_tooHigh ? p.danger : p.textPrimary),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(widget.uom, style: context.text.titleMedium?.copyWith(color: p.textSecondary)),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          if (widget.max != null) ...[
            SizedBox(
              height: 20,
              child: _tooHigh
                  ? Text(l.qtyExceedsMax(Fmt.qty(widget.max!)), style: context.text.bodySmall?.copyWith(color: p.danger))
                  : Text(widget.maxLabel ?? l.qtyMaxHint(Fmt.qty(widget.max!)), style: context.text.bodySmall),
            ),
            const SizedBox(height: AppSpace.xs),
          ],
          Row(
            children: [
              for (final n in const [1, 5, 10, 100]) ...[
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: EdgeInsets.zero,
                      tapTargetSize: chipTapTarget,
                    ),
                    onPressed: () => _add(n * widget.step),
                    child: Text('+$n'),
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
              ],
              if (widget.max != null)
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: EdgeInsets.zero,
                      tapTargetSize: chipTapTarget,
                      foregroundColor: p.accent,
                    ),
                    onPressed: () => setState(() {
                      _fresh = false;
                      _input = _plain(widget.max!);
                    }),
                    child: Text(l.max),
                  ),
                ),
            ],
          ),
          SizedBox(height: compact ? AppSpace.xs : AppSpace.sm),
          // The keypad takes whatever height is left, so the confirm button
          // below always stays on screen on short handheld displays.
          Flexible(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const rows = 4;
                final fit = (constraints.maxHeight - rows * AppSpace.xs) / rows;
                final keyH = fit.isFinite ? fit.clamp(_minKeyHeight, _maxKeyHeight) : _maxKeyHeight;
                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final row in [
                        ['1', '2', '3'],
                        ['4', '5', '6'],
                        ['7', '8', '9'],
                        [widget.allowDecimal ? '.' : '', '0', '⌫'],
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.xs),
                          child: Row(
                            children: [
                              for (final k in row) ...[
                                Expanded(child: _key(context, k, keyH)),
                                if (k != row.last) const SizedBox(width: AppSpace.xs),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          FilledButton.icon(
            onPressed: _tooHigh ? null : () => Navigator.pop(context, _value),
            icon: const Icon(Icons.check_rounded),
            label: Text(l.confirmQuantity),
          ),
        ],
      ),
    );
  }
}

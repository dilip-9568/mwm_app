import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../utilities/context_ext.dart';

class AppSearchField extends StatefulWidget {
  const AppSearchField({super.key, required this.hint, required this.onChanged, this.initial = '', this.autofocus = false});

  final String hint;
  final ValueChanged<String> onChanged;
  final String initial;
  final bool autofocus;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      autofocus: widget.autofocus,
      onChanged: (v) {
        setState(() {});
        widget.onChanged(v);
      },
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: _controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: context.l10n.clear,
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  _controller.clear();
                  setState(() {});
                  widget.onChanged('');
                },
              ),
      ),
    );
  }
}

/// Horizontally scrolling single-select filter chips.
class FilterChipBar<T> extends StatelessWidget {
  const FilterChipBar({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.label,
    this.counts,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpace.md),
  });

  final List<T> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String Function(T) label;
  final Map<T, int>? counts;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: padding,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpace.xs),
        itemBuilder: (context, i) {
          final o = options[i];
          final isSel = o == selected;
          final count = counts?[o];
          return ChoiceChip(
            selected: isSel,
            onSelected: (_) => onSelected(o),
            side: BorderSide(color: isSel ? p.accent.withValues(alpha: 0.4) : p.border),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label(o), style: TextStyle(color: isSel ? p.accent : p.textSecondary)),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$count',
                    style: TextStyle(color: isSel ? p.accent : p.textTertiary, fontWeight: FontWeight.w700),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Icon button that opens a sort menu.
class SortMenuButton<T> extends StatelessWidget {
  const SortMenuButton({super.key, required this.options, required this.selected, required this.onSelected, required this.label});

  final List<T> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String Function(T) label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<T>(
      tooltip: context.l10n.sortBy,
      icon: const Icon(Icons.sort_rounded),
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final o in options)
          PopupMenuItem(
            value: o,
            child: Row(
              children: [
                Expanded(child: Text(label(o))),
                if (o == selected) Icon(Icons.check_rounded, size: 18, color: p.accent),
              ],
            ),
          ),
      ],
    );
  }
}

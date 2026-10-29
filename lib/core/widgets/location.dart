import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/tokens.dart';
import '../../shared/models/location.dart';
import '../../shared/state/data_providers.dart';
import '../utilities/context_ext.dart';
import 'skeleton.dart';

/// Source/destination location card with lock state.
class LocationCard extends ConsumerWidget {
  const LocationCard({
    super.key,
    required this.label,
    required this.location,
    required this.locked,
    required this.onPick,
    this.onToggleLock,
    this.active = false,
    this.icon = Icons.place_rounded,
  });

  final String label;
  final LocationRef? location;
  final bool locked;
  final VoidCallback onPick;
  final VoidCallback? onToggleLock;

  /// Highlights the card that the next location scan will fill.
  final bool active;
  final IconData icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final whs = location == null ? null : ref.watch(warehouseMapProvider)[location!.warehouseCode];
    final borderColor = locked ? p.accent.withValues(alpha: 0.55) : (active ? p.warning : p.border);
    return AnimatedContainer(
      duration: AppDurations.base,
      decoration: BoxDecoration(
        color: locked ? p.accentSoft.withValues(alpha: 0.6) : p.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: active && !locked ? 1.5 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onPick,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.xs, AppSpace.xxs, AppSpace.xs),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 12, color: locked ? p.accent : p.textTertiary),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              label.toUpperCase(),
                              overflow: TextOverflow.ellipsis,
                              style: context.text.labelSmall?.copyWith(color: locked ? p.accent : p.textTertiary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      AnimatedSwitcher(
                        duration: AppDurations.base,
                        child: Text(
                          location?.label ?? context.l10n.scanOrSelect,
                          key: ValueKey(location?.label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: location == null
                              ? context.text.bodyMedium?.copyWith(color: active ? p.warning : p.textTertiary)
                              : context.text.titleMedium?.copyWith(fontFamily: 'monospace', letterSpacing: -0.2),
                        ),
                      ),
                      if (whs != null)
                        Text(
                          '${whs.code} · ${whs.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(fontSize: 11),
                        ),
                    ],
                  ),
                ),
                if (onToggleLock != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: locked ? context.l10n.unlockLocation : context.l10n.lockLocation,
                    onPressed: location == null
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            onToggleLock!();
                          },
                    icon: AnimatedSwitcher(
                      duration: AppDurations.fast,
                      child: Icon(
                        locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                        key: ValueKey(locked),
                        size: 18,
                        color: locked ? p.accent : p.textTertiary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-width bin row under the app bar, after the legacy terminal header:
/// ⊖ is the bin stock leaves, ⊕ the bin it goes into. Both halves always
/// show; a side the workflow does not use (no [onPickFrom]/[onPickTo])
/// stays empty and inactive.
class BinBar extends StatelessWidget {
  const BinBar({
    super.key,
    this.from,
    this.to,
    this.fromLocked = false,
    this.toLocked = false,
    this.onPickFrom,
    this.onPickTo,
    this.onToggleFrom,
    this.onToggleTo,
  });

  final LocationRef? from;
  final LocationRef? to;
  final bool fromLocked;
  final bool toLocked;
  final VoidCallback? onPickFrom;
  final VoidCallback? onPickTo;
  final VoidCallback? onToggleFrom;
  final VoidCallback? onToggleTo;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _BinSlot(
                incoming: false,
                location: from,
                locked: fromLocked,
                onPick: onPickFrom,
                onToggleLock: onToggleFrom,
              ),
            ),
            VerticalDivider(width: 1, color: p.border),
            Expanded(
              child: _BinSlot(
                incoming: true,
                location: to,
                locked: toLocked,
                onPick: onPickTo,
                onToggleLock: onToggleTo,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BinSlot extends ConsumerWidget {
  const _BinSlot({
    required this.incoming,
    required this.location,
    required this.locked,
    required this.onPick,
    required this.onToggleLock,
  });

  final bool incoming;
  final LocationRef? location;
  final bool locked;
  final VoidCallback? onPick;
  final VoidCallback? onToggleLock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l = context.l10n;
    final loc = location;
    final used = onPick != null;
    final whs = loc == null ? null : ref.watch(warehouseMapProvider)[loc.warehouseCode];
    final iconColor = !used ? p.textTertiary.withValues(alpha: 0.6) : (incoming ? p.success : p.danger);

    return AnimatedContainer(
      duration: AppDurations.base,
      color: used && locked && loc != null ? p.accentSoft.withValues(alpha: 0.6) : Colors.transparent,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onPick,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.xs, AppSpace.xxs, AppSpace.xs),
            child: Row(
              children: [
                Icon(incoming ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded, size: 24, color: iconColor),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedSwitcher(
                        duration: AppDurations.base,
                        child: Text(
                          loc?.label ?? (used ? l.scanOrSelect : '—'),
                          key: ValueKey(loc?.label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: loc != null
                              ? context.text.titleMedium?.copyWith(fontFamily: 'monospace', letterSpacing: -0.2)
                              : context.text.bodyMedium?.copyWith(color: used ? p.warning : p.textTertiary),
                        ),
                      ),
                      if (whs != null)
                        Text(
                          '${whs.code} · ${whs.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(fontSize: 11),
                        ),
                    ],
                  ),
                ),
                if (onToggleLock != null && loc != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: locked ? l.unlockLocation : l.lockLocation,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      onToggleLock!();
                    },
                    icon: AnimatedSwitcher(
                      duration: AppDurations.fast,
                      child: Icon(
                        locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                        key: ValueKey(locked),
                        size: 18,
                        color: locked ? p.danger : p.textTertiary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// From → To bar used by transfers; single card for receipt/issue.
class LocationLockBar extends StatelessWidget {
  const LocationLockBar({super.key, this.source, this.target});

  final LocationCard? source;
  final LocationCard? target;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, 0),
      child: Row(
        children: [
          if (source != null) Expanded(child: source!),
          if (source != null && target != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Icons.arrow_forward_rounded, size: 18, color: p.textTertiary),
            ),
          if (target != null) Expanded(child: target!),
        ],
      ),
    );
  }
}

/// Opens the warehouse/bin picker. With [warehouseOnly] only a warehouse
/// is chosen. [fixedWarehouse] restricts the picker to one warehouse.
Future<LocationRef?> showLocationPicker(
  BuildContext context, {
  required String title,
  LocationRef? initial,
  bool warehouseOnly = false,
  String? fixedWarehouse,
  Set<String> highlightBins = const {},
}) {
  return showModalBottomSheet<LocationRef>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _LocationPickerSheet(
      title: title,
      initial: initial,
      warehouseOnly: warehouseOnly,
      fixedWarehouse: fixedWarehouse,
      highlightBins: highlightBins,
    ),
  );
}

class _LocationPickerSheet extends ConsumerStatefulWidget {
  const _LocationPickerSheet({
    required this.title,
    required this.initial,
    required this.warehouseOnly,
    required this.fixedWarehouse,
    required this.highlightBins,
  });

  final String title;
  final LocationRef? initial;
  final bool warehouseOnly;
  final String? fixedWarehouse;
  final Set<String> highlightBins;

  @override
  ConsumerState<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends ConsumerState<_LocationPickerSheet> {
  late String _whs = widget.fixedWarehouse ?? widget.initial?.warehouseCode ?? '01';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final warehouses = ref.watch(warehousesProvider);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: widget.warehouseOnly ? 0.55 : 0.88,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.sm),
            child: Text(widget.title, style: context.text.titleLarge),
          ),
          if (widget.warehouseOnly)
            Expanded(
              child: AsyncValueView(
                value: warehouses,
                data: (list) => ListView(
                  controller: scroll,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                  children: [
                    for (final w in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.xs),
                        child: ListTile(
                          tileColor: widget.initial?.warehouseCode == w.code ? p.accentSoft : p.surfaceAlt,
                          leading: const Icon(Icons.warehouse_rounded),
                          title: Text('${w.code} · ${w.name}'),
                          subtitle: Text('${w.city}, ${w.country}'),
                          trailing: widget.initial?.warehouseCode == w.code
                              ? Icon(Icons.check_circle_rounded, color: p.accent)
                              : const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.pop(context, LocationRef(w.code)),
                        ),
                      ),
                  ],
                ),
              ),
            )
          else ...[
            if (widget.fixedWarehouse == null)
              SizedBox(
                height: 40,
                child: warehouses.when(
                  data: (list) => ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                    children: [
                      for (final w in list)
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpace.xs),
                          child: ChoiceChip(
                            selected: _whs == w.code,
                            onSelected: (_) => setState(() => _whs = w.code),
                            label: Text('${w.code} · ${w.name}'),
                          ),
                        ),
                    ],
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.xs),
              child: TextField(
                onChanged: (v) => setState(() => _query = v.trim().toUpperCase()),
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  hintText: l.searchBins,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                ),
              ),
            ),
            Expanded(child: _bins(scroll)),
          ],
        ],
      ),
    );
  }

  Widget _bins(ScrollController scroll) {
    final p = context.palette;
    final bins = ref.watch(binsProvider(_whs));
    final counts = ref.watch(binItemCountsProvider(_whs)).value ?? const {};
    return AsyncValueView(
      value: bins,
      data: (list) {
        final filtered = list.where((b) => _query.isEmpty || b.code.contains(_query)).toList();
        final zones = <String, List<BinLocation>>{};
        for (final b in filtered) {
          zones.putIfAbsent(b.zone, () => []).add(b);
        }
        return ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.xl),
          children: [
            for (final zone in zones.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm, bottom: AppSpace.xs),
                child: Text(
                  switch (zone.value.first.type) {
                    BinType.receiving => context.l10n.zoneReceiving,
                    BinType.shipping => context.l10n.zoneShipping,
                    _ => context.l10n.zoneLabel(zone.key),
                  }
                      .toUpperCase(),
                  style: context.text.labelSmall,
                ),
              ),
              Wrap(
                spacing: AppSpace.xs,
                runSpacing: AppSpace.xs,
                children: [
                  for (final b in zone.value)
                    _BinChip(
                      bin: b,
                      count: counts[b.code] ?? 0,
                      selected: widget.initial?.binCode == b.code,
                      highlighted: widget.highlightBins.contains(b.code),
                      onTap: () => Navigator.pop(context, LocationRef(b.warehouseCode, b.code)),
                    ),
                ],
              ),
            ],
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpace.xl),
                child: Center(child: Text(context.l10n.noBinsFound, style: TextStyle(color: p.textTertiary))),
              ),
          ],
        );
      },
    );
  }
}

class _BinChip extends StatelessWidget {
  const _BinChip({
    required this.bin,
    required this.count,
    required this.selected,
    required this.highlighted,
    required this.onTap,
  });

  final BinLocation bin;
  final int count;
  final bool selected;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final short = bin.code.substring(bin.warehouseCode.length + 1);
    final bg = selected ? p.accent : (highlighted ? p.successSoft : p.surfaceAlt);
    final fg = selected ? Colors.white : (highlighted ? p.success : p.textPrimary);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: onTap,
        child: Container(
          width: 92,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xs),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: highlighted ? p.success.withValues(alpha: 0.4) : p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(short, style: context.text.labelLarge?.copyWith(color: fg, fontFamily: 'monospace', fontSize: 13)),
              const SizedBox(height: 2),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: count == 0 ? p.borderStrong : (selected ? Colors.white : p.success),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    count == 0 ? context.l10n.binEmpty : context.l10n.binItems(count),
                    style: context.text.bodySmall?.copyWith(
                      fontSize: 10.5,
                      color: selected ? Colors.white70 : p.textTertiary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

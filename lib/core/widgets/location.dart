import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/tokens.dart';
import '../../shared/models/location.dart';
import '../../shared/state/data_providers.dart';
import '../utilities/context_ext.dart';
import 'skeleton.dart';

/// Location strip in the app bar of every scanning screen, after the
/// legacy terminal title view: ⊖ is the bin stock leaves, ⊕ the bin it
/// goes into, then one lock for both. Sides a workflow does not use stay
/// dimmed. While locked (red) every scan books against the shown bins.
class LocationHeader extends StatelessWidget implements PreferredSizeWidget {
  const LocationHeader({
    super.key,
    this.from,
    this.to,
    this.usesFrom = false,
    this.usesTo = false,
    this.locked = false,
    this.onPickFrom,
    this.onPickTo,
    this.onToggleLock,
  });

  final LocationRef? from;
  final LocationRef? to;
  final bool usesFrom;
  final bool usesTo;
  final bool locked;

  /// Null keeps a side fixed (e.g. set by the source document).
  final VoidCallback? onPickFrom;
  final VoidCallback? onPickTo;

  /// Null shows the lock state without letting it change.
  final VoidCallback? onToggleLock;

  static const double height = 50;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final canToggle = onToggleLock != null && (from != null || to != null);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.symmetric(horizontal: BorderSide(color: p.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _BinSlot(incoming: false, used: usesFrom, location: from, locked: locked, onPick: onPickFrom),
          ),
          VerticalDivider(width: 1, color: p.border),
          Expanded(
            child: _BinSlot(incoming: true, used: usesTo, location: to, locked: locked, onPick: onPickTo),
          ),
          VerticalDivider(width: 1, color: p.border),
          AnimatedContainer(
            duration: AppDurations.base,
            width: 48,
            color: locked ? p.dangerSoft : Colors.transparent,
            child: IconButton(
              tooltip: locked ? l.unlockLocation : l.lockLocation,
              onPressed: canToggle
                  ? () {
                      HapticFeedback.selectionClick();
                      onToggleLock!();
                    }
                  : null,
              icon: AnimatedSwitcher(
                duration: AppDurations.fast,
                child: Icon(
                  locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                  key: ValueKey(locked),
                  size: 20,
                  color: locked ? p.danger : p.textTertiary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BinSlot extends ConsumerWidget {
  const _BinSlot({
    required this.incoming,
    required this.used,
    required this.location,
    required this.locked,
    required this.onPick,
  });

  final bool incoming;
  final bool used;
  final LocationRef? location;
  final bool locked;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l = context.l10n;
    final loc = used ? location : null;
    final whs = loc == null ? null : ref.watch(warehouseMapProvider)[loc.warehouseCode];
    final iconColor = !used ? p.textTertiary.withValues(alpha: 0.5) : (incoming ? p.success : p.danger);

    return Semantics(
      label: incoming ? l.to : l.from,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: used ? onPick : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
            child: Row(
              children: [
                Icon(incoming ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded, size: 22, color: iconColor),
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
                              ? context.text.titleSmall?.copyWith(
                                  fontFamily: 'monospace',
                                  letterSpacing: -0.2,
                                  color: locked ? p.danger : p.textPrimary,
                                )
                              : context.text.bodySmall?.copyWith(color: used ? p.warning : p.textTertiary),
                        ),
                      ),
                      if (whs != null)
                        Text(
                          '${whs.code} · ${whs.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(fontSize: 10.5),
                        ),
                    ],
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
        final binless = list.length == 1 && list.first.code == list.first.warehouseCode;
        // Receiving and shipping bins get their own group even when SAP
        // puts them in a storage zone (e.g. 05-A1-S1-L1 in zone A1).
        final zones = <String, List<BinLocation>>{};
        for (final b in filtered) {
          final key = b.type == BinType.receiving || b.type == BinType.shipping ? '#${b.type.name}' : b.zone;
          zones.putIfAbsent(key, () => []).add(b);
        }
        return ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.xl),
          children: [
            if (binless)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
                child: Text(context.l10n.binlessWarehouseHint, style: context.text.bodySmall),
              ),
            for (final zone in zones.entries) ...[
              if (zone.key.isNotEmpty || zone.value.first.type != BinType.storage)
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
    // The full bin code, as SAP and the bin label have it ("MGS10101A"):
    // cutting off the warehouse made bins of different zones look the same.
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
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(bin.code, style: context.text.labelLarge?.copyWith(color: fg, fontFamily: 'monospace', fontSize: 13)),
              ),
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

/// A line's ⊖ From and ⊕ To bins side by side, as on every legacy scan row
/// (ScanRowsView: FromLoc / ToLoc), shown on every page that lists lines.
/// Like the legacy row, the footer is two equal halves: ⊖ always on the
/// left, ⊕ always on the right, so a page that only receives shows its ⊕
/// bin on the right with the left half empty. A side still missing shows
/// [missing] in the warning colour (the legacy orange ⚠).
class LineLocations extends StatelessWidget {
  const LineLocations({
    super.key,
    this.from,
    this.to,
    this.usesFrom = false,
    this.usesTo = false,
    required this.missing,
    this.action,
  });

  final String? from;
  final String? to;
  final bool usesFrom;
  final bool usesTo;
  final String missing;

  /// Shown in the right half of a page without a ⊕ bin.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget side(IconData icon, String? loc) {
      final none = loc == null || loc.isEmpty;
      return Expanded(
        child: Row(
          children: [
            Icon(icon, size: 14, color: none ? p.warning : p.accent),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                none ? missing : loc,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelMedium?.copyWith(
                  color: none ? p.warning : p.textSecondary,
                  fontFamily: none ? null : 'monospace',
                  fontWeight: none ? FontWeight.w600 : null,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      children: [
        usesFrom ? side(Icons.remove_circle_outline_rounded, from) : const Spacer(),
        const SizedBox(width: AppSpace.sm),
        if (usesTo)
          side(Icons.add_circle_outline_rounded, to)
        else
          Expanded(child: Align(alignment: Alignment.centerRight, child: action)),
      ],
    );
  }
}

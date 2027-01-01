import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/modules.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/scanner/barcode_parser.dart';
import '../../core/utilities/context_ext.dart';
import '../../core/utilities/formatters.dart';
import '../../core/utilities/labels.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/item_line_tile.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surfaces.dart';
import '../../l10n/app_localizations.dart';
import '../models/item.dart';
import '../models/location.dart';
import '../models/scan_resolution.dart';
import '../models/stock.dart';
import '../state/data_providers.dart';

String gs1AiName(AppLocalizations l, String ai) {
  if (ai.length == 4 && ai.startsWith('310')) return l.aiNetWeight;
  return switch (ai) {
    '00' => l.aiSscc,
    '01' => l.aiGtin,
    '02' => l.aiContentGtin,
    '10' => l.aiBatch,
    '11' => l.aiProductionDate,
    '15' => l.aiBestBefore,
    '17' => l.aiExpiry,
    '21' => l.aiSerial,
    '30' || '37' => l.aiCount,
    '240' => l.aiAdditionalId,
    '91' => l.aiContainer,
    '92' => l.aiContainerSerial,
    '400' => l.aiCustomerPo,
    _ => 'AI $ai',
  };
}

/// SSCC in groups; a 20-character NVE (with its `00`) as `00` + SSCC.
String formatSscc(String s) => switch (s.length) {
      18 => '${s[0]} ${s.substring(1, 8)} ${s.substring(8, 17)} ${s[17]}',
      20 when s.startsWith('00') => '00 ${formatSscc(s.substring(2))}',
      _ => s,
    };

/// Full breakdown of a resolved scan. Used by Barcode Information and by
/// the information-only scan mode in every workflow.
class ScanResultView extends StatelessWidget {
  const ScanResultView({super.key, required this.result, this.compact = false});
  final ScanResolution result;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final r = result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TypeCard(result: r),
        if (r.item != null) ...[const SizedBox(height: AppSpace.sm), _ItemCard(item: r.item!, result: r)],
        if (r.parsed.elements.isNotEmpty) ...[const SizedBox(height: AppSpace.sm), _Gs1Card(parsed: r.parsed)],
        if (r.pallet != null) ...[const SizedBox(height: AppSpace.sm), _PalletCard(pallet: r.pallet!)],
        if (r.bin != null || r.warehouse != null && r.target == ScanTarget.warehouse) ...[
          const SizedBox(height: AppSpace.sm),
          _LocationCard(location: r.bin != null ? LocationRef(r.bin!.warehouseCode, r.bin!.code) : LocationRef(r.warehouse!.code)),
        ],
        if (r.item != null && !compact) ...[const SizedBox(height: AppSpace.sm), _ItemStockCard(item: r.item!)],
      ],
    );
  }
}

class _TypeCard extends StatelessWidget {
  const _TypeCard({required this.result});
  final ScanResolution result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final r = result;
    final unknown = r.target == ScanTarget.unknown;
    return AppCard(
      borderColor: unknown ? p.danger.withValues(alpha: 0.4) : null,
      child: Row(
        children: [
          IconTile(icon: r.target.icon, tone: unknown ? Tone.danger : Tone.accent, size: 48),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.identifiedAs.toUpperCase(), style: context.text.labelSmall),
                Text(r.target.label(l), style: context.text.titleLarge),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    StatusBadge(label: r.parsed.symbology, tone: Tone.accent, icon: Icons.view_week_rounded),
                    if (r.parsed.checkDigitValid != null)
                      StatusBadge(
                        label: r.parsed.checkDigitValid! ? l.checkDigitOk : l.checkDigitBad,
                        tone: r.parsed.checkDigitValid! ? Tone.success : Tone.danger,
                      ),
                    if (unknown) StatusBadge(label: l.notInMasterData, tone: Tone.danger),
                  ],
                ),
                const SizedBox(height: 6),
                SelectableText(
                  r.parsed.humanReadable,
                  style: context.text.bodySmall?.copyWith(fontFamily: 'monospace', color: p.textPrimary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.result});
  final Item item;
  final ScanResolution result;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final r = result;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CodeText(item.code, color: context.palette.accent, style: context.text.titleSmall),
                    Text(item.description, style: context.text.titleMedium),
                  ],
                ),
              ),
              StatusBadge(label: item.management.label(l), tone: item.management == ItemManagement.none ? Tone.neutral : Tone.info),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          KeyValueRow(label: l.itemGroup, value: item.group),
          KeyValueRow(label: l.uom, value: item.uom),
          KeyValueRow(label: 'GTIN', value: item.gtin, mono: true),
          if (r.parsed.itemIdent != null) KeyValueRow(label: l.itemIdentifier, value: r.parsed.itemIdent!, mono: true),
          if (r.parsed.container != null) KeyValueRow(label: l.aiContainer, value: r.parsed.container!, mono: true),
          if (r.parsed.containerIgnoredBy != null)
            KeyValueRow(label: l.aiContainer, value: l.containerRemovedBy(r.parsed.containerIgnoredBy!)),
          if (r.batch != null) KeyValueRow(label: l.batch, value: r.batch!, mono: true),
          if (r.serial != null) KeyValueRow(label: l.serial, value: r.serial!, mono: true),
          if (r.quantity != null) KeyValueRow(label: l.quantity, value: '${Fmt.qty(r.quantity!)} ${item.uom}'),
          if (r.expiry != null) KeyValueRow(label: l.expiry, value: Fmt.date(r.expiry!)),
          if (r.serialRecord != null)
            KeyValueRow(label: l.currentLocation, value: r.serialRecord!.binCode, mono: true),
          const SizedBox(height: AppSpace.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => context.push(stockInfoPath(item.code)),
              icon: const Icon(Icons.inventory_2_outlined, size: 18),
              label: Text(l.viewStockDetails),
            ),
          ),
        ],
      ),
    );
  }
}

class _Gs1Card extends StatelessWidget {
  const _Gs1Card({required this.parsed});
  final ParsedBarcode parsed;

  String _value(BuildContext context, Gs1Element e) {
    if (const {'11', '15', '17'}.contains(e.ai)) {
      final d = BarcodeParser.parseGs1Date(e.value);
      if (d != null) return '${Fmt.date(d)}  (${e.value})';
    }
    if (e.ai == '00') return formatSscc(e.value);
    return e.value;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: true,
          shape: const Border(),
          leading: Icon(Icons.data_object_rounded, color: p.accent),
          title: Text(l.decodedGs1, style: context.text.titleSmall),
          subtitle: Text(l.aiElementCount(parsed.elements.length), style: context.text.bodySmall),
          childrenPadding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.sm),
          children: [
            for (final e in parsed.elements)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(AppRadius.xs)),
                      child: Text(
                        '(${e.ai})',
                        style: context.text.labelMedium?.copyWith(color: p.accent, fontFamily: 'monospace'),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(gs1AiName(l, e.ai), style: context.text.bodySmall),
                          SelectableText(
                            _value(context, e),
                            style: context.text.bodyMedium?.copyWith(fontFamily: 'monospace', fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PalletCard extends ConsumerWidget {
  const _PalletCard({required this.pallet});
  final Pallet pallet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final catalog = ref.watch(itemsProvider(ItemCodes(pallet.lines.map((x) => x.itemCode)))).value ?? const {};
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconTile(icon: Icons.pallet, tone: Tone.warning),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pallet.isPallet ? l.palletNve : l.boxNve, style: context.text.labelSmall),
                    Text(formatSscc(pallet.sscc), style: context.text.titleMedium?.copyWith(fontFamily: 'monospace')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Text(l.palletContents(pallet.lines.length).toUpperCase(), style: context.text.labelSmall),
          const SizedBox(height: AppSpace.xs),
          for (final line in pallet.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs),
              child: ItemLineTile(
                code: line.itemCode,
                description: catalog[line.itemCode]?.description ?? '',
                chips: [
                  if (line.box != null && line.box != pallet.sscc) LineChip(icon: Icons.inventory_2_outlined, text: line.box!),
                  if (line.batch != null) LineChip(icon: Icons.layers_rounded, text: line.batch!),
                  if (line.serial != null) LineChip(icon: Icons.tag_rounded, text: line.serial!),
                  if (line.expiry != null) LineChip(icon: Icons.event_outlined, text: Fmt.date(line.expiry!)),
                ],
                trailing: Text(
                  '${Fmt.qty(line.quantity)} ${catalog[line.itemCode]?.uom ?? ''}',
                  style: context.text.titleSmall?.copyWith(fontFeatures: AppTheme.tabular),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LocationCard extends ConsumerWidget {
  const _LocationCard({required this.location});
  final LocationRef location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final whs = ref.watch(warehouseMapProvider)[location.warehouseCode];
    final stock = ref.watch(locationStockProvider(location));
    final codes = ItemCodes(stock.value?.map((r) => r.itemCode) ?? const []);
    final catalog = ref.watch(itemsProvider(codes)).value ?? const {};
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(icon: location.hasBin ? Icons.grid_view_rounded : Icons.warehouse_rounded, tone: Tone.info),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(location.label, style: context.text.titleMedium?.copyWith(fontFamily: 'monospace')),
                    if (whs != null) Text('${whs.code} · ${whs.name} · ${whs.city}', style: context.text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          AsyncValueView(
            value: stock,
            loading: const SizedBox(height: 120, child: SkeletonList(count: 2, padding: EdgeInsets.zero)),
            data: (records) {
              final byItem = <String, double>{};
              for (final r in records) {
                byItem[r.itemCode] = (byItem[r.itemCode] ?? 0) + r.quantity;
              }
              if (byItem.isEmpty) return Text(l.locationEmpty, style: context.text.bodySmall);
              final entries = byItem.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l.locationContents(entries.length).toUpperCase(), style: context.text.labelSmall),
                  const SizedBox(height: AppSpace.xs),
                  for (final e in entries.take(12))
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.xs),
                      child: ItemLineTile(
                        code: e.key,
                        description: catalog[e.key]?.description ?? '',
                        onTap: () => context.push(stockInfoPath(e.key)),
                        trailing: Text(
                          '${Fmt.qty(e.value)} ${catalog[e.key]?.uom ?? ''}',
                          style: context.text.titleSmall?.copyWith(fontFeatures: AppTheme.tabular),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ItemStockCard extends ConsumerWidget {
  const _ItemStockCard({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final p = context.palette;
    final summary = ref.watch(itemSummaryProvider(item.code));
    final stock = ref.watch(itemStockProvider(item.code));
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.stockOverview.toUpperCase(), style: context.text.labelSmall),
          const SizedBox(height: AppSpace.sm),
          summary.when(
            data: (s) => Row(
              children: [
                Expanded(child: Metric(value: Fmt.qty(s.onHand), label: l.onHand)),
                Expanded(child: Metric(value: Fmt.qty(s.committed), label: l.committed)),
                Expanded(
                  child: Metric(
                    value: Fmt.qty(s.available),
                    label: l.available,
                    color: s.available < item.reorderLevel ? p.danger : p.success,
                  ),
                ),
              ],
            ),
            loading: () => const SkeletonBox(height: 40),
            error: (_, _) => const SizedBox.shrink(),
          ),
          const SizedBox(height: AppSpace.sm),
          stock.when(
            data: (records) => Column(
              children: [
                for (final r in records.take(6))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(Icons.place_outlined, size: 15, color: p.textTertiary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(r.binCode, style: context.text.labelMedium?.copyWith(fontFamily: 'monospace', color: p.textPrimary)),
                              if (r.batch != null) LineChip(icon: Icons.layers_rounded, text: r.batch!),
                              if (r.serial != null) LineChip(icon: Icons.tag_rounded, text: r.serial!),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Text(Fmt.qty(r.quantity), style: context.text.titleSmall?.copyWith(fontFeatures: AppTheme.tabular)),
                      ],
                    ),
                  ),
                if (records.length > 6)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(l.moreLocations(records.length - 6), style: context.text.bodySmall),
                  ),
              ],
            ),
            loading: () => const SkeletonBox(height: 60),
            error: (_, _) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet wrapper for information-only scans.
Future<void> showScanInfoSheet(BuildContext context, ScanResolution result) {
  return showAppSheet<void>(
    context,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.xl),
        children: [
          Row(
            children: [
              Expanded(child: Text(context.l10n.scanInformation, style: context.text.titleLarge)),
              StatusBadge(label: context.l10n.infoMode, tone: Tone.info, icon: Icons.info_outline_rounded),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          ScanResultView(result: result),
        ],
      ),
    ),
  );
}

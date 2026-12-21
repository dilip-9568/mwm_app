import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/document_card.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/location.dart';
import '../../../core/widgets/posting.dart';
import '../../../core/widgets/quantity.dart';
import '../../../core/widgets/scan/function_keys.dart';
import '../../../core/widgets/scan/scan_indicator.dart';
import '../../../core/widgets/scan/scan_panel.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/location.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../application/transfer_from_request_controller.dart';

/// Stock transfer (OWTR) based on an inventory transfer request (OWTQ).
class TransferFromRequestPage extends ConsumerStatefulWidget {
  const TransferFromRequestPage({super.key, required this.docEntry});
  final int docEntry;

  @override
  ConsumerState<TransferFromRequestPage> createState() => _TransferFromRequestPageState();
}

class _TransferFromRequestPageState extends ConsumerState<TransferFromRequestPage> {
  final _scanKey = GlobalKey<ScanPanelState>();

  TransferFromRequestController get _ctrl => ref.read(transferFromRequestProvider(widget.docEntry).notifier);

  Future<void> _pickDestination(TfrState s) async {
    final loc = await showLocationPicker(
      context,
      title: context.l10n.selectTarget,
      initial: s.destination,
      fixedWarehouse: s.request.toWarehouse,
    );
    if (loc != null) _ctrl.setDestination(loc);
  }

  Future<void> _pickSource(TfrState s, TransferRequestLine line) async {
    final stock = await ref.read(itemStockProvider(line.itemCode).future);
    if (!mounted) return;
    final loc = await showLocationPicker(
      context,
      title: context.l10n.changeSourceBin,
      initial: LocationRef(s.request.fromWarehouse, s.sourceBins[line.lineNum]),
      fixedWarehouse: s.request.fromWarehouse,
      highlightBins: {for (final r in stock) r.binCode},
    );
    if (loc?.binCode != null) await _ctrl.setSourceBin(line.lineNum, loc!.binCode!);
  }

  Future<void> _removeAll() async {
    if (await confirmRemoveAll(context)) _ctrl.clearAll();
    _scanKey.currentState?.focus();
  }

  Future<void> _removeSelected(TfrState s) async {
    final line = s.request.lines.where((x) => x.lineNum == s.selected).firstOrNull;
    if (line == null) return;
    if (await confirmRemoveSelected(context, line.itemCode)) _ctrl.setQty(line.lineNum, 0);
    _scanKey.currentState?.focus();
  }

  Future<void> _preview(TfrState s) async {
    final l = context.l10n;
    final whs = ref.read(warehouseMapProvider);
    await showTransactionReview(
      context,
      TransactionReviewPage(
        title: l.moduleTransferFromRequest,
        object: SapObject.stockTransfer,
        issues: _ctrl.validate(),
        facts: [
          ReviewFact(l.baseDocument, Fmt.doc(SapObject.transferRequest, s.request.docNum), icon: Icons.link_rounded, mono: true),
          ReviewFact(l.from, '${s.request.fromWarehouse} · ${whs[s.request.fromWarehouse]?.name ?? ''}', icon: Icons.logout_rounded),
          ReviewFact(l.to, s.destination.label, icon: Icons.login_rounded, mono: true),
          ReviewFact(l.postedBy, ref.read(currentUserNameProvider), icon: Icons.person_outline_rounded),
        ],
        lines: [
          for (final line in s.openLines)
            if (s.qtyOf(line.lineNum) > 0)
              ReviewLine(
                code: line.itemCode,
                description: s.items[line.itemCode]?.description ?? '',
                quantity: s.qtyOf(line.lineNum),
                uom: s.items[line.itemCode]?.uom ?? '',
                footer: LineLocations(
                  usesFrom: true,
                  usesTo: true,
                  from: s.sourceBins[line.lineNum],
                  to: s.destination.label,
                  missing: l.noStock,
                ),
              ),
        ],
        returnTo: '/transfer-from-request',
        onPost: _ctrl.post,
      ),
    );
    if (mounted) _scanKey.currentState?.focus();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final async = ref.watch(transferFromRequestProvider(widget.docEntry));
    final whs = ref.watch(warehouseMapProvider);
    final s = async.value;

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnLocation, Icons.place_rounded, s == null ? null : () => _pickDestination(s)),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnPreview, Icons.fact_check_rounded,
          s == null || s.activeLines == 0 ? null : () => _preview(s)),
      FnKey(LogicalKeyboardKey.delete, 'Del', l.fnClearLine, Icons.backspace_outlined,
          s?.selected == null ? null : () => _ctrl.setQty(s!.selected!, 0)),
    ];

    return FunctionKeyScope(
      keys: keys,
      allowDelete: () => _scanKey.currentState?.isFieldEmpty ?? true,
      child: WorkflowScaffold(
        title: l.moduleTransferFromRequest,
        object: SapObject.stockTransfer,
        subtitle: s == null ? null : Fmt.doc(SapObject.transferRequest, s.request.docNum),
        actions: const [ScanIndicator()],
        header: s == null
            ? null
            : LocationHeader(
                // Source bins come per line from the request; ⊖ follows the selected line.
                from: LocationRef(s.request.fromWarehouse, s.selected == null ? null : s.sourceBins[s.selected]),
                to: s.destination,
                usesFrom: true,
                usesTo: true,
                locked: s.destinationLocked,
                onPickFrom: s.selected == null
                    ? null
                    : () => _pickSource(s, s.request.lines.firstWhere((x) => x.lineNum == s.selected)),
                onPickTo: () => _pickDestination(s),
                onToggleLock: _ctrl.toggleLock,
              ),
        body: AsyncValueView(
          value: async,
          onRetry: () => ref.invalidate(transferFromRequestProvider(widget.docEntry)),
          data: (s) => CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: DocumentHeader(
                  object: SapObject.transferRequest,
                  docNum: s.request.docNum,
                  title: '${whs[s.request.fromWarehouse]?.name ?? s.request.fromWarehouse} → ${whs[s.request.toWarehouse]?.name ?? s.request.toWarehouse}',
                  subtitle: s.request.remarks.isEmpty ? s.request.requester : '${s.request.remarks} · ${s.request.requester}',
                  progress: s.request.progress,
                  badges: [DueBadge(due: s.request.dueDate)],
                  meta: [(Icons.format_list_bulleted_rounded, l.linesCount(s.openLines.length))],
                ),
              ),
              SliverToBoxAdapter(
                child: ScanPanel(key: _scanKey, onScan: _ctrl.handleScan, notice: s.notice),
              ),
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: l.requestLines,
                  count: s.openLines.length,
                  trailing: TextButton.icon(
                    onPressed: _ctrl.fillAll,
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                    label: Text(l.fillAvailable),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.lg),
                sliver: SliverList.builder(
                  itemCount: s.openLines.length,
                  itemBuilder: (_, i) {
                    final line = s.openLines[i];
                    final now = s.qtyOf(line.lineNum);
                    final avail = s.available[line.lineNum] ?? 0;
                    final complete = now >= line.openQty;
                    final item = s.items[line.itemCode];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.xs),
                      child: ItemLineTile(
                        code: line.itemCode,
                        description: item?.description ?? '',
                        selected: s.selected == line.lineNum,
                        statusColor: complete ? p.success : (now > 0 ? p.warning : null),
                        onTap: () => _ctrl.select(line.lineNum),
                        onLongPress: () => _pickSource(s, line),
                        // ⊖ the source bin (tap to choose another), ⊕ the
                        // destination, as on the legacy scan rows.
                        footer: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _pickSource(s, line),
                          child: LineLocations(
                            usesFrom: true,
                            usesTo: true,
                            from: s.sourceBins[line.lineNum],
                            to: s.destination.label,
                            missing: l.noStock,
                          ),
                        ),
                        chips: [
                          LineChip(
                            icon: Icons.inventory_2_outlined,
                            text: l.availableShort(Fmt.qty(avail)),
                            tone: avail < line.openQty ? Tone.warning : Tone.neutral,
                          ),
                          LineChip(icon: Icons.pending_outlined, text: l.openQty(Fmt.qty(line.openQty))),
                        ],
                        trailing: QuantityStepper(
                          value: now,
                          step: s.stepOf(line.lineNum),
                          max: min(line.openQty, avail),
                          onChanged: (q) => _ctrl.setQty(line.lineNum, q),
                          onTapValue: () async {
                            final q = await showQuantityKeypad(
                              context,
                              title: line.itemCode,
                              subtitle: item?.description,
                              initial: now,
                              max: min(line.openQty, avail),
                              uom: item?.uom ?? '',
                              allowDecimal: !(item?.isSerial ?? false),
                              step: s.stepOf(line.lineNum),
                            );
                            if (q != null) _ctrl.setQty(line.lineNum, q);
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        bottomBar: s == null
            ? null
            : ScanActionBar(
                keys: keys,
                summary: l.transferringNow(Fmt.qty(s.totalNow)),
                detail: l.linesCount(s.activeLines),
                saveTooltip: l.previewTransfer,
                onSave: s.activeLines == 0 ? null : () => _preview(s),
                onRemoveAll: s.activeLines == 0 ? null : _removeAll,
                onRemoveSelected: s.selected != null && s.qtyOf(s.selected!) > 0 ? () => _removeSelected(s) : null,
              ),
      ),
    );
  }
}

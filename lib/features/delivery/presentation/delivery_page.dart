import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/mock_data/demo_barcodes.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/document_card.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/item_line_tile.dart';
import '../../../core/widgets/location.dart';
import '../../../core/widgets/posting.dart';
import '../../../core/widgets/scan/function_keys.dart';
import '../../../core/widgets/scan/scan_indicator.dart';
import '../../../core/widgets/scan/scan_panel.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/documents.dart';
import '../../../shared/models/location.dart';
import '../../../shared/state/session_controller.dart';
import '../application/delivery_controller.dart';

/// Review pre-filled pick list items and post the delivery (ODLN).
class DeliveryPage extends ConsumerStatefulWidget {
  const DeliveryPage({super.key, required this.absEntry});
  final int absEntry;

  @override
  ConsumerState<DeliveryPage> createState() => _DeliveryPageState();
}

class _DeliveryPageState extends ConsumerState<DeliveryPage> {
  final _scanKey = GlobalKey<ScanPanelState>();

  DeliveryController get _ctrl => ref.read(deliveryControllerProvider(widget.absEntry).notifier);

  List<DemoBarcode> _demo(DemoBarcodes d, DeliveryState s) => [
        for (final l in s.deliverLines.where((l) => !s.verified.contains(l.lineNum)))
          l.serials.isNotEmpty ? d.gs1(l.itemCode, serial: l.serials.first) : d.gs1(l.itemCode, batch: l.batch),
        d.item('TOL-9002'),
        d.invalid,
      ];

  Future<void> _removeAll() async {
    if (await confirmRemoveAll(context)) _ctrl.unverifyAll();
    _scanKey.currentState?.focus();
  }

  Future<void> _removeSelected(DeliveryState s) async {
    final line = s.pickList.lines.where((x) => x.lineNum == s.selected).firstOrNull;
    if (line == null) return;
    if (await confirmRemoveSelected(context, line.itemCode)) _ctrl.unverify(line.lineNum);
    _scanKey.currentState?.focus();
  }

  Future<void> _review(DeliveryState s) async {
    final l = context.l10n;
    final pl = s.pickList;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TransactionReviewPage(
        title: l.moduleDelivery,
        object: SapObject.delivery,
        issues: _ctrl.validate(),
        postLabel: l.postDelivery,
        facts: [
          ReviewFact(l.customer, pl.customer.name, icon: Icons.business_rounded),
          ReviewFact(l.shipTo, pl.shipTo, icon: Icons.location_on_outlined),
          ReviewFact(l.salesOrder, Fmt.doc(SapObject.salesOrder, pl.salesOrderNum), icon: Icons.link_rounded, mono: true),
          if (pl.reserveInvoiceNum != null)
            ReviewFact(l.docReserveInvoice, Fmt.doc(SapObject.reserveInvoice, pl.reserveInvoiceNum!), icon: Icons.receipt_long_rounded, mono: true),
          ReviewFact(l.postedBy, ref.read(currentUserNameProvider), icon: Icons.person_outline_rounded),
        ],
        lines: [
          for (final line in s.deliverLines)
            ReviewLine(
              code: line.itemCode,
              description: s.items[line.itemCode]?.description ?? '',
              quantity: line.pickedQty,
              uom: s.items[line.itemCode]?.uom ?? '',
              chips: [
                LineChip(icon: Icons.place_outlined, text: line.binCode),
                if (line.batch != null) LineChip(icon: Icons.layers_rounded, text: line.batch!),
                for (final serial in line.serials) LineChip(icon: Icons.tag_rounded, text: serial),
              ],
            ),
        ],
        onPost: _ctrl.post,
      ),
    ));
    if (mounted) _scanKey.currentState?.focus();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final async = ref.watch(deliveryControllerProvider(widget.absEntry));
    final demo = ref.watch(demoBarcodesProvider);
    final s = async.value;
    final delivered = s?.pickList.delivered ?? false;

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnVerifyAll, Icons.done_all_rounded, s == null || delivered ? null : _ctrl.verifyAll),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.demoScan()),
      FnKey(LogicalKeyboardKey.f3, 'F3', l.fnReview, Icons.fact_check_rounded, s == null || delivered ? null : () => _review(s)),
    ];

    return FunctionKeyScope(
      keys: keys,
      child: WorkflowScaffold(
        title: l.moduleDelivery,
        object: SapObject.delivery,
        subtitle: s == null ? null : Fmt.doc(SapObject.pickList, s.pickList.absEntry),
        actions: const [ScanIndicator()],
        // Goods leave the pick list's warehouse; fixed by the document.
        header: s == null ? null : LocationHeader(from: LocationRef(s.pickList.warehouseCode), usesFrom: true, locked: true),
        body: AsyncValueView(
          value: async,
          onRetry: () => ref.invalidate(deliveryControllerProvider(widget.absEntry)),
          data: (s) {
            final pl = s.pickList;
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: DocumentHeader(
                    object: SapObject.salesOrder,
                    docNum: pl.salesOrderNum,
                    title: pl.customer.name,
                    subtitle: pl.shipTo,
                    progress: s.deliverLines.isEmpty ? 0 : s.verified.length / s.deliverLines.length,
                    meta: [
                      (Icons.playlist_add_check_rounded, Fmt.doc(SapObject.pickList, pl.absEntry)),
                      if (pl.reserveInvoiceNum != null)
                        (Icons.receipt_long_outlined, Fmt.doc(SapObject.reserveInvoice, pl.reserveInvoiceNum!)),
                      (Icons.warehouse_outlined, pl.warehouseCode),
                    ],
                  ),
                ),
                if (delivered)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
                      child: InfoBanner(
                        title: l.deliveredTitle,
                        message: l.deliveredMessage(Fmt.doc(SapObject.delivery, pl.deliveryNum ?? 0)),
                        tone: Tone.success,
                        icon: Icons.local_shipping_rounded,
                        action: TextButton(onPressed: () => context.pop(), child: Text(l.back)),
                      ),
                    ),
                  )
                else ...[
                  if (pl.status == PickStatus.partiallyPicked)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
                        child: InfoBanner(message: l.partialDeliveryHint, tone: Tone.warning),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: ScanPanel(
                      key: _scanKey,
                      onScan: _ctrl.handleScan,
                      demoBarcodes: _demo(demo, s),
                      notice: s.notice,
                      hint: l.scanToVerify,
                    ),
                  ),
                ],
                SliverToBoxAdapter(
                  child: SectionHeader(
                    title: l.deliveryLines,
                    count: s.deliverLines.length,
                    trailing: delivered
                        ? null
                        : TextButton.icon(
                            onPressed: _ctrl.verifyAll,
                            icon: const Icon(Icons.done_all_rounded, size: 18),
                            label: Text(l.verifyAll),
                          ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.lg),
                  sliver: SliverList.builder(
                    itemCount: pl.lines.length,
                    itemBuilder: (_, i) {
                      final line = pl.lines[i];
                      final verified = s.verified.contains(line.lineNum);
                      final skip = line.pickedQty <= 0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.xs),
                        child: ItemLineTile(
                          code: line.itemCode,
                          description: s.items[line.itemCode]?.description ?? '',
                          dimmed: skip,
                          selected: !delivered && s.selected == line.lineNum,
                          statusColor: skip ? p.borderStrong : (verified ? p.success : p.warning),
                          onTap: skip || delivered ? null : () => _ctrl.toggle(line.lineNum),
                          leading: Checkbox(
                            value: verified || delivered,
                            onChanged: skip || delivered ? null : (_) => _ctrl.toggle(line.lineNum),
                          ),
                          chips: [
                            LineChip(icon: Icons.place_outlined, text: line.binCode),
                            if (line.batch != null) LineChip(icon: Icons.layers_rounded, text: line.batch!),
                            for (final serial in line.serials) LineChip(icon: Icons.tag_rounded, text: serial),
                            if (line.pickedQty < line.requiredQty)
                              LineChip(
                                icon: Icons.warning_amber_rounded,
                                text: l.shortQty(Fmt.qty(line.requiredQty - line.pickedQty)),
                                tone: Tone.warning,
                              ),
                          ],
                          trailing: QtyProgressText(
                            done: Fmt.qty(line.pickedQty),
                            total: Fmt.qty(line.requiredQty),
                            uom: s.items[line.itemCode]?.uom ?? '',
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
        bottomBar: s == null || delivered
            ? null
            : ScanActionBar(
                keys: keys,
                summary: l.verifiedCount(s.verified.length, s.deliverLines.length),
                detail: l.totalUnits(Fmt.qty(s.quantity)),
                saveTooltip: l.reviewDelivery,
                onSave: () {
                  if (!s.allVerified) {
                    showToast(context, l.verifyBeforePosting, tone: Tone.warning);
                  }
                  _review(s);
                },
                onRemoveAll: s.verified.isEmpty ? null : _removeAll,
                onRemoveSelected: s.selected != null && s.verified.contains(s.selected) ? () => _removeSelected(s) : null,
              ),
      ),
    );
  }
}

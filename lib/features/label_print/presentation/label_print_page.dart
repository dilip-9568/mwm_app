import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/printing/item_label.dart';
import '../../../core/printing/label_drawing.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/quantity.dart';
import '../../../core/widgets/scan/function_keys.dart';
import '../../../core/widgets/scan/scan_panel.dart';
import '../../../core/widgets/search_filter.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/models/item.dart';
import '../../../shared/models/label_printing.dart';
import '../../../shared/models/stock.dart';
import '../../../shared/repositories/label_print_repository.dart';
import '../../../shared/state/data_providers.dart';
import '../application/label_print_controller.dart';
import 'widgets/label_preview.dart';

/// Print item labels (GS1 DataMatrix) for Item · Batch · Quantity · Expiry,
/// like the SAP B1 label add-on. Fields come from a scan, the item list or
/// the batch master; the label goes straight to a network printer.
class LabelPrintPage extends ConsumerStatefulWidget {
  const LabelPrintPage({super.key});

  @override
  ConsumerState<LabelPrintPage> createState() => _LabelPrintPageState();
}

class _LabelPrintPageState extends ConsumerState<LabelPrintPage> {
  final _scanKey = GlobalKey<ScanPanelState>();
  final _batch = TextEditingController();
  final _qty = TextEditingController();
  final _expiry = TextEditingController();

  /// Field errors show only after a print attempt, not while typing.
  bool _attempted = false;

  @override
  void initState() {
    super.initState();
    _syncFields(ref.read(labelPrintProvider));
  }

  @override
  void dispose() {
    _batch.dispose();
    _qty.dispose();
    _expiry.dispose();
    super.dispose();
  }

  void _syncFields(LabelPrintState s) {
    void set(TextEditingController c, String v) {
      if (c.text != v) c.value = TextEditingValue(text: v, selection: TextSelection.collapsed(offset: v.length));
    }

    set(_batch, s.batch);
    set(_qty, s.qtyText);
    set(_expiry, s.expiryText);
  }

  Future<void> _print() async {
    final l = context.l10n;
    final s = ref.read(labelPrintProvider);
    if (!s.canPrint) {
      setState(() => _attempted = true);
      if (s.issues.isNotEmpty) {
        showToast(context, _issueText(l, s.issues.first, s.item), tone: Tone.warning);
      } else if (s.expiryInvalid) {
        showToast(context, l.labelExpiryInvalid, tone: Tone.warning);
      }
      return;
    }
    final outcome = await ref.read(labelPrintProvider.notifier).print(_content(l, s.item!, s.label!));
    if (!mounted) return;
    switch (outcome) {
      case PrintDone(:final job):
        setState(() => _attempted = false);
        showToast(context, l.labelPrinted(job.copies, job.printer.name), tone: Tone.success);
      case PrintFailed(:final printer, failure: PrintFailure.unreachable):
        showToast(context, l.labelPrintFailed(printer.name), tone: Tone.danger);
      case PrintFailed(:final printer, failure: PrintFailure.interrupted):
        showToast(context, l.labelPrintInterrupted(printer.name),
            tone: Tone.danger, duration: const Duration(seconds: 6));
      case PrintBlocked():
        showToast(context, l.labelNoPrinter, tone: Tone.warning);
    }
  }

  static LabelContent _content(AppLocalizations l, Item item, ItemLabel label) => LabelContent(
        label: label,
        description: item.description,
        uom: item.uom,
        batchCaption: l.batch,
        quantityCaption: l.quantity,
        expiryCaption: l.expiry,
      );

  Future<void> _pickItem() async {
    final item = await showModalBottomSheet<Item>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _ItemPickerSheet(),
    );
    if (item != null) ref.read(labelPrintProvider.notifier).selectItem(item);
  }

  Future<void> _pickBatch(Item item) async {
    final ctrl = ref.read(labelPrintProvider.notifier);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BatchPickerSheet(item: item, selected: ref.read(labelPrintProvider).batch, onPick: ctrl.selectBatch),
    );
  }

  Future<void> _pickDate(DateTime? current) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final d = await showDatePicker(
      context: context,
      initialDate: current ?? today.add(const Duration(days: 365)),
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(2099, 12, 31),
    );
    if (d != null) ref.read(labelPrintProvider.notifier).setExpiry(d);
  }

  Future<void> _pickPrinter() async {
    final printer = await showModalBottomSheet<LabelPrinter>(
      context: context,
      useSafeArea: true,
      builder: (_) => const _PrinterSheet(),
    );
    if (printer != null) await chooseLabelPrinter(ref, printer);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = ref.watch(labelPrintProvider);
    final ctrl = ref.read(labelPrintProvider.notifier);
    final printer = ref.watch(selectedLabelPrinterProvider);
    ref.listen(labelPrintProvider.select((s) => s.revision), (_, _) {
      _syncFields(ref.read(labelPrintProvider));
      setState(() => _attempted = false);
    });

    final item = s.item;
    final label = s.label;
    final issues = _attempted ? s.issues : const <LabelIssue>[];
    String? qtyError;
    for (final i in issues) {
      if (i == LabelIssue.qtyNotPositive || i == LabelIssue.qtyNotWhole || i == LabelIssue.qtyTooLarge) {
        qtyError = _issueText(l, i, item);
      }
    }
    final batchError = issues.contains(LabelIssue.batchRequired)
        ? _issueText(l, LabelIssue.batchRequired, item)
        : issues.contains(LabelIssue.batchTooLong)
            ? _issueText(l, LabelIssue.batchTooLong, item)
            : null;
    final expiry = s.expiry;
    final canSubmit = item != null && printer != null && !s.printing;

    final keys = [
      FnKey(LogicalKeyboardKey.f1, 'F1', l.fnPrint, Icons.print_rounded, canSubmit ? _print : null),
      FnKey(LogicalKeyboardKey.f2, 'F2', l.fnScan, Icons.sensors_rounded, () => _scanKey.currentState?.scan()),
    ];

    return FunctionKeyScope(
      keys: keys,
      child: WorkflowScaffold(
        title: l.moduleLabelPrint,
        subtitle: l.moduleLabelPrintSub,
        actions: [
          IconButton(
            tooltip: l.clear,
            onPressed: item == null ? null : ctrl.clear,
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
        bottomBar: BottomActionBar(
          top: FunctionKeyBar(keys: keys),
          child: FilledButton.icon(
            key: const ValueKey('label-print'),
            onPressed: canSubmit ? _print : null,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: s.printing
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                : const Icon(Icons.print_rounded),
            label: Text(l.labelPrintAction(s.copies)),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: AppSpace.xxl),
          children: [
            ScanPanel(
              key: _scanKey,
              onScan: ctrl.lookup,
              notice: s.notice,
              hint: l.labelPrintHint,
            ),
            SectionHeader(title: l.labelData),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ItemField(item: item, onTap: _pickItem, error: issues.contains(LabelIssue.itemMissing)),
                    const SizedBox(height: AppSpace.sm),
                    TextField(
                      key: const ValueKey('label-batch'),
                      controller: _batch,
                      enabled: item?.isBatch ?? false,
                      onChanged: ctrl.setBatch,
                      maxLength: ItemLabel.maxBatch,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(fontFamily: 'monospace'),
                      decoration: InputDecoration(
                        labelText: l.batch,
                        hintText: item != null && !item.isBatch ? l.labelNotBatchManaged : l.batchHint,
                        floatingLabelBehavior:
                            item != null && !item.isBatch ? FloatingLabelBehavior.always : null,
                        counterText: '',
                        errorText: batchError,
                        suffixIcon: IconButton(
                          tooltip: l.labelBatchMaster,
                          onPressed: item != null && item.isBatch ? () => _pickBatch(item) : null,
                          icon: const Icon(Icons.list_alt_rounded),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('label-qty'),
                            controller: _qty,
                            enabled: item != null,
                            onChanged: ctrl.setQuantity,
                            keyboardType: TextInputType.numberWithOptions(
                                decimal: item == null || LabelPrintState.isWeightItem(item)),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: l.quantity,
                              suffixText: item?.uom,
                              errorText: qtyError,
                              errorMaxLines: 2,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('label-expiry'),
                            controller: _expiry,
                            enabled: item != null,
                            onChanged: ctrl.setExpiryText,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            style: const TextStyle(fontFamily: 'monospace'),
                            decoration: InputDecoration(
                              labelText: l.labelExpiryField,
                              hintText: 'YYMMDD',
                              helperText: expiry == null ? null : Fmt.date(expiry),
                              errorText: s.expiryInvalid ? l.labelExpiryInvalid : null,
                              errorMaxLines: 2,
                              suffixIcon: IconButton(
                                tooltip: l.labelPickDate,
                                onPressed: item == null ? null : () => _pickDate(expiry),
                                icon: const Icon(Icons.event_rounded),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SectionHeader(title: l.labelPrinter),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
              child: AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _PrinterTile(printer: printer, onTap: _pickPrinter),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.sm, AppSpace.xs),
                      child: Row(
                        children: [
                          Expanded(child: Text(l.labelCopies, style: context.text.bodyMedium)),
                          QuantityStepper(
                            value: s.copies.toDouble(),
                            min: 1,
                            max: 99,
                            onChanged: (v) => ctrl.setCopies(v.round()),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SectionHeader(title: l.labelPreview),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
              child: item == null || label == null
                  ? AppCard(
                      child: EmptyState(
                        compact: true,
                        icon: Icons.qr_code_2_rounded,
                        title: l.labelPreview,
                        message: l.labelPreviewEmpty,
                      ),
                    )
                  : LabelPreview(
                      drawing: LabelDrawing(
                        content: _content(l, item, label),
                        widthMm: printer?.widthMm ?? LabelPrinter.defaultWidthMm,
                        heightMm: printer?.heightMm ?? LabelPrinter.defaultHeightMm,
                        dotsPerMm: printer?.dotsPerMm ?? 8,
                      ),
                    ),
            ),
            if (s.lastJob case final job?)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
                child: Text(
                  l.labelLastJob(job.printer.name, Fmt.time(job.submittedAt)),
                  style: context.text.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _issueText(AppLocalizations l, LabelIssue i, Item? item) => switch (i) {
      LabelIssue.itemMissing => l.labelIssueItemMissing,
      LabelIssue.itemCodeTooLong => l.labelIssueItemCodeTooLong,
      LabelIssue.batchRequired => l.labelIssueBatchRequired(item?.code ?? ''),
      LabelIssue.batchTooLong => l.labelIssueBatchTooLong,
      LabelIssue.qtyNotPositive => l.labelIssueQtyNotPositive,
      LabelIssue.qtyNotWhole => l.labelIssueQtyNotWhole,
      LabelIssue.qtyTooLarge => l.labelIssueQtyTooLarge,
    };

class _ItemField extends StatelessWidget {
  const _ItemField({required this.item, required this.onTap, required this.error});
  final Item? item;
  final VoidCallback onTap;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final i = item;
    return InputDecorator(
      isEmpty: false,
      decoration: InputDecoration(
        labelText: l.labelItem,
        errorText: error ? l.labelIssueItemMissing : null,
        suffixIcon: const Icon(Icons.search_rounded),
        contentPadding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
      ),
      child: InkWell(
        key: const ValueKey('label-item'),
        onTap: onTap,
        child: i == null
            ? Text(l.labelSelectItem, style: context.text.bodyLarge?.copyWith(color: context.palette.textTertiary))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  CodeText(i.code, style: context.text.titleSmall, color: context.palette.textPrimary),
                  Text(i.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                ],
              ),
      ),
    );
  }
}

class _PrinterTile extends StatelessWidget {
  const _PrinterTile({required this.printer, required this.onTap});
  final LabelPrinter? printer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = printer;
    return ListTile(
      key: const ValueKey('label-printer'),
      onTap: onTap,
      leading: const IconTile(icon: Icons.print_rounded, size: 36),
      title: Text(p?.name ?? l.labelNoPrinter, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(p == null ? l.labelNoPrinterHint : _printerDetails(l, p, p.labelSize),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right_rounded),
    );
  }
}

String _printerDetails(AppLocalizations l, LabelPrinter p, String last) =>
    [p.brand.label, if (p.warehouseCode.isNotEmpty) '${l.warehouse} ${p.warehouseCode}', last].join(' · ');

class _PrinterSheet extends ConsumerWidget {
  const _PrinterSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final printers = ref.watch(labelPrintersProvider);
    final selected = ref.watch(selectedLabelPrinterProvider);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: l.labelSelectPrinter),
          if (printers.isEmpty)
            EmptyState(
              icon: Icons.print_disabled_rounded,
              title: l.labelNoPrinter,
              message: l.labelNoPrinterHint,
              compact: true,
            ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final p in printers)
                  ListTile(
                    onTap: () => Navigator.pop(context, p),
                    leading: IconTile(
                        icon: Icons.print_rounded, size: 36, tone: p.id == selected?.id ? Tone.accent : Tone.neutral),
                    title: Text(p.name),
                    subtitle: Text(_printerDetails(l, p, p.address)),
                    trailing: IconButton(
                      key: ValueKey('printer-edit-${p.id}'),
                      tooltip: l.labelEditPrinter,
                      onPressed: () => context.push('/label-print/printer?id=${Uri.encodeQueryComponent(p.id)}'),
                      icon: const Icon(Icons.edit_rounded),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
            child: OutlinedButton.icon(
              key: const ValueKey('printer-add'),
              onPressed: () => context.push('/label-print/printer'),
              icon: const Icon(Icons.add_rounded),
              label: Text(l.labelAddPrinter),
            ),
          ),
          const SizedBox(height: AppSpace.sm),
        ],
      ),
    );
  }
}

class _ItemPickerSheet extends ConsumerStatefulWidget {
  const _ItemPickerSheet();

  @override
  ConsumerState<_ItemPickerSheet> createState() => _ItemPickerSheetState();
}

class _ItemPickerSheetState extends ConsumerState<_ItemPickerSheet> {
  String _query = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// Searches SAP once typing pauses, not at every key.
  void _search(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = v.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          SectionHeader(title: l.labelSelectItem),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            child: AppSearchField(hint: l.searchItems, autofocus: true, onChanged: _search),
          ),
          const SizedBox(height: AppSpace.xs),
          Expanded(
            child: AsyncValueView(
              value: ref.watch(itemSearchProvider(_query)),
              loading: const SkeletonList(count: 6),
              onRetry: () => ref.invalidate(itemSearchProvider(_query)),
              data: (items) {
                if (items.isEmpty) {
                  return EmptyState(compact: true, icon: Icons.search_off_rounded, title: l.noResultsHint);
                }
                return ListView.builder(
                  controller: scroll,
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final it = items[i];
                    return ListTile(
                      dense: true,
                      onTap: () => Navigator.pop(context, it),
                      title: CodeText(it.code, color: context.palette.textPrimary),
                      subtitle: Text(it.description, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: it.isBatch ? StatusBadge(label: l.batch, tone: Tone.info) : null,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchPickerSheet extends ConsumerWidget {
  const _BatchPickerSheet({required this.item, required this.selected, required this.onPick});
  final Item item;
  final String selected;
  final ValueChanged<BatchInfo> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final p = context.palette;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: l.labelBatchMasterOf(item.code)),
          Expanded(
            child: AsyncValueView(
              value: ref.watch(itemBatchesProvider(item.code)),
              loading: const SkeletonList(count: 4),
              data: (batches) => batches.isEmpty
                  ? EmptyState(compact: true, icon: Icons.inventory_2_outlined, title: l.labelNoBatches)
                  : ListView.builder(
                      controller: scroll,
                      itemCount: batches.length,
                      itemBuilder: (_, i) {
                        final b = batches[i];
                        final received = b.admissionDate;
                        return ListTile(
                          onTap: () {
                            onPick(b);
                            Navigator.pop(context);
                          },
                          selected: b.batch == selected,
                          title: CodeText(b.batch, style: context.text.titleSmall, color: p.textPrimary),
                          subtitle: Text([
                            if (b.expiry != null) l.expiresOn(Fmt.date(b.expiry!)),
                            if (received != null) l.labelReceivedOn(Fmt.date(received)),
                          ].join(' · ')),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('${Fmt.qty(b.onHand)} ${item.uom}', style: context.text.titleSmall),
                              Text(l.onHand, style: context.text.bodySmall),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

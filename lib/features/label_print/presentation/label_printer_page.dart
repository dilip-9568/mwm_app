import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/label_printing.dart';
import '../../../shared/repositories/label_print_repository.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';
import '../application/label_print_controller.dart';

/// Sets up a label printer on this device: make, address, resolution and
/// the size of the loaded labels.
class LabelPrinterPage extends ConsumerStatefulWidget {
  const LabelPrinterPage({super.key, this.printerId});

  /// The printer to change; null adds a new one.
  final String? printerId;

  @override
  ConsumerState<LabelPrinterPage> createState() => _LabelPrinterPageState();
}

class _LabelPrinterPageState extends ConsumerState<LabelPrinterPage> {
  final _form = GlobalKey<FormState>();
  late final LabelPrinter? _saved =
      ref.read(labelPrintersProvider).where((p) => p.id == widget.printerId).firstOrNull;
  late final _name = TextEditingController(text: _saved?.name);
  late final _host = TextEditingController(text: _saved?.host);
  late final _port = TextEditingController(text: '${_saved?.port ?? LabelPrinter.defaultPort}');
  late final _width = TextEditingController(text: LabelPrinter.mm(_saved?.widthMm ?? LabelPrinter.defaultWidthMm));
  late final _height = TextEditingController(text: LabelPrinter.mm(_saved?.heightMm ?? LabelPrinter.defaultHeightMm));
  late PrinterBrand _brand = _saved?.brand ?? PrinterBrand.zebra;
  late int _dotsPerMm = _saved?.dotsPerMm ?? 8;
  late String _warehouse = _saved?.warehouseCode ?? '';
  bool _testing = false;

  @override
  void dispose() {
    for (final c in [_name, _host, _port, _width, _height]) {
      c.dispose();
    }
    super.dispose();
  }

  static double? _number(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

  LabelPrinter _entered() => LabelPrinter(
        id: _saved?.id ?? '${DateTime.now().microsecondsSinceEpoch}',
        name: _name.text.trim(),
        brand: _brand,
        host: _host.text.trim(),
        port: int.parse(_port.text),
        warehouseCode: _warehouse,
        dotsPerMm: _dotsPerMm,
        widthMm: _number(_width.text)!,
        heightMm: _number(_height.text)!,
      );

  Future<void> _test() async {
    if (!_form.currentState!.validate()) return;
    final l = context.l10n;
    final printer = _entered();
    setState(() => _testing = true);
    var reached = true;
    try {
      await ref.read(labelPrintRepositoryProvider).check(printer);
    } on PrintException {
      reached = false;
    }
    if (!mounted) return;
    setState(() => _testing = false);
    showToast(
      context,
      reached ? l.labelPrinterReached(printer.address) : l.labelPrintFailed(printer.name),
      tone: reached ? Tone.success : Tone.danger,
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await saveLabelPrinter(ref, _entered());
    if (mounted) context.pop();
  }

  Future<void> _remove(LabelPrinter printer) async {
    final l = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l.labelRemovePrinterTitle,
      message: l.labelRemovePrinterMessage(printer.name),
      confirmLabel: l.remove,
      icon: Icons.delete_outline_rounded,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await removeLabelPrinter(ref, printer);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final saved = _saved;
    final warehouses = [for (final w in ref.watch(warehousesProvider).value ?? const []) w.code as String];

    String? required(String? v) => (v ?? '').trim().isEmpty ? l.fieldRequired : null;
    String? Function(String?) range(double min, double max) => (v) {
          final n = _number(v ?? '');
          return n == null || n < min || n > max
              ? l.labelRangeError(LabelPrinter.mm(min), LabelPrinter.mm(max))
              : null;
        };

    Widget size(String key, TextEditingController c, String label, double min, double max) => TextFormField(
          key: ValueKey(key),
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          decoration: InputDecoration(labelText: label, suffixText: 'mm'),
          validator: range(min, max),
        );

    return WorkflowScaffold(
      title: saved == null ? l.labelAddPrinter : l.labelEditPrinter,
      actions: [
        if (saved != null)
          IconButton(
            key: const ValueKey('printer-remove'),
            tooltip: l.remove,
            onPressed: () => _remove(saved),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
      ],
      bottomBar: BottomActionBar(
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('printer-test'),
                onPressed: _testing ? null : _test,
                child: Text(_testing ? l.testingConnection : l.testConnection, textAlign: TextAlign.center),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: FilledButton.icon(
                key: const ValueKey('printer-save'),
                onPressed: _save,
                icon: const Icon(Icons.save_rounded, size: 20),
                label: Text(l.save),
              ),
            ),
          ],
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.md),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<PrinterBrand>(
                    segments: [
                      for (final b in PrinterBrand.values)
                        ButtonSegment(value: b, label: Text('${b.label} (${b.language})')),
                    ],
                    selected: {_brand},
                    onSelectionChanged: (s) => setState(() => _brand = s.first),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextFormField(
                    key: const ValueKey('printer-name'),
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: l.labelPrinterName),
                    validator: required,
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          key: const ValueKey('printer-host'),
                          controller: _host,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                          decoration: InputDecoration(labelText: l.labelPrinterHost),
                          validator: required,
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          key: const ValueKey('printer-port'),
                          controller: _port,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: InputDecoration(labelText: l.labelPrinterPort),
                          validator: range(1, 65535),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('printer-warehouse'),
                    initialValue: _warehouse,
                    decoration: InputDecoration(labelText: l.warehouse),
                    items: [
                      for (final code in {'', ...warehouses, _warehouse})
                        DropdownMenuItem(value: code, child: Text(code.isEmpty ? '—' : code)),
                    ],
                    onChanged: (v) => _warehouse = v ?? '',
                  ),
                ],
              ),
            ),
            SectionHeader(title: l.labelStock),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: size('printer-width', _width, l.labelWidth, LabelPrinter.minWidthMm,
                            LabelPrinter.maxWidthMm),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: size('printer-height', _height, l.labelHeight, LabelPrinter.minHeightMm,
                            LabelPrinter.maxHeightMm),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.md),
                  Text(l.labelPrinterResolution, style: context.text.titleSmall),
                  const SizedBox(height: AppSpace.xs),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      for (final MapEntry(key: dots, value: dpi) in _brand.resolutions.entries)
                        ButtonSegment(value: dots, label: Text('$dpi dpi')),
                    ],
                    selected: {_dotsPerMm},
                    onSelectionChanged: (s) => setState(() => _dotsPerMm = s.first),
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

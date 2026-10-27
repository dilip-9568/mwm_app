import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/picking_model.dart';
import '../providers/picking_provider.dart';

class PickingDetailPage extends StatefulWidget {
  final Picklist picklist;

  const PickingDetailPage({required this.picklist, super.key});

  @override
  State<PickingDetailPage> createState() => _PickingDetailPageState();
}

class _PickingDetailPageState extends State<PickingDetailPage> {
  late PickingProvider _provider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _provider = context.read<PickingProvider>();
        _provider.selectPicklist(widget.picklist);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pick Items'),
        elevation: 2,
      ),
      body: Consumer<PickingProvider>(
        builder: (context, provider, _) {
          final item = provider.currentItem;
          final isComplete = provider.isCurrentItemComplete;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Picklist',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    widget.picklist.picklistNumber,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Order: ${widget.picklist.customerOrder}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              label: Text(
                                '${(provider.progressPercent).toStringAsFixed(0)}%',
                              ),
                              backgroundColor:
                                  Theme.of(context).colorScheme.primary,
                              labelStyle: const TextStyle(color: Colors.white),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: provider.progressPercent / 100,
                            minHeight: 8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Item info
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Item ${provider.currentItemIndex + 1} of ${provider.activePicklist.items.length}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall,
                            ),
                            if (isComplete)
                              Icon(
                                Icons.check_circle,
                                color: Colors.green,
                                size: 24,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.productName,
                          style:
                              Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Barcode: ${item.barcode}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Bin Location',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    item.binLocation,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Required Qty',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    '${item.requiredQuantity} ${item.unit}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Workflow steps
                _StepCard(
                  stepNumber: 1,
                  title: 'Go to Bin Location',
                  isComplete: true,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.withAlpha(25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_on,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bin: ${item.binLocation}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Navigate to this location in the warehouse',
                                style:
                                    Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _StepCard(
                  stepNumber: 2,
                  title: 'Scan Product Barcode',
                  isComplete:
                      provider.scannedBarcodes.containsKey(item.itemId),
                  child: _ScanBarcodeStep(
                    item: item,
                    provider: provider,
                  ),
                ),
                const SizedBox(height: 12),
                _StepCard(
                  stepNumber: 3,
                  title: 'Enter Picked Quantity',
                  isComplete:
                      provider.pickedQuantities.containsKey(item.itemId),
                  child: _QuantityStep(
                    item: item,
                    provider: provider,
                  ),
                ),
                const SizedBox(height: 24),

                // Navigation buttons
                Row(
                  children: [
                    if (provider.currentItemIndex > 0)
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => provider.previousItem(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                Theme.of(context).colorScheme.surfaceContainer,
                          ),
                          child: Text(
                            'Previous',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      )
                    else
                      Expanded(child: Container()),
                    const SizedBox(width: 12),
                    if (provider.currentItemIndex <
                        provider.activePicklist.items.length - 1)
                      Expanded(
                        child: ElevatedButton(
                          onPressed:
                              isComplete ? () => provider.nextItem() : null,
                          child: const Text('Next Item'),
                        ),
                      )
                    else
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isComplete
                              ? () => _confirmPicklist(context, provider)
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                          ),
                          child: const Text(
                            'Complete Picklist',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmPicklist(
      BuildContext context, PickingProvider provider) async {
    final success = await provider.confirmPicklist();
    if (context.mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Picklist completed successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.error ?? 'Failed to complete picklist'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

class _StepCard extends StatelessWidget {
  final int stepNumber;
  final String title;
  final bool isComplete;
  final Widget child;

  const _StepCard({
    required this.stepNumber,
    required this.title,
    required this.isComplete,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          Container(
            color: isComplete
                ? Colors.green
                : Theme.of(context).colorScheme.primary,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.white,
                  child: Text(
                    '$stepNumber',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isComplete)
                  const Icon(
                    Icons.check,
                    color: Colors.white,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _ScanBarcodeStep extends StatefulWidget {
  final PicklistItem item;
  final PickingProvider provider;

  const _ScanBarcodeStep({
    required this.item,
    required this.provider,
  });

  @override
  State<_ScanBarcodeStep> createState() => _ScanBarcodeStepState();
}

class _ScanBarcodeStepState extends State<_ScanBarcodeStep> {
  final _controller = TextEditingController();
  String? _feedback;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _controller,
          decoration: InputDecoration(
            labelText: 'Scan product barcode',
            border: const OutlineInputBorder(),
            suffixIcon: _feedback != null
                ? Icon(
                    _feedback == 'Valid'
                        ? Icons.check_circle
                        : Icons.error,
                    color: _feedback == 'Valid' ? Colors.green : Colors.red,
                  )
                : null,
          ),
          onChanged: (value) {
            if (value.isNotEmpty && value == widget.item.barcode) {
              setState(() {
                _feedback = 'Valid';
              });
              widget.provider.recordScannedBarcode(value);
              _controller.clear();
            } else if (value.isNotEmpty &&
                value.length == widget.item.barcode.length) {
              setState(() {
                _feedback = 'Invalid';
              });
            }
          },
        ),
        if (_feedback != null) ...[
          const SizedBox(height: 8),
          Text(
            _feedback == 'Valid'
                ? 'Product matched!'
                : 'Wrong product - rescan correct item',
            style: TextStyle(
              color: _feedback == 'Valid' ? Colors.green : Colors.red,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

class _QuantityStep extends StatefulWidget {
  final PicklistItem item;
  final PickingProvider provider;

  const _QuantityStep({
    required this.item,
    required this.provider,
  });

  @override
  State<_QuantityStep> createState() => _QuantityStepState();
}

class _QuantityStepState extends State<_QuantityStep> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final existing = widget.provider.pickedQuantities[widget.item.itemId];
    _controller = TextEditingController(text: existing?.toString() ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Picked Quantity',
            hintText: 'Enter quantity in ${widget.item.unit}',
            border: const OutlineInputBorder(),
            suffixText: widget.item.unit,
          ),
          onChanged: (value) {
            if (value.isNotEmpty) {
              final qty = int.tryParse(value);
              if (qty != null) {
                widget.provider.setPickedQuantity(qty);
              }
            }
          },
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.withAlpha(25),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Required: ${widget.item.requiredQuantity} ${widget.item.unit}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Text(
                (int.tryParse(_controller.text) ?? 0) ==
                        widget.item.requiredQuantity
                    ? 'Complete'
                    : 'Incomplete',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: (int.tryParse(_controller.text) ?? 0) ==
                              widget.item.requiredQuantity
                          ? Colors.green
                          : Colors.orange,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

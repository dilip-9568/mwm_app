import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/goods_receipt_order_model.dart';
import '../providers/goods_receipt_order_provider.dart';

class GoodsReceiptOrderDetailPage extends StatefulWidget {
  final GoodsReceiptOrder order;

  const GoodsReceiptOrderDetailPage({required this.order, super.key});

  @override
  State<GoodsReceiptOrderDetailPage> createState() =>
      _GoodsReceiptOrderDetailPageState();
}

class _GoodsReceiptOrderDetailPageState
    extends State<GoodsReceiptOrderDetailPage> {
  late GoodsReceiptOrderProvider _provider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _provider = context.read<GoodsReceiptOrderProvider>();
        _provider.selectOrder(widget.order);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('GR from PO - Receive Items'),
        elevation: 2,
      ),
      body: Consumer<GoodsReceiptOrderProvider>(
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
                                    'Purchase Order',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    widget.order.purchaseOrderNumber,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Supplier: ${widget.order.supplier}',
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
                              'Item ${provider.currentItemIndex + 1} of ${provider.activeOrder.items.length}',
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
                                    'Ordered Qty',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    '${item.orderedQuantity} ${item.unit}',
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
                                    'Received Qty',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    '${provider.receivedQuantities[item.itemId] ?? 0} ${item.unit}',
                                    style: (Theme.of(context)
                                        .textTheme
                                        .titleMedium ?? const TextStyle()).copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                        ),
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

                // 4-step workflow cards
                _StepCard(
                  stepNumber: 1,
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
                  stepNumber: 2,
                  title: 'Enter Received Quantity',
                  isComplete:
                      provider.receivedQuantities.containsKey(item.itemId),
                  child: _QuantityStep(
                    item: item,
                    provider: provider,
                  ),
                ),
                const SizedBox(height: 12),
                _StepCard(
                  stepNumber: 3,
                  title: 'Batch/Lot Number (Optional)',
                  isComplete: true,
                  child: _BatchStep(
                    item: item,
                    provider: provider,
                  ),
                ),
                const SizedBox(height: 12),
                _StepCard(
                  stepNumber: 4,
                  title: 'Select Warehouse Bin',
                  isComplete:
                      provider.binLocations.containsKey(item.itemId),
                  child: _BinSelectionStep(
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
                        provider.activeOrder.items.length - 1)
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
                              ? () => _confirmReceipt(context, provider)
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                          ),
                          child: const Text(
                            'Confirm Receipt',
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

  Future<void> _confirmReceipt(
      BuildContext context, GoodsReceiptOrderProvider provider) async {
    final success = await provider.confirmOrder();
    if (context.mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Order received successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.error ?? 'Failed to confirm receipt'),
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
  final GoodsReceiptOrderItem item;
  final GoodsReceiptOrderProvider provider;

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
            labelText: 'Scan or enter barcode',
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
                ? 'Barcode matched!'
                : 'Barcode does not match this item',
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
  final GoodsReceiptOrderItem item;
  final GoodsReceiptOrderProvider provider;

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
    final existing = widget.provider.receivedQuantities[widget.item.itemId];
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
            labelText: 'Received Quantity',
            hintText: 'Enter quantity in ${widget.item.unit}',
            border: const OutlineInputBorder(),
            suffixText: widget.item.unit,
          ),
          onChanged: (value) {
            if (value.isNotEmpty) {
              final qty = int.tryParse(value);
              if (qty != null) {
                widget.provider.setReceivedQuantity(qty);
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
                'Ordered: ${widget.item.orderedQuantity} ${widget.item.unit}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Text(
                'Difference: ${(int.tryParse(_controller.text) ?? 0) - widget.item.orderedQuantity}',
                style: (Theme.of(context).textTheme.bodySmall ?? const TextStyle()).copyWith(
                      color: (int.tryParse(_controller.text) ?? 0) ==
                              widget.item.orderedQuantity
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

class _BatchStep extends StatefulWidget {
  final GoodsReceiptOrderItem item;
  final GoodsReceiptOrderProvider provider;

  const _BatchStep({
    required this.item,
    required this.provider,
  });

  @override
  State<_BatchStep> createState() => _BatchStepState();
}

class _BatchStepState extends State<_BatchStep> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final existing = widget.provider.batchNumbers[widget.item.itemId];
    _controller = TextEditingController(text: existing ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      decoration: const InputDecoration(
        labelText: 'Batch/Lot Number',
        border: OutlineInputBorder(),
        hintText: 'Enter or scan batch number',
      ),
      onChanged: (value) {
        widget.provider.setBatchNumber(value);
      },
    );
  }
}

class _BinSelectionStep extends StatefulWidget {
  final GoodsReceiptOrderItem item;
  final GoodsReceiptOrderProvider provider;

  const _BinSelectionStep({
    required this.item,
    required this.provider,
  });

  @override
  State<_BinSelectionStep> createState() => _BinSelectionStepState();
}

class _BinSelectionStepState extends State<_BinSelectionStep> {
  final _bins = ['A01', 'A02', 'B01', 'B02', 'C01', 'C02', 'D01', 'D02'];

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue:
          widget.provider.binLocations[widget.item.itemId],
      decoration: const InputDecoration(
        labelText: 'Select Warehouse Bin',
        border: OutlineInputBorder(),
      ),
      items: _bins
          .map((bin) => DropdownMenuItem(value: bin, child: Text(bin)))
          .toList(),
      onChanged: (value) {
        if (value != null) {
          widget.provider.setBinLocation(value);
        }
      },
    );
  }
}

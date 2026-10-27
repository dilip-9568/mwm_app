import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/goods_receipt_model.dart';
import '../providers/goods_receipt_provider.dart';

class GoodsReceiptDetailPage extends StatefulWidget {
  final GoodsReceipt receipt;

  const GoodsReceiptDetailPage({
    super.key,
    required this.receipt,
  });

  @override
  State<GoodsReceiptDetailPage> createState() => _GoodsReceiptDetailPageState();
}

class _GoodsReceiptDetailPageState extends State<GoodsReceiptDetailPage> {
  late PageController _pageController;
  int _currentStep = 0;
  late List<GoodsReceiptItemState> _itemStates;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _itemStates = widget.receipt.items
        .map((item) => GoodsReceiptItemState(item: item))
        .toList();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.receipt.documentNumber),
        elevation: 2,
      ),
      body: Column(
        children: [
          // Step Indicator
          Container(
            padding: const EdgeInsets.all(16),
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Step ${_currentStep + 1} of ${widget.receipt.items.length}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (_currentStep + 1) / widget.receipt.items.length,
                    minHeight: 8,
                  ),
                ),
              ],
            ),
          ),
          // Item Processing Steps
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              onPageChanged: (index) {
                setState(() => _currentStep = index);
              },
              itemCount: widget.receipt.items.length,
              itemBuilder: (context, index) {
                return _ItemProcessingPage(
                  itemState: _itemStates[index],
                  onItemUpdated: () {
                    setState(() {});
                  },
                );
              },
            ),
          ),
          // Navigation Buttons
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                if (_currentStep > 0)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        _pageController.previousPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      },
                      child: const Text('← Previous'),
                    ),
                  ),
                if (_currentStep > 0) const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _currentStep < widget.receipt.items.length - 1
                        ? () {
                            _pageController.nextPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                          }
                        : () {
                            // Confirm all items
                            context
                                .read<GoodsReceiptProvider>()
                                .confirmReceipt(widget.receipt.receiptId);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Receipt confirmed!'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                            Navigator.of(context).pop();
                          },
                    child: Text(
                      _currentStep < widget.receipt.items.length - 1
                          ? 'Next Item →'
                          : '✓ Confirm Receipt',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class GoodsReceiptItemState {
  final GoodsReceiptItem item;
  String? scannedBarcode;
  int? receivedQuantity;
  String? batchLot;
  String? selectedBin;
  bool isCompleted = false;

  GoodsReceiptItemState({required this.item});
}

class _ItemProcessingPage extends StatefulWidget {
  final GoodsReceiptItemState itemState;
  final VoidCallback onItemUpdated;

  const _ItemProcessingPage({
    required this.itemState,
    required this.onItemUpdated,
  });

  @override
  State<_ItemProcessingPage> createState() => _ItemProcessingPageState();
}

class _ItemProcessingPageState extends State<_ItemProcessingPage> {
  late TextEditingController _barcodeController;
  late TextEditingController _quantityController;
  late TextEditingController _batchController;

  @override
  void initState() {
    super.initState();
    _barcodeController =
        TextEditingController(text: widget.itemState.scannedBarcode ?? '');
    _quantityController = TextEditingController(
        text: widget.itemState.receivedQuantity?.toString() ?? '');
    _batchController =
        TextEditingController(text: widget.itemState.batchLot ?? '');
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _quantityController.dispose();
    _batchController.dispose();
    super.dispose();
  }

  void _simulateScan() {
    setState(() {
      widget.itemState.scannedBarcode = widget.itemState.item.barcode;
      _barcodeController.text = widget.itemState.item.barcode;
    });
    widget.onItemUpdated();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('✓ Barcode scanned successfully!'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _validateAndProceed() {
    if (_barcodeController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠ Please scan barcode first')),
      );
      return;
    }
    if (_quantityController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠ Please enter quantity')),
      );
      return;
    }
    if (widget.itemState.selectedBin == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠ Please select bin location')),
      );
      return;
    }

    setState(() {
      widget.itemState.receivedQuantity = int.parse(_quantityController.text);
      widget.itemState.batchLot = _batchController.text;
      widget.itemState.isCompleted = true;
    });
    widget.onItemUpdated();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.itemState.item;
    final isScanned = widget.itemState.scannedBarcode != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Product Info Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Product',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.productName,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Expected Qty',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            '${item.quantity} ${item.unit}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      if (widget.itemState.isCompleted)
                        Icon(
                          Icons.check_circle,
                          color: Colors.green,
                          size: 32,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Step 1: Scan Barcode
          _StepCard(
            stepNumber: 1,
            title: 'Scan Barcode',
            isCompleted: isScanned,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _barcodeController,
                  readOnly: isScanned,
                  decoration: InputDecoration(
                    labelText: 'Barcode',
                    hintText: 'Scan or enter barcode',
                    prefixIcon: Icon(
                      isScanned ? Icons.check_circle : Icons.qr_code,
                      color: isScanned ? Colors.green : null,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: isScanned ? null : _simulateScan,
                  icon: const Icon(Icons.qr_code_2),
                  label: Text(isScanned ? '✓ Scanned' : 'Scan Now'),
                ),
                if (isScanned)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '✓ ${item.barcode} matched',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.green,
                          ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Step 2: Enter Quantity
          _StepCard(
            stepNumber: 2,
            title: 'Quantity Received',
            isCompleted: _quantityController.text.isNotEmpty && isScanned,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _quantityController,
                  enabled: isScanned,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Quantity',
                    hintText: 'Enter quantity received',
                    suffixText: item.unit,
                  ),
                ),
                if (_quantityController.text.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Expected: ${item.quantity} ${item.unit}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Step 3: Batch/Lot (Optional)
          _StepCard(
            stepNumber: 3,
            title: 'Batch/Lot Number (Optional)',
            isCompleted: _batchController.text.isNotEmpty,
            child: TextField(
              controller: _batchController,
              enabled: isScanned,
              decoration: const InputDecoration(
                labelText: 'Batch/Lot',
                hintText: 'e.g., B001, LOT-2026',
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Step 4: Select Bin
          _StepCard(
            stepNumber: 4,
            title: 'Warehouse Bin',
            isCompleted: widget.itemState.selectedBin != null && isScanned,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: widget.itemState.selectedBin,
                  onChanged: isScanned
                      ? (value) {
                          setState(() {
                            widget.itemState.selectedBin = value;
                          });
                        }
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Select Bin Location',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('-- Select Bin --'),
                    ),
                    ...['A1', 'A2', 'B1', 'B2', 'C1', 'C2', 'D1', 'D2'].map(
                      (bin) => DropdownMenuItem(
                        value: bin,
                        child: Text('Bin $bin'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Validate and Confirm Item
          if (!widget.itemState.isCompleted)
            ElevatedButton.icon(
              onPressed: _validateAndProceed,
              icon: const Icon(Icons.check),
              label: const Text('Confirm Item'),
            ),
          if (widget.itemState.isCompleted)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Item confirmed - Ready for next',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.green,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final int stepNumber;
  final String title;
  final Widget child;
  final bool isCompleted;

  const _StepCard({
    required this.stepNumber,
    required this.title,
    required this.child,
    this.isCompleted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isCompleted
                        ? Colors.green
                        : Theme.of(context).colorScheme.primary,
                  ),
                  child: Center(
                    child: Text(
                      isCompleted ? '✓' : '$stepNumber',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

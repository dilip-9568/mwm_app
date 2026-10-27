import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/transfer_picklist_provider.dart';

class TransferPicklistDetailPage extends StatefulWidget {
  const TransferPicklistDetailPage({super.key});

  @override
  State<TransferPicklistDetailPage> createState() =>
      _TransferPicklistDetailPageState();
}

class _TransferPicklistDetailPageState
    extends State<TransferPicklistDetailPage> {
  late TextEditingController _barcodeController;
  late TextEditingController _quantityController;

  @override
  void initState() {
    super.initState();
    _barcodeController = TextEditingController();
    _quantityController = TextEditingController();
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  void _handleConfirm(BuildContext context, TransferPicklistProvider provider) async {
    final success = await provider.confirmItemTransfer();
    if (!mounted) return;

    if (success) {
      _barcodeController.clear();
      _quantityController.clear();

      if (provider.hasNextItem) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Transfer confirmed, moving to next item...'),
            duration: Duration(seconds: 1),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ All transfers confirmed!'),
            backgroundColor: Colors.green,
          ),
        );
        setState(() {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Consumer<TransferPicklistProvider>(
          builder: (context, provider, _) {
            return Text(
              provider.currentPicklist?.picklistNumber ?? 'Picklist',
            );
          },
        ),
        elevation: 2,
      ),
      body: Consumer<TransferPicklistProvider>(
        builder: (context, provider, _) {
          if (provider.currentPicklist == null) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.picklistCompleted) {
            return _buildSuccessView(context, provider);
          }

          final picklist = provider.currentPicklist!;
          final itemCount = picklist.items.length;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Item ${provider.currentItemIndex + 1} of $itemCount',
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        Chip(
                          label: Text('${provider.progressPercent.toStringAsFixed(0)}% Complete'),
                          backgroundColor: Colors.blue.withAlpha(50),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: provider.progressPercent / 100,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: _buildItemView(context, provider),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    if (provider.hasPreviousItem)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: provider.previousItem,
                          child: const Text('Previous'),
                        ),
                      ),
                    if (provider.hasPreviousItem) const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: provider.isLoading
                            ? null
                            : () => _handleConfirm(context, provider),
                        icon: const Icon(Icons.check),
                        label: Text(
                          provider.hasNextItem ? 'Next Item' : 'Complete Picklist',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildItemView(
      BuildContext context, TransferPicklistProvider provider) {
    final item = provider.currentItem;
    if (item == null) {
      return const SizedBox();
    }

    return Column(
      children: [
        // Info cards
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Source Bin (Scan from)',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.withAlpha(25),
                    border: Border.all(color: Colors.blue),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, color: Colors.blue),
                      const SizedBox(width: 12),
                      Text(
                        item.sourceBin,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Destination Bin (Put in)',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withAlpha(25),
                    border: Border.all(color: Colors.green),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, color: Colors.green),
                      const SizedBox(width: 12),
                      Text(
                        item.destinationBin,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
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
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'Required: ${item.quantity} ${item.unit}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        // Scan & confirm section
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Confirm Transfer',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _barcodeController,
                  decoration: InputDecoration(
                    labelText: 'Barcode',
                    hintText: 'Scan product barcode',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.qr_code),
                    counterText: provider.scannedBarcode == item.barcode
                        ? '✓ Match'
                        : '',
                  ),
                  onChanged: provider.setScanBarcode,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _quantityController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Actual Quantity Transferred',
                    hintText: 'Enter amount you transferred (Required: ${item.quantity} ${item.unit})',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.inventory_2),
                    helperText: 'Can be different from required amount',
                  ),
                  onChanged: (value) {
                    if (value.isNotEmpty) {
                      provider.setScannedQuantity(int.tryParse(value) ?? 0);
                    }
                  },
                ),
                if (provider.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      provider.error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _handleConfirm(context, provider),
              icon: const Icon(Icons.check_circle),
              label: const Text('Confirm Transfer'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSuccessView(
      BuildContext context, TransferPicklistProvider provider) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.check_circle,
            size: 80,
            color: Colors.green,
          ),
          const SizedBox(height: 24),
          Text(
            'Picklist Complete!',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'All transfers confirmed',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back to Picklists'),
          ),
        ],
      ),
    );
  }
}

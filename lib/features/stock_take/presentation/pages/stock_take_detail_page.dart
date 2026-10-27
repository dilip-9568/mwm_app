import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/stock_take_provider.dart';

class StockTakeDetailPage extends StatefulWidget {
  const StockTakeDetailPage({super.key});

  @override
  State<StockTakeDetailPage> createState() => _StockTakeDetailPageState();
}

class _StockTakeDetailPageState extends State<StockTakeDetailPage> {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Consumer<StockTakeProvider>(
          builder: (context, provider, _) {
            return Text(provider.currentStockTake?.takeNumber ?? 'Stock Take');
          },
        ),
        elevation: 2,
      ),
      body: Consumer<StockTakeProvider>(
        builder: (context, provider, _) {
          if (provider.currentStockTake == null) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.stockTakeCompleted) {
            return _buildSummaryView(context, provider);
          }

          final stockTake = provider.currentStockTake!;
          final itemCount = stockTake.items.length;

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
                          label: Text(
                              '${provider.progressPercent.toStringAsFixed(0)}% Done'),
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
                        onPressed:
                            provider.isLoading ? null : () => _handleRecord(context, provider),
                        icon: const Icon(Icons.check),
                        label: Text(
                          provider.hasNextItem
                              ? 'Next Item'
                              : 'Complete Count',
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
      BuildContext context, StockTakeProvider provider) {
    final item = provider.currentItem;
    if (item == null) {
      return const SizedBox();
    }

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Location',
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
                        'Bin ${item.bin}',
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
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey.withAlpha(25),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'System Expected:',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        '${item.expectedQuantity} units',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Physical Count',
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
                    labelText: 'Actual Quantity Counted',
                    hintText: 'Enter what you counted in this bin',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.inventory_2),
                    helperText: 'Type your physical count (can differ from expected)',
                  ),
                  onChanged: (value) {
                    if (value.isNotEmpty) {
                      provider
                          .setCountedQuantity(int.tryParse(value) ?? 0);
                    }
                  },
                ),
                if (provider.countedQuantity != null &&
                    provider.currentItem != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: _buildVarianceInfo(
                        context, provider.countedQuantity!,
                        provider.currentItem!.expectedQuantity),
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
      ],
    );
  }

  Widget _buildVarianceInfo(
      BuildContext context, int actual, int expected) {
    final variance = actual - expected;
    final varianceColor = variance == 0
        ? Colors.green
        : variance > 0
            ? Colors.orange
            : Colors.red;

    String varianceLabel;
    if (variance == 0) {
      varianceLabel = '✓ Match';
    } else if (variance > 0) {
      varianceLabel = '+$variance Surplus';
    } else {
      varianceLabel = '$variance Shortage';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: varianceColor.withAlpha(25),
        border: Border.all(color: varianceColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Variance:',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            varianceLabel,
            style: TextStyle(
              color: varianceColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryView(
      BuildContext context, StockTakeProvider provider) {
    final stockTake = provider.currentStockTake!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Icon(
            Icons.check_circle,
            size: 80,
            color: Colors.green,
          ),
          const SizedBox(height: 24),
          Text(
            'Stock Take Complete!',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Summary',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  _buildSummaryRow(
                    'Total Items Counted:',
                    '${stockTake.items.length}',
                    context,
                  ),
                  const SizedBox(height: 12),
                  _buildSummaryRow(
                    'Total Expected:',
                    '${stockTake.totalExpected} units',
                    context,
                  ),
                  const SizedBox(height: 12),
                  _buildSummaryRow(
                    'Total Actual:',
                    '${stockTake.totalActual} units',
                    context,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.withAlpha(25),
                      border: Border.all(color: Colors.orange),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Variance:',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        Text(
                          '${stockTake.totalVariance > 0 ? '+' : ''}${stockTake.totalVariance}',
                          style: const TextStyle(
                            color: Colors.orange,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatChip(
                          'Match',
                          stockTake.matchItems.toString(),
                          Colors.green,
                          context,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatChip(
                          'Surplus',
                          stockTake.surplusItems.toString(),
                          Colors.orange,
                          context,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatChip(
                          'Shortage',
                          stockTake.shortageItems.toString(),
                          Colors.red,
                          context,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back to Stock Takes'),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(
      String label, String value, BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildStatChip(
      String label, String count, Color color, BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            count,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  void _handleRecord(BuildContext context, StockTakeProvider provider) async {
    final success = await provider.recordCount();
    if (!mounted) return;

    if (success) {
      _barcodeController.clear();
      _quantityController.clear();

      if (provider.hasNextItem) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Count recorded, moving to next item...'),
            duration: Duration(seconds: 1),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Stock take complete!'),
            backgroundColor: Colors.green,
          ),
        );
        setState(() {});
      }
    }
  }
}

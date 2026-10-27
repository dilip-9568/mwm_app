import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/stock_transfer_provider.dart';

class StockTransferPage extends StatefulWidget {
  const StockTransferPage({super.key});

  @override
  State<StockTransferPage> createState() => _StockTransferPageState();
}

class _StockTransferPageState extends State<StockTransferPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<StockTransferProvider>().loadAvailableStock();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock Transfer'),
        elevation: 2,
      ),
      body: Consumer<StockTransferProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.availableStock.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.transferComplete) {
            return _buildTransferComplete(context, provider);
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Progress indicator
                _buildProgressIndicator(context, provider),
                const SizedBox(height: 24),

                // Step title
                Text(
                  provider.stepTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),

                // Current step content
                _buildStepContent(context, provider),
                const SizedBox(height: 24),

                // Error message
                if (provider.error != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withAlpha(25),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red, width: 1),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline, color: Colors.red),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            provider.error!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 24),

                // Navigation buttons
                _buildNavigationButtons(context, provider),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildProgressIndicator(
      BuildContext context, StockTransferProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Step ${provider.currentStep + 1} of 5',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            Chip(
              label: Text('${((provider.currentStep + 1) / 5 * 100).toStringAsFixed(0)}%'),
              backgroundColor: Theme.of(context).colorScheme.primary,
              labelStyle: const TextStyle(color: Colors.white),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (provider.currentStep + 1) / 5,
            minHeight: 8,
          ),
        ),
      ],
    );
  }

  Widget _buildStepContent(
      BuildContext context, StockTransferProvider provider) {
    switch (provider.currentStep) {
      case 0:
        return _buildSelectSourceBin(context, provider);
      case 1:
        return _buildSelectProduct(context, provider);
      case 2:
        return _buildEnterQuantity(context, provider);
      case 3:
        return _buildSelectDestinationBin(context, provider);
      case 4:
        return _buildReview(context, provider);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildSelectSourceBin(
      BuildContext context, StockTransferProvider provider) {
    final sourceBinsWithStock = provider.availableStock
        .map((s) => s.binLocation)
        .toSet()
        .toList()
      ..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select the bin where stock is currently located:',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: sourceBinsWithStock.length,
          itemBuilder: (context, index) {
            final bin = sourceBinsWithStock[index];
            final isSelected = provider.selectedSourceBin == bin;
            return GestureDetector(
              onTap: () => provider.selectSourceBin(bin),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : Colors.grey,
                    width: isSelected ? 2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary.withAlpha(25)
                      : Colors.transparent,
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        bin,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${provider.availableStock.where((s) => s.binLocation == bin).length} items',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSelectProduct(
      BuildContext context, StockTransferProvider provider) {
    final sourceProducts = provider.availableStock
        .where((s) => s.binLocation == provider.selectedSourceBin)
        .toList();

    if (sourceProducts.isEmpty) {
      return Center(
        child: Text(
          'No stock in selected bin',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select product from ${provider.selectedSourceBin}:',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: sourceProducts.length,
          itemBuilder: (context, index) {
            final product = sourceProducts[index];
            final isSelected = provider.selectedProductBarcode == product.barcode;
            return GestureDetector(
              onTap: () => provider.selectProduct(product.barcode),
              child: Card(
                color: isSelected
                    ? Theme.of(context).colorScheme.primary.withAlpha(25)
                    : null,
                child: ListTile(
                  leading: Icon(
                    Icons.inventory_2,
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(product.productName),
                  subtitle: Text('${product.quantity} ${product.unit}'),
                  trailing: isSelected
                      ? Icon(Icons.check_circle,
                          color: Theme.of(context).colorScheme.primary)
                      : null,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildEnterQuantity(
      BuildContext context, StockTransferProvider provider) {
    final maxQty = provider.sourceStockQuantity ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.withAlpha(25),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Available in ${provider.selectedSourceBin}:',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const SizedBox(height: 4),
              Text(
                '$maxQty units',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Transfer Quantity',
            hintText: 'Enter quantity to transfer',
            border: const OutlineInputBorder(),
            suffixText: provider.productStock?.unit,
          ),
          onChanged: (value) {
            final qty = int.tryParse(value);
            if (qty != null) {
              provider.setTransferQuantity(qty);
            }
          },
        ),
        if (provider.transferQuantity != null) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Transfer:',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              Text(
                '${provider.transferQuantity} ${provider.productStock?.unit}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Remaining:',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              Text(
                '${maxQty - provider.transferQuantity!} ${provider.productStock?.unit}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildSelectDestinationBin(
      BuildContext context, StockTransferProvider provider) {
    const allBins = ['A01', 'A02', 'B01', 'B02', 'C01', 'C02', 'D01', 'D02'];
    final availableBins = allBins
        .where((bin) => bin != provider.selectedSourceBin)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select destination bin:',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: availableBins.length,
          itemBuilder: (context, index) {
            final bin = availableBins[index];
            final isSelected = provider.selectedDestinationBin == bin;
            return GestureDetector(
              onTap: () => provider.selectDestinationBin(bin),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isSelected
                        ? Colors.green
                        : Colors.grey,
                    width: isSelected ? 2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  color: isSelected
                      ? Colors.green.withAlpha(25)
                      : Colors.transparent,
                ),
                child: Center(
                  child: Text(
                    bin,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isSelected ? Colors.green : null,
                        ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildReview(BuildContext context, StockTransferProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Review transfer details:',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _reviewRow(context, 'Product:', provider.productStock?.productName ?? ''),
                const Divider(),
                _reviewRow(context, 'Source Bin:', provider.selectedSourceBin ?? ''),
                _reviewRow(context, 'Available:', '${provider.sourceStockQuantity} ${provider.productStock?.unit}'),
                const Divider(),
                _reviewRow(context, 'Quantity:', '${provider.transferQuantity} ${provider.productStock?.unit}', isHighlight: true),
                const Divider(),
                _reviewRow(context, 'Destination Bin:', provider.selectedDestinationBin ?? '', isHighlight: true),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withAlpha(25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, color: Colors.green),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'After transfer: ${provider.sourceStockQuantity! - provider.transferQuantity!} will remain in source bin',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _reviewRow(BuildContext context, String label, String value,
      {bool isHighlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: isHighlight ? FontWeight.bold : FontWeight.normal,
                  color: isHighlight
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationButtons(
      BuildContext context, StockTransferProvider provider) {
    return Row(
      children: [
        if (provider.currentStep > 0)
          Expanded(
            child: ElevatedButton(
              onPressed: () => provider.previousStep(),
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
        if (provider.currentStep < 4)
          Expanded(
            child: ElevatedButton(
              onPressed: provider.canProceedToNextStep
                  ? () => provider.nextStep()
                  : null,
              child: const Text('Next'),
            ),
          )
        else
          Expanded(
            child: ElevatedButton(
              onPressed: provider.isLoading ? null : () => _confirmTransfer(context, provider),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
              ),
              child: Text(
                provider.isLoading ? 'Processing...' : 'Confirm Transfer',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _confirmTransfer(
      BuildContext context, StockTransferProvider provider) async {
    final success = await provider.confirmTransfer();
    if (context.mounted && !success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.error ?? 'Transfer failed'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildTransferComplete(
      BuildContext context, StockTransferProvider provider) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.check_circle,
            size: 80,
            color: Colors.green,
          ),
          const SizedBox(height: 16),
          Text(
            'Transfer Complete!',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(
                    '${provider.transferQuantity} ${provider.productStock?.unit}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${provider.selectedSourceBin} → ${provider.selectedDestinationBin}',
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    provider.productStock?.productName ?? '',
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () {
              provider.resetTransfer();
            },
            icon: const Icon(Icons.add),
            label: const Text('New Transfer'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

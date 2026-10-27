import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/stock_data_model.dart';
import '../providers/stock_data_provider.dart';

class StockDataPage extends StatefulWidget {
  const StockDataPage({super.key});

  @override
  State<StockDataPage> createState() => _StockDataPageState();
}

class _StockDataPageState extends State<StockDataPage> {
  late TextEditingController _searchController;
  bool _showLowStockOnly = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<StockDataProvider>().loadAllProducts();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock Data'),
        elevation: 2,
      ),
      body: Consumer<StockDataProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.allProducts.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.selectedProduct != null) {
            return _buildProductDetailView(context, provider);
          }

          return _buildInventoryView(context, provider);
        },
      ),
    );
  }

  Widget _buildInventoryView(
      BuildContext context, StockDataProvider provider) {
    final productsToShow = _showLowStockOnly
        ? provider.lowStockProducts
        : provider.filteredProducts;

    return SingleChildScrollView(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Summary cards
                Row(
                  children: [
                    Expanded(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Total Stock',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${provider.totalStock}',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Products',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${provider.allProducts.length}',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Low Stock',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${provider.lowStockProducts.length}',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(color: Colors.orange),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Search & filter
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    labelText: 'Search Product or Barcode',
                    hintText: 'Enter name, ID, or barcode',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              provider.clearSelection();
                            },
                          )
                        : null,
                  ),
                  onChanged: (value) {
                    setState(() {});
                    if (value.isNotEmpty) {
                      provider.searchProduct(value);
                    } else {
                      provider.loadAllProducts();
                    }
                  },
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  title: const Text('Show Low Stock Only'),
                  value: _showLowStockOnly,
                  onChanged: (value) {
                    setState(() {
                      _showLowStockOnly = value ?? false;
                    });
                  },
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          if (provider.error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Text(
                  provider.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          if (productsToShow.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    Icon(
                      Icons.inbox,
                      size: 64,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No Products',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(_showLowStockOnly
                        ? 'No low stock items'
                        : 'No products found'),
                  ],
                ),
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: productsToShow.length,
              itemBuilder: (context, index) {
                final product = productsToShow[index];
                return _buildProductCard(context, product, provider);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildProductCard(BuildContext context, ProductStock product,
      StockDataProvider provider) {
    final isLowStock = product.isLowStock;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isLowStock ? Colors.orange.withAlpha(25) : null,
      child: ListTile(
        leading: Icon(
          Icons.inventory_2,
          color: isLowStock ? Colors.orange : Colors.blue,
        ),
        title: Text(product.productName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text('${product.totalQuantity} ${product.unit}'),
            Text(
              '${product.locationsCount} location${product.locationsCount > 1 ? 's' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        trailing: isLowStock
            ? Chip(
                label: const Text('Low Stock'),
                backgroundColor: Colors.orange.withAlpha(50),
                labelStyle: const TextStyle(color: Colors.orange),
              )
            : Text(
                product.totalQuantity.toString(),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
        onTap: () => provider.selectProduct(product),
      ),
    );
  }

  Widget _buildProductDetailView(
      BuildContext context, StockDataProvider provider) {
    final product = provider.selectedProduct!;
    final isLowStock = product.isLowStock;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Back button
          ElevatedButton.icon(
            onPressed: () => provider.clearSelection(),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back'),
          ),
          const SizedBox(height: 24),
          // Product header
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              product.productName,
                              style:
                                  Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'ID: ${product.productId}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (isLowStock)
                        Chip(
                          label: const Text('Low Stock'),
                          backgroundColor: Colors.orange.withAlpha(50),
                          labelStyle: const TextStyle(color: Colors.orange),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.withAlpha(25),
                      border: Border.all(color: Colors.blue),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Stock:',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        Text(
                          '${product.totalQuantity} ${product.unit}',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(color: Colors.blue),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Product info
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Product Information',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  _buildInfoRow('Barcode', product.barcode, context),
                  _buildInfoRow(
                      'Unit',
                      product.unit,
                      context,
                      product.unitPrice != null
                          ? ' @ \$${product.unitPrice!.toStringAsFixed(2)}'
                          : null),
                  _buildInfoRow('Supplier', product.supplier ?? 'N/A', context),
                  if (product.reorderLevel != null)
                    _buildInfoRow(
                        'Reorder Level', '${product.reorderLevel}', context),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Bin locations
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Stock Locations (${product.locationsCount})',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  ...product.sortedByQuantity.map((location) {
                    final percentage =
                        (location.quantity / product.totalQuantity * 100);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Bin ${location.bin}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                '${location.quantity} ${product.unit}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: percentage / 100,
                              minHeight: 8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (location.batch != null)
                            Text(
                              'Batch: ${location.batch}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          if (location.receivedDate != null)
                            Text(
                              'Received: ${_formatDate(location.receivedDate!)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    );
                  }).toList(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, BuildContext context,
      [String? suffix]) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          Expanded(
            child: Text(
              '$value${suffix ?? ''}',
              textAlign: TextAlign.right,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}

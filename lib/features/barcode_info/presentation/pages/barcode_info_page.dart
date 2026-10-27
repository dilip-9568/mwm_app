import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/barcode_model.dart';
import '../providers/barcode_provider.dart';

class BarcodeInfoPage extends StatefulWidget {
  const BarcodeInfoPage({super.key});

  @override
  State<BarcodeInfoPage> createState() => _BarcodeInfoPageState();
}

class _BarcodeInfoPageState extends State<BarcodeInfoPage> {
  late TextEditingController _barcodeController;

  @override
  void initState() {
    super.initState();
    _barcodeController = TextEditingController();
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Barcode Info'),
        elevation: 2,
      ),
      body: Consumer<BarcodeProvider>(
        builder: (context, provider, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Scan or Enter Barcode',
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
                            suffixIcon: _barcodeController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear),
                                    onPressed: () {
                                      _barcodeController.clear();
                                      provider.clearScan();
                                    },
                                  )
                                : null,
                          ),
                          onChanged: (value) {
                            setState(() {});
                          },
                          onSubmitted: (value) {
                            if (value.isNotEmpty) {
                              provider.scanBarcode(value);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: provider.isLoading ||
                                    _barcodeController.text.isEmpty
                                ? null
                                : () =>
                                    provider.scanBarcode(_barcodeController.text),
                            icon: const Icon(Icons.search),
                            label: const Text('Lookup'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (provider.isLoading)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            'Scanning barcode...',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (provider.error != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 64,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Not Found',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            provider.error!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (provider.lastScannedBarcode != null)
                  _buildBarcodeInfo(context, provider.lastScannedBarcode!),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildBarcodeInfo(BuildContext context, BarcodeInfo barcode) {
    final statusColor = barcode.isValid
        ? Colors.green
        : barcode.isExpired
            ? Colors.red
            : Colors.grey;

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Product Details',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Chip(
                      label: Text(barcode.status ?? 'Unknown'),
                      backgroundColor: statusColor.withAlpha(50),
                      labelStyle: TextStyle(color: statusColor),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildInfoField('Product Name', barcode.productName),
                _buildInfoField('Product ID', barcode.productId ?? 'N/A'),
                _buildInfoField('Barcode', barcode.barcode),
                _buildInfoField('Batch/Lot', barcode.batch ?? 'N/A'),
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
                  'Stock Information',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                if (barcode.quantity != null)
                  _buildInfoField(
                    'Current Stock',
                    '${barcode.quantity} ${barcode.unit ?? 'units'}',
                  ),
                if (barcode.unitPrice != null)
                  _buildInfoField(
                    'Unit Price',
                    '\$${barcode.unitPrice!.toStringAsFixed(2)}',
                  ),
                if (barcode.reorderLevel != null)
                  _buildInfoField(
                    'Reorder Level',
                    '${barcode.reorderLevel} units',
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
                  'Supply Information',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                _buildInfoField('Supplier', barcode.supplier ?? 'N/A'),
                if (barcode.createdDate != null)
                  _buildInfoField(
                    'Received Date',
                    _formatDate(barcode.createdDate!),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        if (barcode.isValid)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.withAlpha(25),
              border: Border.all(color: Colors.green),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'This barcode is valid and available in the system.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        if (barcode.isExpired)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.withAlpha(25),
              border: Border.all(color: Colors.red),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning, color: Colors.red),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'This product has expired. Do not use.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildInfoField(String label, String value) {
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
              value,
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

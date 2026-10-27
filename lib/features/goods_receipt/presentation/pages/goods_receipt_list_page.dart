import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/goods_receipt_provider.dart';
import 'goods_receipt_detail_page.dart';

class GoodsReceiptListPage extends StatefulWidget {
  const GoodsReceiptListPage({super.key});

  @override
  State<GoodsReceiptListPage> createState() => _GoodsReceiptListPageState();
}

class _GoodsReceiptListPageState extends State<GoodsReceiptListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<GoodsReceiptProvider>().loadReceipts();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Goods Receipt'),
        elevation: 2,
      ),
      body: Consumer<GoodsReceiptProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.error != null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 64,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Error',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(provider.error!),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => provider.loadReceipts(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          if (provider.receipts.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.inbox,
                    size: 64,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No Receipts',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text('No pending goods receipts'),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => provider.loadReceipts(),
                    child: const Text('Refresh'),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: provider.receipts.length,
            itemBuilder: (context, index) {
              final receipt = provider.receipts[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: Icon(
                    Icons.assignment_return,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(receipt.documentNumber),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text('From: ${receipt.vendor}'),
                      Text('Items: ${receipt.items.length}'),
                    ],
                  ),
                  trailing: Chip(
                    label: Text(receipt.status),
                    backgroundColor: receipt.status == 'Open'
                        ? Colors.orange
                        : Colors.green,
                    labelStyle: const TextStyle(color: Colors.white),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) =>
                          GoodsReceiptDetailPage(receipt: receipt),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.read<GoodsReceiptProvider>().loadReceipts(),
        tooltip: 'Refresh',
        child: const Icon(Icons.refresh),
      ),
    );
  }
}

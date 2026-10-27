import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/goods_receipt_order_provider.dart';
import 'goods_receipt_order_detail_page.dart';

class GoodsReceiptOrderListPage extends StatefulWidget {
  const GoodsReceiptOrderListPage({super.key});

  @override
  State<GoodsReceiptOrderListPage> createState() =>
      _GoodsReceiptOrderListPageState();
}

class _GoodsReceiptOrderListPageState extends State<GoodsReceiptOrderListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<GoodsReceiptOrderProvider>().loadOrders();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('GR from Purchase Order'),
        elevation: 2,
      ),
      body: Consumer<GoodsReceiptOrderProvider>(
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
                    onPressed: () => provider.loadOrders(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          if (provider.orders.isEmpty) {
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
                    'No Orders',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text('No pending purchase orders'),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => provider.loadOrders(),
                    child: const Text('Refresh'),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: provider.orders.length,
            itemBuilder: (context, index) {
              final order = provider.orders[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: Icon(
                    Icons.shopping_bag,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(order.purchaseOrderNumber),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text('Supplier: ${order.supplier}'),
                      Text('Items: ${order.items.length}'),
                    ],
                  ),
                  trailing: Chip(
                    label: Text(order.status),
                    backgroundColor: order.status == 'Open'
                        ? Colors.orange
                        : Colors.green,
                    labelStyle: const TextStyle(color: Colors.white),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) =>
                          GoodsReceiptOrderDetailPage(order: order),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () =>
            context.read<GoodsReceiptOrderProvider>().loadOrders(),
        tooltip: 'Refresh',
        child: const Icon(Icons.refresh),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/stock_take_provider.dart';
import 'stock_take_detail_page.dart';

class StockTakeListPage extends StatefulWidget {
  const StockTakeListPage({super.key});

  @override
  State<StockTakeListPage> createState() => _StockTakeListPageState();
}

class _StockTakeListPageState extends State<StockTakeListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<StockTakeProvider>().loadStockTakes();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock Take'),
        elevation: 2,
      ),
      body: Consumer<StockTakeProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.stockTakes.isEmpty) {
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
                    onPressed: () => provider.loadStockTakes(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            child: Column(
              children: [
                if (provider.stockTakes.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          Icon(
                            Icons.inventory_2,
                            size: 64,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No Stock Takes',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Text('No open stock takes'),
                        ],
                      ),
                    ),
                  )
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: provider.stockTakes.length,
                    itemBuilder: (context, index) {
                      final stockTake = provider.stockTakes[index];
                      final statusColor = _getStatusColor(stockTake.status);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          children: [
                            ListTile(
                              leading: Icon(
                                Icons.inventory_2,
                                color: statusColor,
                              ),
                              title: Text(stockTake.takeNumber),
                              subtitle: Text(
                                '${stockTake.items.length} items | ${stockTake.warehouse ?? "N/A"}',
                              ),
                              trailing: Chip(
                                label: Text(stockTake.status),
                                backgroundColor: statusColor.withAlpha(50),
                                labelStyle: TextStyle(color: statusColor),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 8),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: LinearProgressIndicator(
                                          value:
                                              stockTake.progressPercent / 100,
                                          minHeight: 8,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        '${stockTake.progressPercent.toStringAsFixed(0)}%',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        provider.selectStockTake(
                                            stockTake.takeId);
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                const StockTakeDetailPage(),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.play_arrow),
                                      label: Text(stockTake.status ==
                                              'Completed'
                                          ? 'View'
                                          : 'Start Count'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Open':
        return Colors.blue;
      case 'In Progress':
        return Colors.orange;
      case 'Completed':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }
}

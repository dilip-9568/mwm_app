import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/picking_provider.dart';
import 'picking_detail_page.dart';

class PickingListPage extends StatefulWidget {
  const PickingListPage({super.key});

  @override
  State<PickingListPage> createState() => _PickingListPageState();
}

class _PickingListPageState extends State<PickingListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<PickingProvider>().loadPicklists();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Picking'),
        elevation: 2,
      ),
      body: Consumer<PickingProvider>(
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
                    onPressed: () => provider.loadPicklists(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          if (provider.picklists.isEmpty) {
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
                    'No Picklists',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text('No active picklists'),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => provider.loadPicklists(),
                    child: const Text('Refresh'),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: provider.picklists.length,
            itemBuilder: (context, index) {
              final picklist = provider.picklists[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: Icon(
                    Icons.local_shipping,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(picklist.picklistNumber),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text('Order: ${picklist.customerOrder}'),
                      Text('Items: ${picklist.items.length}'),
                    ],
                  ),
                  trailing: Chip(
                    label: Text('${picklist.progressPercent.toStringAsFixed(0)}%'),
                    backgroundColor: picklist.status == 'Open'
                        ? Colors.orange
                        : Colors.green,
                    labelStyle: const TextStyle(color: Colors.white),
                  ),
                  onTap: picklist.status == 'Completed'
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) =>
                                  PickingDetailPage(picklist: picklist),
                            ),
                          ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.read<PickingProvider>().loadPicklists(),
        tooltip: 'Refresh',
        child: const Icon(Icons.refresh),
      ),
    );
  }
}

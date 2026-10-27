import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/transfer_picklist_provider.dart';
import 'transfer_picklist_detail_page.dart';

class TransferPicklistListPage extends StatefulWidget {
  const TransferPicklistListPage({super.key});

  @override
  State<TransferPicklistListPage> createState() =>
      _TransferPicklistListPageState();
}

class _TransferPicklistListPageState extends State<TransferPicklistListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<TransferPicklistProvider>().loadPicklists();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock Transfer From Picklist'),
        elevation: 2,
      ),
      body: Consumer<TransferPicklistProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.picklists.isEmpty) {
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

          return SingleChildScrollView(
            child: Column(
              children: [
                if (provider.picklists.isEmpty)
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
                            'No Picklists',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Text('No active transfer picklists'),
                        ],
                      ),
                    ),
                  )
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: provider.picklists.length,
                    itemBuilder: (context, index) {
                      final picklist = provider.picklists[index];
                      final statusColor = _getStatusColor(picklist.status);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          children: [
                            ListTile(
                              leading: Icon(
                                Icons.list,
                                color: statusColor,
                              ),
                              title: Text(picklist.picklistNumber),
                              subtitle: Text(
                                '${picklist.items.length} items',
                              ),
                              trailing: Chip(
                                label: Text(picklist.status),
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
                                              picklist.progressPercent / 100,
                                          minHeight: 8,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        '${picklist.progressPercent.toStringAsFixed(0)}%',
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
                                        provider.selectPicklist(picklist.picklistId);
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                const TransferPicklistDetailPage(),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.play_arrow),
                                      label: Text(picklist.status == 'Completed'
                                          ? 'View'
                                          : 'Process'),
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

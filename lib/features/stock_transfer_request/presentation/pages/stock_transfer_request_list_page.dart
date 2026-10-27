import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/stock_transfer_request_provider.dart';
import 'stock_transfer_request_detail_page.dart';

class StockTransferRequestListPage extends StatefulWidget {
  const StockTransferRequestListPage({super.key});

  @override
  State<StockTransferRequestListPage> createState() =>
      _StockTransferRequestListPageState();
}

class _StockTransferRequestListPageState
    extends State<StockTransferRequestListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<StockTransferRequestProvider>().loadRequests();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock Transfer Request'),
        elevation: 2,
      ),
      body: Consumer<StockTransferRequestProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.requests.isEmpty) {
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
                    onPressed: () => provider.loadRequests(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            child: Column(
              children: [
                if (provider.requests.isEmpty)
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
                            'No Requests',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Text('No transfer requests yet'),
                        ],
                      ),
                    ),
                  )
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: provider.requests.length,
                    itemBuilder: (context, index) {
                      final request = provider.requests[index];
                      final statusColor = _getStatusColor(request.status);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: Icon(
                            Icons.assignment,
                            color: statusColor,
                          ),
                          title: Text(request.requestNumber),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(request.productName),
                              Text(
                                '${request.requestedQuantity} ${request.unit} (${request.sourceBin} → ${request.destinationBin})',
                              ),
                            ],
                          ),
                          trailing: Chip(
                            label: Text(request.status),
                            backgroundColor: statusColor.withAlpha(50),
                            labelStyle: TextStyle(color: statusColor),
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) =>
                                  StockTransferRequestDetailPage(
                                    request: request,
                                  ),
                            ),
                          ),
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
      case 'Pending':
        return Colors.orange;
      case 'Approved':
        return Colors.green;
      case 'Rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/stock_transfer_request_model.dart';
import '../providers/stock_transfer_request_provider.dart';

class StockTransferRequestDetailPage extends StatefulWidget {
  final StockTransferRequest? request;

  const StockTransferRequestDetailPage({super.key, this.request});

  @override
  State<StockTransferRequestDetailPage> createState() =>
      _StockTransferRequestDetailPageState();
}

class _StockTransferRequestDetailPageState
    extends State<StockTransferRequestDetailPage> {
  late TextEditingController _quantityController;
  late TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _quantityController = TextEditingController();
    _notesController = TextEditingController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.request == null) {
        context.read<StockTransferRequestProvider>().resetForm();
      }
    });
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.request == null
            ? 'View Transfer Request'
            : 'Request ${widget.request!.requestNumber}'),
        elevation: 2,
      ),
      body: Consumer<StockTransferRequestProvider>(
        builder: (context, provider, _) {
          if (widget.request != null) {
            return _buildReadOnlyView(context, provider);
          }

          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 64,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No Request Selected',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Select a transfer request from the list to view and approve',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Back to Requests'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildReadOnlyView(
      BuildContext context, StockTransferRequestProvider provider) {
    final request = widget.request!;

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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        request.requestNumber,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Chip(
                        label: Text(request.status),
                        backgroundColor: _getStatusColor(request.status)
                            .withAlpha(50),
                        labelStyle: TextStyle(
                            color: _getStatusColor(request.status)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildInfoRow('Product', request.productName),
                  _buildInfoRow('Barcode', request.barcode),
                  _buildInfoRow(
                      'Quantity', '${request.requestedQuantity} ${request.unit}'),
                  _buildInfoRow(
                      'Source Bin',
                      request.sourceBin,
                      icon: Icons.arrow_forward,
                      iconLabel: request.destinationBin),
                  if (request.notes != null) _buildInfoRow('Notes', request.notes!),
                  const SizedBox(height: 8),
                  Text(
                    'Created: ${_formatDate(request.createdDate)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          if (request.status == 'Pending')
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final approved =
                          await provider.approveRequest(request.requestId);
                      if (!mounted) return;
                      if (approved) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Request approved'),
                              backgroundColor: Colors.green),
                        );
                        Navigator.pop(context);
                      }
                    },
                    icon: const Icon(Icons.check_circle),
                    label: const Text('Approve'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final rejected =
                          await provider.rejectRequest(request.requestId);
                      if (!mounted) return;
                      if (rejected) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Request rejected'),
                              backgroundColor: Colors.red),
                        );
                        Navigator.pop(context);
                      }
                    },
                    icon: const Icon(Icons.cancel),
                    label: const Text('Reject'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value,
      {IconData? icon, String? iconLabel}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          if (icon == null)
            Text(value)
          else
            Row(
              children: [
                Text(value),
                const SizedBox(width: 8),
                Icon(icon, size: 18),
                const SizedBox(width: 8),
                Text(iconLabel ?? ''),
              ],
            ),
        ],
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

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }
}

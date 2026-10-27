import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models/delivery_note_model.dart';
import '../providers/delivery_note_provider.dart';

class DeliveryNoteDetailPage extends StatefulWidget {
  final DeliveryNote deliveryNote;

  const DeliveryNoteDetailPage({required this.deliveryNote, super.key});

  @override
  State<DeliveryNoteDetailPage> createState() =>
      _DeliveryNoteDetailPageState();
}

class _DeliveryNoteDetailPageState extends State<DeliveryNoteDetailPage> {
  late DeliveryNoteProvider _provider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _provider = context.read<DeliveryNoteProvider>();
        _provider.selectDeliveryNote(widget.deliveryNote);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Delivery Note Review'),
        elevation: 2,
      ),
      body: Consumer<DeliveryNoteProvider>(
        builder: (context, provider, _) {
          final item = provider.currentItem;
          final isReviewed = provider.isCurrentItemReviewed;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Delivery Note',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    widget.deliveryNote.deliveryNoteNumber,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Picklist: ${widget.deliveryNote.picklistNumber}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Order: ${widget.deliveryNote.customerOrder}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              label: Text(
                                '${(provider.progressPercent).toStringAsFixed(0)}%',
                              ),
                              backgroundColor:
                                  Theme.of(context).colorScheme.primary,
                              labelStyle: const TextStyle(color: Colors.white),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: provider.progressPercent / 100,
                            minHeight: 8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Item Info Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Item ${provider.currentItemIndex + 1} of ${provider.activeDeliveryNote.items.length}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall,
                            ),
                            if (isReviewed)
                              Icon(
                                Icons.check_circle,
                                color: Colors.green,
                                size: 24,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.productName,
                          style:
                              Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Barcode: ${item.barcode}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.blue.withAlpha(25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Picked Quantity:',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    '${item.pickedQuantity} ${item.unit}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Bin Location:',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  Text(
                                    item.binLocation,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Review Step
                _ReviewCard(
                  item: item,
                  provider: provider,
                ),
                const SizedBox(height: 24),

                // Navigation buttons
                Row(
                  children: [
                    if (provider.currentItemIndex > 0)
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => provider.previousItem(),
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
                    if (provider.currentItemIndex <
                        provider.activeDeliveryNote.items.length - 1)
                      Expanded(
                        child: ElevatedButton(
                          onPressed:
                              isReviewed ? () => provider.nextItem() : null,
                          child: const Text('Next Item'),
                        ),
                      )
                    else
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isReviewed
                              ? () => _confirmDeliveryNote(context, provider)
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                          ),
                          child: const Text(
                            'Create Delivery Note',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDeliveryNote(
      BuildContext context, DeliveryNoteProvider provider) async {
    final success = await provider.confirmDeliveryNote();
    if (context.mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Delivery note created successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.error ?? 'Failed to create delivery note'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

class _ReviewCard extends StatelessWidget {
  final DeliveryNoteItem item;
  final DeliveryNoteProvider provider;

  const _ReviewCard({
    required this.item,
    required this.provider,
  });

  @override
  Widget build(BuildContext context) {
    final isReviewed =
        provider.reviewedItems.containsKey(item.itemId);

    return Card(
      child: Column(
        children: [
          Container(
            color: isReviewed
                ? Colors.green
                : Theme.of(context).colorScheme.primary,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.white,
                  child: Text(
                    '✓',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Verify Picked Quantity',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isReviewed)
                  const Icon(
                    Icons.check,
                    color: Colors.white,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withAlpha(25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Quantity to deliver: ${item.pickedQuantity} ${item.unit}',
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: isReviewed
                      ? null
                      : () => provider.confirmItemReview(item.itemId),
                  icon: Icon(
                    isReviewed ? Icons.check_circle : Icons.done_all,
                  ),
                  label: Text(
                    isReviewed
                        ? 'Quantity Verified ✓'
                        : 'Confirm Quantity for Delivery',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isReviewed
                        ? Colors.green
                        : Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

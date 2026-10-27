import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/delivery_note_provider.dart';
import 'delivery_note_detail_page.dart';

class DeliveryNoteListPage extends StatefulWidget {
  const DeliveryNoteListPage({super.key});

  @override
  State<DeliveryNoteListPage> createState() => _DeliveryNoteListPageState();
}

class _DeliveryNoteListPageState extends State<DeliveryNoteListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<DeliveryNoteProvider>().loadDeliveryNotes();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Delivery Note From Picklist'),
        elevation: 2,
      ),
      body: Consumer<DeliveryNoteProvider>(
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
                    onPressed: () => provider.loadDeliveryNotes(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          if (provider.deliveryNotes.isEmpty) {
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
                    'No Delivery Notes',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text('No completed picklists ready for delivery'),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => provider.loadDeliveryNotes(),
                    child: const Text('Refresh'),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: provider.deliveryNotes.length,
            itemBuilder: (context, index) {
              final deliveryNote = provider.deliveryNotes[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: Icon(
                    Icons.local_shipping,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(deliveryNote.deliveryNoteNumber),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text('Picklist: ${deliveryNote.picklistNumber}'),
                      Text('Order: ${deliveryNote.customerOrder}'),
                      Text('Items: ${deliveryNote.items.length}'),
                    ],
                  ),
                  trailing: Chip(
                    label: Text(deliveryNote.status),
                    backgroundColor: Colors.blue,
                    labelStyle: const TextStyle(color: Colors.white),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) =>
                          DeliveryNoteDetailPage(deliveryNote: deliveryNote),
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
            context.read<DeliveryNoteProvider>().loadDeliveryNotes(),
        tooltip: 'Refresh',
        child: const Icon(Icons.refresh),
      ),
    );
  }
}

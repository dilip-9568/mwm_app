import '../models/delivery_note_model.dart';

class MockDeliveryNoteService {
  Future<List<DeliveryNote>> getEligiblePicklists() async {
    await Future.delayed(const Duration(seconds: 1));

    return [
      DeliveryNote(
        deliveryNoteId: 'DN001',
        deliveryNoteNumber: 'DN-2026-001',
        createdDate: DateTime.now(),
        customerOrder: 'CO-5002',
        picklistNumber: 'PL-1002',
        warehouse: 'Main Warehouse',
        items: [
          DeliveryNoteItem(
            itemId: 'ITEM003',
            productName: 'Product C - Packaging',
            barcode: '3333333333333',
            pickedQuantity: 20,
            unit: 'box',
            binLocation: 'C03',
          ),
        ],
        status: 'Ready',
        progressPercent: 100.0,
      ),
      DeliveryNote(
        deliveryNoteId: 'DN002',
        deliveryNoteNumber: 'DN-2026-002',
        createdDate: DateTime.now().subtract(const Duration(hours: 1)),
        customerOrder: 'CO-5001',
        picklistNumber: 'PL-1001',
        warehouse: 'Main Warehouse',
        items: [
          DeliveryNoteItem(
            itemId: 'ITEM001',
            productName: 'Product A - Electronics',
            barcode: '1111111111111',
            pickedQuantity: 10,
            unit: 'pcs',
            binLocation: 'A01',
          ),
          DeliveryNoteItem(
            itemId: 'ITEM002',
            productName: 'Product B - Components',
            barcode: '2222222222222',
            pickedQuantity: 5,
            unit: 'pcs',
            binLocation: 'B02',
          ),
        ],
        status: 'Ready',
        progressPercent: 100.0,
      ),
    ];
  }

  Future<DeliveryNote?> getDeliveryNoteById(String deliveryNoteId) async {
    await Future.delayed(const Duration(milliseconds: 500));

    final deliveryNotes = await getEligiblePicklists();
    try {
      return deliveryNotes.firstWhere((d) => d.deliveryNoteId == deliveryNoteId);
    } catch (e) {
      return null;
    }
  }

  Future<bool> confirmDeliveryNote(String deliveryNoteId) async {
    await Future.delayed(const Duration(seconds: 1));
    return true;
  }
}

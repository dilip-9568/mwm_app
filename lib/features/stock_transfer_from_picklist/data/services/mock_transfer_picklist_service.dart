import '../models/transfer_picklist_model.dart';

class MockTransferPicklistService {
  static final List<TransferPicklist> _picklists = [
    TransferPicklist(
      picklistId: 'TP001',
      picklistNumber: 'TP-2026-001',
      createdDate: DateTime.now(),
      status: 'Open',
      items: [
        TransferPicklistItem(
          itemId: 'TPI001',
          productName: 'Product A - Electronics',
          barcode: '1111111111111',
          quantity: 20,
          unit: 'pcs',
          sourceBin: 'A01',
          destinationBin: 'B05',
          status: 'Pending',
        ),
        TransferPicklistItem(
          itemId: 'TPI002',
          productName: 'Product B - Components',
          barcode: '2222222222222',
          quantity: 15,
          unit: 'pcs',
          sourceBin: 'B01',
          destinationBin: 'C01',
          status: 'Pending',
        ),
      ],
    ),
    TransferPicklist(
      picklistId: 'TP002',
      picklistNumber: 'TP-2026-002',
      createdDate: DateTime.now().subtract(const Duration(hours: 2)),
      status: 'Completed',
      items: [
        TransferPicklistItem(
          itemId: 'TPI003',
          productName: 'Product C - Packaging',
          barcode: '3333333333333',
          quantity: 50,
          unit: 'box',
          sourceBin: 'C02',
          destinationBin: 'D01',
          status: 'Completed',
        ),
      ],
    ),
  ];

  Future<List<TransferPicklist>> getActivePicklists() async {
    await Future.delayed(const Duration(seconds: 1));
    return _picklists.where((p) => p.status != 'Completed').toList();
  }

  Future<List<TransferPicklist>> getAllPicklists() async {
    await Future.delayed(const Duration(seconds: 1));
    return List.from(_picklists);
  }

  Future<TransferPicklist?> getPicklistById(String picklistId) async {
    await Future.delayed(const Duration(milliseconds: 500));
    try {
      return _picklists.firstWhere((p) => p.picklistId == picklistId);
    } catch (e) {
      return null;
    }
  }

  Future<bool> confirmItemTransfer({
    required String picklistId,
    required String itemId,
    required int actualQuantity,
  }) async {
    await Future.delayed(const Duration(milliseconds: 500));

    try {
      final picklistIndex =
          _picklists.indexWhere((p) => p.picklistId == picklistId);
      if (picklistIndex < 0) return false;

      final picklist = _picklists[picklistIndex];
      final itemIndex =
          picklist.items.indexWhere((item) => item.itemId == itemId);
      if (itemIndex < 0) return false;

      final oldItem = picklist.items[itemIndex];
      picklist.items[itemIndex] = TransferPicklistItem(
        itemId: oldItem.itemId,
        productName: oldItem.productName,
        barcode: oldItem.barcode,
        quantity: actualQuantity,
        unit: oldItem.unit,
        sourceBin: oldItem.sourceBin,
        destinationBin: oldItem.destinationBin,
        status: 'Completed',
      );

      // Update picklist status if all items completed
      if (picklist.items.every((item) => item.status == 'Completed')) {
        _picklists[picklistIndex] = TransferPicklist(
          picklistId: picklist.picklistId,
          picklistNumber: picklist.picklistNumber,
          createdDate: picklist.createdDate,
          items: picklist.items,
          status: 'Completed',
        );
      } else {
        _picklists[picklistIndex] = TransferPicklist(
          picklistId: picklist.picklistId,
          picklistNumber: picklist.picklistNumber,
          createdDate: picklist.createdDate,
          items: picklist.items,
          status: 'In Progress',
        );
      }

      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> completePicklist(String picklistId) async {
    await Future.delayed(const Duration(milliseconds: 500));

    try {
      final index = _picklists.indexWhere((p) => p.picklistId == picklistId);
      if (index >= 0) {
        final picklist = _picklists[index];
        _picklists[index] = TransferPicklist(
          picklistId: picklist.picklistId,
          picklistNumber: picklist.picklistNumber,
          createdDate: picklist.createdDate,
          items: picklist.items,
          status: 'Completed',
        );
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }
}

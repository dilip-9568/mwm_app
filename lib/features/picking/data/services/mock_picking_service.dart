import '../models/picking_model.dart';

class MockPickingService {
  Future<List<Picklist>> getActivePicking() async {
    await Future.delayed(const Duration(seconds: 1));

    return [
      Picklist(
        picklistId: 'PL001',
        picklistNumber: 'PL-1001',
        createdDate: DateTime.now(),
        customerOrder: 'CO-5001',
        warehouse: 'Main Warehouse',
        items: [
          PicklistItem(
            itemId: 'ITEM001',
            productName: 'Product A - Electronics',
            barcode: '1111111111111',
            requiredQuantity: 10,
            pickedQuantity: 0,
            unit: 'pcs',
            binLocation: 'A01',
            status: 'Pending',
          ),
          PicklistItem(
            itemId: 'ITEM002',
            productName: 'Product B - Components',
            barcode: '2222222222222',
            requiredQuantity: 5,
            pickedQuantity: 0,
            unit: 'pcs',
            binLocation: 'B02',
            status: 'Pending',
          ),
        ],
        status: 'Open',
        progressPercent: 0.0,
      ),
      Picklist(
        picklistId: 'PL002',
        picklistNumber: 'PL-1002',
        createdDate: DateTime.now().subtract(const Duration(hours: 2)),
        customerOrder: 'CO-5002',
        warehouse: 'Main Warehouse',
        items: [
          PicklistItem(
            itemId: 'ITEM003',
            productName: 'Product C - Packaging',
            barcode: '3333333333333',
            requiredQuantity: 20,
            pickedQuantity: 20,
            unit: 'box',
            binLocation: 'C03',
            status: 'Picked',
          ),
        ],
        status: 'Completed',
        progressPercent: 100.0,
      ),
    ];
  }

  Future<Picklist?> getPicklistById(String picklistId) async {
    await Future.delayed(const Duration(milliseconds: 500));

    final picklists = await getActivePicking();
    try {
      return picklists.firstWhere((p) => p.picklistId == picklistId);
    } catch (e) {
      return null;
    }
  }

  Future<bool> confirmPicking(String picklistId) async {
    await Future.delayed(const Duration(seconds: 1));
    return true;
  }
}

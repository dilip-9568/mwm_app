import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_document_repositories.dart';

// U_stType rules from "Updating Mandatory fields" v2.1 and the goods in
// transit flow from "BC_Stock Transfer with Transit" v1.1.
void main() {
  group('transferTypeFor', () {
    test('a request without a type is not turned into Internal (I)', () {
      expect(transferTypeFor(null), isNull);
      expect(transferTypeFor(''), isNull);
      // The default value is copied as it is.
      expect(transferTypeFor('-1'), '-1');
    });

    test("a request's type is copied", () {
      expect(transferTypeFor('I'), 'I');
      expect(transferTypeFor('B'), 'B');
      expect(transferTypeFor('C'), 'C');
      expect(transferTypeFor(' J '), 'J');
    });

    test('receiving a branch transit request (T) is Branch Transfer Received (R)', () {
      expect(transferTypeFor('T'), 'R');
    });
  });

  group('gitRequestTypeFor', () {
    test('branch transfer goes on as Branch Transfer Transit, consignment as Consignment Transit', () {
      expect(gitRequestTypeFor('B'), 'T');
      expect(gitRequestTypeFor('C'), 'S');
      expect(gitRequestTypeFor('A'), 'S');
    });

    test('other types, and the transit requests themselves, start no GIT request', () {
      for (final t in [null, '', '-1', 'I', 'T', 'S', 'R', 'D', 'J']) {
        expect(gitRequestTypeFor(t), isNull, reason: '$t');
      }
    });
  });

  group('gitRequestBody', () {
    final transferLines = [
      {
        'ItemCode': 'Test1',
        'Quantity': 10.0,
        'FromWarehouseCode': '1MGS',
        'WarehouseCode': 'GIT',
        'BatchNumbers': [
          {'BatchNumber': 'B1', 'Quantity': 6.0, 'ExpiryDate': '2027-01-01'},
          {'BatchNumber': 'B2', 'Quantity': 4.0},
        ],
        'StockTransferLinesBinAllocations': [
          {'BinAbsEntry': 5, 'Quantity': 10.0},
        ],
      },
      {
        'ItemCode': 'Ser1',
        'Quantity': 1.0,
        'SerialNumbers': [
          {'SystemSerialNumber': 7, 'InternalSerialNumber': 'S7', 'Quantity': 1},
        ],
      },
      {'ItemCode': 'Plain', 'Quantity': 3.0},
    ];

    test('moves each line from the GIT warehouse to its destination with the same batches and serials', () {
      final body = gitRequestBody(
        type: 'T',
        gitWarehouse: 'GIT',
        transferLines: transferLines,
        destinations: {0: '2MGS', 1: '2MGS', 2: '2RMS'},
        comments: 'CIT MWM · GIT',
        dates: {'DocDate': '2022-12-31'},
      )!;

      expect(body['U_stType'], 'T');
      expect(body['FromWarehouse'], 'GIT');
      expect(body['ToWarehouse'], '2MGS');
      expect(body['DocDate'], '2022-12-31');
      expect(body['StockTransferLines'], [
        {
          'ItemCode': 'Test1',
          'Quantity': 10.0,
          'FromWarehouseCode': 'GIT',
          'WarehouseCode': '2MGS',
          'BatchNumbers': [
            {'BatchNumber': 'B1', 'Quantity': 6.0},
            {'BatchNumber': 'B2', 'Quantity': 4.0},
          ],
        },
        {
          'ItemCode': 'Ser1',
          'Quantity': 1.0,
          'FromWarehouseCode': 'GIT',
          'WarehouseCode': '2MGS',
          'SerialNumbers': [
            {'SystemSerialNumber': 7, 'InternalSerialNumber': 'S7', 'Quantity': 1},
          ],
        },
        {'ItemCode': 'Plain', 'Quantity': 3.0, 'FromWarehouseCode': 'GIT', 'WarehouseCode': '2RMS'},
      ]);
    });

    test('lines without a destination, or bound for the GIT warehouse, are left out', () {
      final body = gitRequestBody(
        type: 'S',
        gitWarehouse: 'GIT',
        transferLines: transferLines,
        destinations: {0: '', 1: 'GIT', 2: 'zA262'},
        comments: '',
      )!;
      expect([for (final l in body['StockTransferLines'] as List) l['ItemCode']], ['Plain']);
      expect(body['ToWarehouse'], 'zA262');
    });

    test('no destination at all gives no request', () {
      expect(
        gitRequestBody(type: 'T', gitWarehouse: 'GIT', transferLines: transferLines, destinations: {}, comments: ''),
        isNull,
      );
    });

    test('the type is left out when the company has no U_stType on requests', () {
      final body = gitRequestBody(
        type: 'T',
        gitWarehouse: 'GIT',
        transferLines: transferLines,
        destinations: {2: '2RMS'},
        comments: '',
        withType: false,
      )!;
      expect(body.containsKey('U_stType'), isFalse);
    });
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_document_repositories.dart';

void main() {
  test('one batch picked from two bins gives one batch row and two bin rows (client example)', () {
    // Pick list 3 line 0: 5 from MGS9099 (AbsEntry 11) then 5 from
    // MGS10101B (AbsEntry 375), both batch 6900000006.
    final line0 = pickListLine(
      0,
      10,
      [
        (binAbs: 11, batch: '6900000006', serial: null, qty: 5),
        (binAbs: 375, batch: '6900000006', serial: null, qty: 5),
      ],
      binManaged: true,
    );
    final line1 = pickListLine(1, 10, [(binAbs: 11, batch: '6900000014', serial: null, qty: 10)], binManaged: true);

    // Exactly the body the client sent as the expected PATCH PickLists(3).
    final expected = jsonDecode('''
{
  "PickListsLines": [
    {
      "LineNumber": 0,
      "PickedQuantity": 10.0,
      "DocumentLinesBinAllocations": [
        { "BinAbsEntry": 11,  "Quantity": 5.0, "SerialAndBatchNumbersBaseLine": 0, "AllowNegativeQuantity": "tNO", "BaseLineNumber": 0 },
        { "BinAbsEntry": 375, "Quantity": 5.0, "SerialAndBatchNumbersBaseLine": 0, "AllowNegativeQuantity": "tNO", "BaseLineNumber": 0 }
      ],
      "BatchNumbers": [
        { "BatchNumber": "6900000006", "Quantity": 10.0, "BaseLineNumber": 0 }
      ],
      "SerialNumbers": []
    },
    {
      "LineNumber": 1,
      "PickedQuantity": 10.0,
      "DocumentLinesBinAllocations": [
        { "BinAbsEntry": 11, "Quantity": 10.0, "SerialAndBatchNumbersBaseLine": 0, "AllowNegativeQuantity": "tNO", "BaseLineNumber": 1 }
      ],
      "BatchNumbers": [
        { "BatchNumber": "6900000014", "Quantity": 10.0, "BaseLineNumber": 1 }
      ],
      "SerialNumbers": []
    }
  ]
}''');

    expect(jsonDecode(jsonEncode({'PickListsLines': [line0, line1]})), expected);
  });

  test('pick list 8: 3 of 6900000010 and 2 of 6900000008 in MGS10802B (AbsEntry 13)', () {
    final line = pickListLine(
      1,
      5,
      [
        (binAbs: 13, batch: '6900000010', serial: null, qty: 3),
        (binAbs: 13, batch: '6900000008', serial: null, qty: 2),
      ],
      binManaged: true,
    );

    expect(line['PickedQuantity'], 5);
    expect(line['BatchNumbers'], [
      {'BatchNumber': '6900000010', 'Quantity': 3.0, 'BaseLineNumber': 1},
      {'BatchNumber': '6900000008', 'Quantity': 2.0, 'BaseLineNumber': 1},
    ]);
    expect(line['DocumentLinesBinAllocations'], [
      {'BinAbsEntry': 13, 'Quantity': 3.0, 'SerialAndBatchNumbersBaseLine': 0, 'AllowNegativeQuantity': 'tNO', 'BaseLineNumber': 1},
      {'BinAbsEntry': 13, 'Quantity': 2.0, 'SerialAndBatchNumbersBaseLine': 1, 'AllowNegativeQuantity': 'tNO', 'BaseLineNumber': 1},
    ]);
  });

  test('two batches in one bin point at their own batch row', () {
    final line = pickListLine(
      0,
      10,
      [
        (binAbs: 11, batch: 'B1', serial: null, qty: 4),
        (binAbs: 11, batch: 'B2', serial: null, qty: 6),
      ],
      binManaged: true,
    );

    expect(line['BatchNumbers'], [
      {'BatchNumber': 'B1', 'Quantity': 4.0, 'BaseLineNumber': 0},
      {'BatchNumber': 'B2', 'Quantity': 6.0, 'BaseLineNumber': 0},
    ]);
    expect([for (final a in line['DocumentLinesBinAllocations']! as List) (a as Map)['SerialAndBatchNumbersBaseLine']], [0, 1]);
  });

  group('sales order lines (PATCH Orders before the pick list)', () {
    Json orderLine(int n, String item, {List<Json> batches = const [], List<Json> bins = const []}) => {
          'LineNum': n,
          'ItemCode': item,
          'WarehouseCode': 'MGS',
          'Quantity': 10.0,
          'BatchNumbers': batches,
          'DocumentLinesBinAllocations': bins,
          'SerialNumbers': const <Json>[],
        };
    // Bin stock per batch in MGS.
    const stock = <String, List<BinStock>>{
      '6900000010': [(binAbs: 13, qty: 5), (binAbs: 20, qty: 30)],
      '6900000014': [(binAbs: 11, qty: 40)],
    };
    Future<List<BinStock>> binStock(String item, String whs, String batch) async => stock[batch] ?? const [];

    test('every line is sent with item, warehouse, quantity, batches and complete bins (client example)', () async {
      final lines = [
        orderLine(0, '01HXX000Y1-0360'),
        orderLine(1, '01HXX000Y1-0518', batches: [
          {'BatchNumber': '6900000007', 'Quantity': 10.0},
        ], bins: [
          {'BinAbsEntry': 11, 'Quantity': 10.0, 'SerialAndBatchNumbersBaseLine': 0},
        ]),
        orderLine(2, '02HXX000R2-0518', batches: [
          {'BatchNumber': '6900000010', 'Quantity': 10.0},
        ]),
        orderLine(3, '07HX000WH6-0546', batches: [
          {'BatchNumber': '6900000014', 'Quantity': 10.0},
        ]),
      ];
      final out = await baseDocumentLines(
        lines,
        {
          0: [
            (binAbs: 341, batch: '6900000006', serial: null, qty: 4),
            (binAbs: 375, batch: '6900000006', serial: null, qty: 4),
            (binAbs: 400, batch: '6900000006', serial: null, qty: 2),
          ],
          2: [(binAbs: 13, batch: '6900000010', serial: null, qty: 5)],
        },
        binManaged: (_) => true,
        binStock: binStock,
      );

      Json bin(int abs, double q, int line) => {
            'BinAbsEntry': abs,
            'Quantity': q,
            'AllowNegativeQuantity': 'tNO',
            'SerialAndBatchNumbersBaseLine': 0,
            'BaseLineNumber': line,
          };
      Json line(int n, String item, String batch, List<Json> bins) => {
            'LineNum': n,
            'ItemCode': item,
            'WarehouseCode': 'MGS',
            'Quantity': 10.0,
            'BatchNumbers': [
              {'BatchNumber': batch, 'Quantity': 10.0},
            ],
            'DocumentLinesBinAllocations': bins,
          };
      expect(jsonDecode(jsonEncode({'DocumentLines': out})), {
        'DocumentLines': [
          line(0, '01HXX000Y1-0360', '6900000006', [bin(341, 4, 0), bin(375, 4, 0), bin(400, 2, 0)]),
          line(1, '01HXX000Y1-0518', '6900000007', [bin(11, 10, 1)]),
          line(2, '02HXX000R2-0518', '6900000010', [bin(13, 5, 2), bin(20, 5, 2)]),
          line(3, '07HX000WH6-0546', '6900000014', [bin(11, 10, 3)]),
        ],
      });
    });

    test('a picked serial is allocated on the order line with its system number and bin', () async {
      // Device case: X00640 (SysNumber 3) of 1010ABC-0638 picked in MGS10102A
      // (AbsEntry 397) on pick list 16. Without it on SO 11 SAP refused the
      // pick list with -4014 "Cannot add row without complete selection".
      final out = await baseDocumentLines(
        [
          {
            'LineNum': 0,
            'ItemCode': '1010ABC-0638',
            'WarehouseCode': 'MGS',
            'Quantity': 2.0,
            'BatchNumbers': const <Json>[],
            'DocumentLinesBinAllocations': const <Json>[],
            'SerialNumbers': const <Json>[],
          },
        ],
        {
          0: [(binAbs: 397, batch: null, serial: 'X00640', qty: 1)],
        },
        binManaged: (_) => true,
        binStock: binStock,
        sysNumbers: const {
          '1010ABC-0638': {'X00640': 3},
        },
      );
      expect(jsonDecode(jsonEncode({'DocumentLines': out})), {
        'DocumentLines': [
          {
            'LineNum': 0,
            'ItemCode': '1010ABC-0638',
            'WarehouseCode': 'MGS',
            'Quantity': 2.0,
            'SerialNumbers': [
              {'SystemSerialNumber': 3, 'InternalSerialNumber': 'X00640', 'Quantity': 1},
            ],
            'DocumentLinesBinAllocations': [
              {
                'BinAbsEntry': 397,
                'Quantity': 1.0,
                'AllowNegativeQuantity': 'tNO',
                'SerialAndBatchNumbersBaseLine': 0,
                'BaseLineNumber': 0,
              },
            ],
          },
        ],
      });

      // Saved again: the order already holds it, so nothing is sent.
      final again = await baseDocumentLines(
        [
          {
            'LineNum': 0,
            'ItemCode': '1010ABC-0638',
            'WarehouseCode': 'MGS',
            'Quantity': 2.0,
            'SerialNumbers': [
              {'SystemSerialNumber': 3, 'InternalSerialNumber': 'X00640', 'Quantity': 1.0},
            ],
            'DocumentLinesBinAllocations': [
              {'BinAbsEntry': 397, 'Quantity': 1.0, 'SerialAndBatchNumbersBaseLine': 0},
            ],
          },
        ],
        {
          0: [(binAbs: 397, batch: null, serial: 'X00640', qty: 1)],
        },
        binManaged: (_) => true,
        binStock: binStock,
        sysNumbers: const {
          '1010ABC-0638': {'X00640': 3},
        },
      );
      expect(again, isNull);
    });

    test('nothing is sent when the order already holds the picked batches and bins', () async {
      final out = await baseDocumentLines(
        [
          orderLine(0, 'A', batches: [
            {'BatchNumber': 'B1', 'Quantity': 10.0},
          ], bins: [
            {'BinAbsEntry': 11, 'Quantity': 10.0, 'SerialAndBatchNumbersBaseLine': 0},
          ]),
        ],
        {
          0: [(binAbs: 11, batch: 'B1', serial: null, qty: 10)],
        },
        binManaged: (_) => true,
        binStock: binStock,
      );
      expect(out, isNull);
    });

    test('a batch no bin can cover is refused before SAP is called', () async {
      expect(
        baseDocumentLines(
          [
            orderLine(0, 'A', batches: [
              {'BatchNumber': 'NOSTOCK', 'Quantity': 10.0},
            ]),
          ],
          {
            0: [(binAbs: 11, batch: 'NOSTOCK', serial: null, qty: 4)],
          },
          binManaged: (_) => true,
          binStock: binStock,
        ),
        throwsA(isA<SapException>()),
      );
    });
  });

  test('a reset line sends empty collections', () {
    final line = pickListLine(2, 0, const [], binManaged: true);

    expect(line['DocumentLinesBinAllocations'], isEmpty);
    expect(line['BatchNumbers'], isEmpty);
    expect(line['SerialNumbers'], isEmpty);
  });

  test('a picked serial goes with its system number and points its bin row at it', () {
    // Device case: 2401010ABC-0638 · 21 X00640 scanned in MGS10102A. With
    // only InternalSerialNumber SAP refused it with 1980000073 'Serial
    // number "" of item "1010ABC-0638" does not exist in bin location'.
    final line = pickListLine(
      0,
      1,
      [(binAbs: 412, batch: null, serial: 'X00640', qty: 1)],
      binManaged: true,
      sysNumbers: const {'X00640': 7},
    );

    expect(line['SerialNumbers'], [
      {'SystemSerialNumber': 7, 'InternalSerialNumber': 'X00640', 'Quantity': 1, 'BaseLineNumber': 0},
    ]);
    expect(line['BatchNumbers'], isEmpty);
    expect(line['DocumentLinesBinAllocations'], [
      {
        'BinAbsEntry': 412,
        'Quantity': 1.0,
        'SerialAndBatchNumbersBaseLine': 0,
        'AllowNegativeQuantity': 'tNO',
        'BaseLineNumber': 0,
      },
    ]);
  });

  test('a new serial (receipt) has no system number yet', () {
    expect(serialRow('NEW1', const {}), {'InternalSerialNumber': 'NEW1', 'Quantity': 1});
  });

  group('scanned batches SAP does not hold', () {
    final pl = PickList(
      absEntry: 8,
      salesOrderNum: 4,
      customer: const BusinessPartner(cardCode: 'C1', name: 'Customer', city: ''),
      shipTo: '',
      pickDate: DateTime(2026),
      warehouseCode: 'MGS',
      lines: const [PickLine(lineNum: 2, itemCode: '02HXX000R2-0518', binCode: 'MGS10802A', requiredQty: 10)],
    );
    const known = {
      '02HXX000R2-0518|MGS': {'6900000010'},
    };

    test('are named with item, batch, quantity and bin (pick list 8)', () {
      final message = unknownBatchesMessage(pl, const [
        PickInput(lineNum: 2, pickedQty: 5, binCode: 'MGS10802B', batchesByBin: {
          'MGS10802A': {'6900000010': 3},
          'MGS10802B': {'6900000005': 1, '6900000004': 1},
        }),
      ], known);

      expect(message, contains('These batches are not in SAP'));
      expect(message, contains('Batch 6900000005 · Qty 1 · Bin MGS10802B'));
      expect(message, contains('Batch 6900000004 · Qty 1 · Bin MGS10802B'));
      expect(message, isNot(contains('6900000010')));
      expect(message, contains('Nothing was saved.'));
    });

    test('none when every scanned batch is in SAP', () {
      expect(
        unknownBatchesMessage(pl, const [
          PickInput(lineNum: 2, pickedQty: 3, binCode: 'MGS10802A', batchesByBin: {
            'MGS10802A': {'6900000010': 3},
          }),
        ], known),
        isNull,
      );
    });
  });
}

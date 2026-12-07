import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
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

  test('a reset line sends empty collections', () {
    final line = pickListLine(2, 0, const [], binManaged: true);

    expect(line['DocumentLinesBinAllocations'], isEmpty);
    expect(line['BatchNumbers'], isEmpty);
    expect(line['SerialNumbers'], isEmpty);
  });
}

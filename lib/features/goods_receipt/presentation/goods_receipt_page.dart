import 'package:flutter/material.dart';

import '../../../shared/models/transaction.dart';
import '../../../shared/transaction/tx_session_page.dart';

/// Goods Receipt (OIGN): receive items without a base document into a
/// destination bin. Defaults to the receiving dock of the user's warehouse.
class GoodsReceiptPage extends StatelessWidget {
  const GoodsReceiptPage({super.key});

  @override
  Widget build(BuildContext context) {
    return TxSessionPage(
      kind: TxKind.goodsReceipt,
      demoBarcodes: (d, s) {
        final now = DateTime.now();
        return [
          d.item('FAS-1001'),
          d.gs1('BRG-2001', batch: 'B2411-031', count: 24),
          d.gs1('LUB-8001', batch: 'L2410-310', expiry: now.add(const Duration(days: 540))),
          d.gs1('HYD-3010', serial: 'SN-HYD3010-0101'),
          d.gs1('HYD-3010', serial: 'SN-HYD3010-0102'),
          d.pallet(1),
          d.item('PKG-6003'),
          d.bin('01-A-03-02'),
          d.serial('SN-HYD3010-0007'),
          d.invalid,
        ];
      },
    );
  }
}

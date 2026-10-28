import 'package:flutter/material.dart';

import '../../../shared/models/transaction.dart';
import '../../../shared/transaction/tx_session_page.dart';

/// Stock Transfer (OWTR) bin to bin. Scan the source bin, the destination
/// bin, then the items. Both locations lock after scanning.
class StockTransferPage extends StatelessWidget {
  const StockTransferPage({super.key});

  @override
  Widget build(BuildContext context) {
    return TxSessionPage(
      kind: TxKind.stockTransfer,
      demoBarcodes: (d, s) => [
        if (s.from == null) d.bin('01-B-02-03'),
        if (s.to == null) d.bin('01-B-03-01'),
        d.gs1('BRG-2001', batch: 'B2410-017', count: 10),
        d.item('BRG-2001'),
        d.pallet(2),
        d.bin('01-C-01-01'),
        d.invalid,
      ],
    );
  }
}

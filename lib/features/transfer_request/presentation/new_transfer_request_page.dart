import 'package:flutter/material.dart';

import '../../../shared/models/transaction.dart';
import '../../../shared/transaction/tx_session_page.dart';

/// Create an Inventory Transfer Request (OWTQ) between warehouses.
class NewTransferRequestPage extends StatelessWidget {
  const NewTransferRequestPage({super.key});

  @override
  Widget build(BuildContext context) {
    return TxSessionPage(
      kind: TxKind.transferRequest,
      demoBarcodes: (d, s) => [
        if (s.to == null) d.warehouse('02'),
        d.item('FAS-1002'),
        d.item('ELE-4001'),
        d.gs1('BRG-2001', batch: 'B2410-017', count: 12),
        d.item('SAF-7001'),
        d.warehouse('04'),
        d.invalid,
      ],
    );
  }
}

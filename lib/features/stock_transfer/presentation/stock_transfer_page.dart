import 'package:flutter/material.dart';

import '../../../shared/models/transaction.dart';
import '../../../shared/transaction/tx_session_page.dart';

/// Stock Transfer (OWTR) bin to bin. Scan the source bin, the destination
/// bin, then the items. Both locations lock after scanning.
class StockTransferPage extends StatelessWidget {
  const StockTransferPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const TxSessionPage(kind: TxKind.stockTransfer);
  }
}

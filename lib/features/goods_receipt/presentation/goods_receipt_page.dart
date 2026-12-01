import 'package:flutter/material.dart';

import '../../../shared/models/transaction.dart';
import '../../../shared/transaction/tx_session_page.dart';

/// Goods Receipt (OIGN): receive items without a base document into a
/// destination bin. Starts without a bin; the user picks (F1) or scans one first.
class GoodsReceiptPage extends StatelessWidget {
  const GoodsReceiptPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const TxSessionPage(kind: TxKind.goodsReceipt);
  }
}

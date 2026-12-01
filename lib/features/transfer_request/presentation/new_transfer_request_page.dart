import 'package:flutter/material.dart';

import '../../../shared/models/transaction.dart';
import '../../../shared/transaction/tx_session_page.dart';

/// Create an Inventory Transfer Request (OWTQ) between warehouses.
class NewTransferRequestPage extends StatelessWidget {
  const NewTransferRequestPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const TxSessionPage(kind: TxKind.transferRequest);
  }
}

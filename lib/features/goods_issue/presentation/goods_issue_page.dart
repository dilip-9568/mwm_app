import 'package:flutter/material.dart';

import '../../../shared/models/transaction.dart';
import '../../../shared/transaction/tx_session_page.dart';

/// Goods Issue (OIGE): issue stock from a source bin, validated against
/// the stock available in that bin.
class GoodsIssuePage extends StatelessWidget {
  const GoodsIssuePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const TxSessionPage(kind: TxKind.goodsIssue);
  }
}

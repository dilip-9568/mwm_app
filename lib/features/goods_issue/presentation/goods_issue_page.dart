import 'package:flutter/material.dart';

import '../../../shared/models/transaction.dart';
import '../../../shared/transaction/tx_session_page.dart';

/// Goods Issue (OIGE): issue stock from a source bin, validated against
/// the stock available in that bin.
class GoodsIssuePage extends StatelessWidget {
  const GoodsIssuePage({super.key});

  @override
  Widget build(BuildContext context) {
    return TxSessionPage(
      kind: TxKind.goodsIssue,
      demoBarcodes: (d, s) => [
        if (s.from == null) d.bin('01-B-02-03'),
        d.gs1('BRG-2001', batch: 'B2410-017', count: 6),
        d.item('BRG-2001'),
        d.gs1('BRG-2001', batch: 'B2410-017', count: 500),
        d.serial('SN-HYD3010-0007'),
        d.item('FAS-1001'),
        d.bin('01-A-01-02'),
        d.invalid,
      ],
    );
  }
}

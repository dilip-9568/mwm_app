import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../shared/models/documents.dart';
import '../shared/models/user.dart';

/// Top-level navigation sections.
enum NavSection { goodsIn, picking, goodsOut, stockMovement, information, printing }

extension NavSectionX on NavSection {
  String title(AppLocalizations l) => switch (this) {
        NavSection.goodsIn => l.sectionGoodsIn,
        NavSection.picking => l.sectionPicking,
        NavSection.goodsOut => l.sectionGoodsOut,
        NavSection.stockMovement => l.sectionStockMovement,
        NavSection.information => l.sectionInformation,
        NavSection.printing => l.sectionPrinting,
      };
}

/// The Stock Info page of [itemCode], which may hold a `/` (`40UG7850M/UK`).
String stockInfoPath(String itemCode) => '${AppModule.stockInfo.route}/${Uri.encodeComponent(itemCode)}';

/// Every warehouse operation, with its route and SAP document type.
/// Single source of truth for the dashboard, drawer and router.
enum AppModule {
  goodsReceipt(NavSection.goodsIn, '/goods-receipt', Icons.move_to_inbox_rounded, SapObject.goodsReceipt),
  goodsReceiptPo(NavSection.goodsIn, '/goods-receipt-po', Icons.inventory_rounded, SapObject.goodsReceiptPo),
  picking(NavSection.picking, '/picking', Icons.playlist_add_check_rounded, SapObject.pickList),
  delivery(NavSection.goodsOut, '/delivery', Icons.local_shipping_rounded, SapObject.delivery),
  goodsIssue(NavSection.goodsOut, '/goods-issue', Icons.outbox_rounded, SapObject.goodsIssue),
  stockTransfer(NavSection.stockMovement, '/stock-transfer', Icons.swap_horiz_rounded, SapObject.stockTransfer),
  transferRequest(NavSection.stockMovement, '/transfer-request', Icons.pending_actions_rounded, SapObject.transferRequest),
  transferFromRequest(NavSection.stockMovement, '/transfer-from-request', Icons.move_down_rounded, SapObject.stockTransfer),
  stockTake(NavSection.stockMovement, '/stock-take', Icons.fact_check_rounded, SapObject.inventoryCounting),
  barcodeInfo(NavSection.information, '/barcode-info', Icons.qr_code_2_rounded, null),
  stockInfo(NavSection.information, '/stock-info', Icons.inventory_2_rounded, null),
  labelPrint(NavSection.printing, '/label-print', Icons.print_rounded, null);

  const AppModule(this.section, this.route, this.icon, this.object);

  final NavSection section;
  final String route;
  final IconData icon;
  final SapObject? object;

  /// Whether the menu is shown in [session]: hidden when SAP refuses the
  /// user its document, or (Stock Info) the stock reads.
  bool allowed(Session? session) {
    if (session == null) return true;
    if (object != null && session.deniedPostings.contains(object)) return false;
    return this != AppModule.stockInfo || session.canReadStock;
  }

  String title(AppLocalizations l) => switch (this) {
        AppModule.goodsReceipt => l.moduleGoodsReceipt,
        AppModule.goodsReceiptPo => l.moduleGoodsReceiptPo,
        AppModule.picking => l.modulePicking,
        AppModule.delivery => l.moduleDelivery,
        AppModule.goodsIssue => l.moduleGoodsIssue,
        AppModule.stockTransfer => l.moduleStockTransfer,
        AppModule.transferRequest => l.moduleTransferRequest,
        AppModule.transferFromRequest => l.moduleTransferFromRequest,
        AppModule.stockTake => l.moduleStockTake,
        AppModule.barcodeInfo => l.moduleBarcodeInfo,
        AppModule.stockInfo => l.moduleStockInfo,
        AppModule.labelPrint => l.moduleLabelPrint,
      };

  String subtitle(AppLocalizations l) => switch (this) {
        AppModule.goodsReceipt => l.moduleGoodsReceiptSub,
        AppModule.goodsReceiptPo => l.moduleGoodsReceiptPoSub,
        AppModule.picking => l.modulePickingSub,
        AppModule.delivery => l.moduleDeliverySub,
        AppModule.goodsIssue => l.moduleGoodsIssueSub,
        AppModule.stockTransfer => l.moduleStockTransferSub,
        AppModule.transferRequest => l.moduleTransferRequestSub,
        AppModule.transferFromRequest => l.moduleTransferFromRequestSub,
        AppModule.stockTake => l.moduleStockTakeSub,
        AppModule.barcodeInfo => l.moduleBarcodeInfoSub,
        AppModule.stockInfo => l.moduleStockInfoSub,
        AppModule.labelPrint => l.moduleLabelPrintSub,
      };

  static List<AppModule> of(NavSection s) => values.where((m) => m.section == s).toList();
}

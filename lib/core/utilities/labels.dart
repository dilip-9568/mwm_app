import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../shared/models/app_settings.dart';
import '../../shared/models/documents.dart';
import '../../shared/models/item.dart';
import '../../shared/models/scan_resolution.dart';
import '../widgets/status_badge.dart';

// Localized labels, icons and tones for domain enums.

extension SapObjectLabel on SapObject {
  String label(AppLocalizations l) => switch (this) {
        SapObject.purchaseOrder => l.docPurchaseOrder,
        SapObject.goodsReceiptPo => l.docGoodsReceiptPo,
        SapObject.goodsReceipt => l.docGoodsReceipt,
        SapObject.goodsIssue => l.docGoodsIssue,
        SapObject.salesOrder => l.docSalesOrder,
        SapObject.reserveInvoice => l.docReserveInvoice,
        SapObject.pickList => l.docPickList,
        SapObject.delivery => l.docDelivery,
        SapObject.stockTransfer => l.docStockTransfer,
        SapObject.transferRequest => l.docTransferRequest,
        SapObject.inventoryCounting => l.docInventoryCounting,
      };

  IconData get icon => switch (this) {
        SapObject.purchaseOrder || SapObject.goodsReceiptPo => Icons.inventory_rounded,
        SapObject.goodsReceipt => Icons.move_to_inbox_rounded,
        SapObject.goodsIssue => Icons.outbox_rounded,
        SapObject.salesOrder || SapObject.reserveInvoice => Icons.receipt_long_rounded,
        SapObject.pickList => Icons.playlist_add_check_rounded,
        SapObject.delivery => Icons.local_shipping_rounded,
        SapObject.stockTransfer => Icons.swap_horiz_rounded,
        SapObject.transferRequest => Icons.pending_actions_rounded,
        SapObject.inventoryCounting => Icons.fact_check_rounded,
      };
}

extension PickListSourceLabel on PickList {
  /// The document the list was released from, e.g. "SO 123".
  String sourceRef(AppLocalizations l) => switch (source) {
        (SapObject.transferRequest, final n) => l.transferRequestRef(n),
        (_, final n) => l.salesOrderRef(n),
      };

  /// Every transfer request on it, e.g. "Request 12, Request 14".
  String requestsRef(AppLocalizations l) => requestNums.map(l.transferRequestRef).join(', ');
}

extension PoStatusLabel on PoStatus {
  String label(AppLocalizations l) => switch (this) {
        PoStatus.open => l.statusOpen,
        PoStatus.partiallyReceived => l.statusPartiallyReceived,
        PoStatus.received => l.statusReceived,
      };
  Tone get tone => switch (this) {
        PoStatus.open => Tone.accent,
        PoStatus.partiallyReceived => Tone.warning,
        PoStatus.received => Tone.success,
      };
}

extension PickStatusLabel on PickStatus {
  String label(AppLocalizations l) => switch (this) {
        PickStatus.released => l.statusReleased,
        PickStatus.partiallyPicked => l.statusPartiallyPicked,
        PickStatus.picked => l.statusPicked,
        PickStatus.delivered => l.statusDelivered,
      };
  Tone get tone => switch (this) {
        PickStatus.released => Tone.accent,
        PickStatus.partiallyPicked => Tone.warning,
        PickStatus.picked => Tone.success,
        PickStatus.delivered => Tone.neutral,
      };
}

extension RequestStatusLabel on RequestStatus {
  String label(AppLocalizations l) => switch (this) {
        RequestStatus.open => l.statusOpen,
        RequestStatus.partiallyTransferred => l.statusPartiallyTransferred,
        RequestStatus.closed => l.statusClosed,
      };
  Tone get tone => switch (this) {
        RequestStatus.open => Tone.accent,
        RequestStatus.partiallyTransferred => Tone.warning,
        RequestStatus.closed => Tone.neutral,
      };
}

extension CountingStatusLabel on CountingStatus {
  String label(AppLocalizations l) => switch (this) {
        CountingStatus.open => l.statusOpen,
        CountingStatus.inProgress => l.statusInProgress,
        CountingStatus.completed => l.statusCompleted,
      };
  Tone get tone => switch (this) {
        CountingStatus.open => Tone.accent,
        CountingStatus.inProgress => Tone.warning,
        CountingStatus.completed => Tone.success,
      };
}

extension PriorityLabel on Priority {
  String label(AppLocalizations l) => switch (this) {
        Priority.high => l.priorityHigh,
        Priority.normal => l.priorityNormal,
        Priority.low => l.priorityLow,
      };
  Tone get tone => switch (this) {
        Priority.high => Tone.danger,
        Priority.normal => Tone.neutral,
        Priority.low => Tone.info,
      };
}

extension ItemManagementLabel on ItemManagement {
  String label(AppLocalizations l) => switch (this) {
        ItemManagement.none => l.mgmtNone,
        ItemManagement.batch => l.mgmtBatch,
        ItemManagement.serial => l.mgmtSerial,
      };
}

extension ScannerTypeLabel on ScannerType {
  String label(AppLocalizations l) => switch (this) {
        ScannerType.keyboardWedge => l.scannerWedge,
        ScannerType.honeywell => l.scannerHoneywell,
      };
  String description(AppLocalizations l) => switch (this) {
        ScannerType.keyboardWedge => l.scannerWedgeHint,
        ScannerType.honeywell => l.scannerHardwareHint,
      };
}

extension ScanTargetLabel on ScanTarget {
  String label(AppLocalizations l) => switch (this) {
        ScanTarget.item => l.targetItem,
        ScanTarget.bin => l.targetBin,
        ScanTarget.warehouse => l.targetWarehouse,
        ScanTarget.pallet => l.targetPallet,
        ScanTarget.serial => l.targetSerial,
        ScanTarget.unknown => l.targetUnknown,
      };
  IconData get icon => switch (this) {
        ScanTarget.item => Icons.inventory_2_rounded,
        ScanTarget.bin => Icons.grid_view_rounded,
        ScanTarget.warehouse => Icons.warehouse_rounded,
        ScanTarget.pallet => Icons.pallet,
        ScanTarget.serial => Icons.tag_rounded,
        ScanTarget.unknown => Icons.help_outline_rounded,
      };
}

String languageName(String code) => switch (code) {
      'de' => 'Deutsch',
      'hu' => 'Magyar',
      _ => 'English',
    };

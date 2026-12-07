import 'package:flutter/foundation.dart';

/// How SAP Business One tracks an item (OITM.ManBtchNum / ManSerNum).
enum ItemManagement { none, batch, serial }

@immutable
class Item {
  const Item({
    required this.code,
    required this.description,
    required this.group,
    required this.uom,
    required this.gtin,
    this.management = ItemManagement.none,
    this.reorderLevel = 0,
    this.decimalQty = false,
    this.shelfLifeDays,
    this.unitPrice = 0,
    this.preferredVendor,
    this.defaultWarehouse,
  });

  /// SAP ItemCode (OITM.ItemCode).
  final String code;
  final String description;
  final String group;

  /// Inventory unit of measure.
  final String uom;

  /// EAN-13 / GTIN registered as the item barcode (OBCD).
  final String gtin;
  final ItemManagement management;
  final double reorderLevel;
  final bool decimalQty;
  final int? shelfLifeDays;
  final double unitPrice;
  final String? preferredVendor;

  /// Default warehouse (OITM.DfltWH). With no bin locked, a scanned item
  /// takes that warehouse's default bin, as on the legacy terminal.
  final String? defaultWarehouse;

  bool get isBatch => management == ItemManagement.batch;
  bool get isSerial => management == ItemManagement.serial;

  @override
  bool operator ==(Object other) => other is Item && other.code == code;

  @override
  int get hashCode => code.hashCode;
}

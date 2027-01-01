import 'package:flutter/foundation.dart';

@immutable
class Warehouse {
  const Warehouse({
    required this.code,
    required this.name,
    required this.city,
    required this.country,
    this.binManaged = true,
    this.defaultBin,
  });

  /// SAP WhsCode (OWHS).
  final String code;
  final String name;
  final String city;
  final String country;

  /// Bin locations are active (Service Layer `EnableBinLocations`).
  final bool binManaged;

  /// Default bin code (Service Layer `DefaultBin`). On scan pages a scanned
  /// warehouse code stands for this bin, as on the legacy terminal.
  final String? defaultBin;

  /// Where goods sent here go while no bin was scanned: the default bin, or the
  /// warehouse itself when it has no bins (goods in transit, consignment). Null
  /// when it has bins but no default one.
  LocationRef? get defaultLocation => switch ((binManaged, defaultBin)) {
        (false, _) => LocationRef(code, code),
        (true, final bin?) => LocationRef(code, bin),
        (true, null) => null,
      };
}

enum BinType { storage, receiving, shipping, quality }

@immutable
class BinLocation {
  const BinLocation({
    required this.code,
    required this.warehouseCode,
    required this.zone,
    this.type = BinType.storage,
  });

  /// SAP BinCode (OBIN), e.g. `01-A-02-03` = warehouse-aisle-rack-level.
  final String code;
  final String warehouseCode;
  final String zone;
  final BinType type;
}

/// A warehouse with an optional bin. Used for source/destination locks.
@immutable
class LocationRef {
  const LocationRef(this.warehouseCode, [this.binCode]);

  final String warehouseCode;
  final String? binCode;

  bool get hasBin => binCode != null;

  /// Bin code if present, otherwise the warehouse code.
  String get label => binCode ?? warehouseCode;

  @override
  bool operator ==(Object other) =>
      other is LocationRef && other.warehouseCode == warehouseCode && other.binCode == binCode;

  @override
  int get hashCode => Object.hash(warehouseCode, binCode);

  @override
  String toString() => label;
}

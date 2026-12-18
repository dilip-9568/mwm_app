import 'package:flutter/foundation.dart';

/// A saved Service Layer query (`SQLQueries` entity). The app creates the
/// query on first use, so a new company database needs no manual setup.
///
/// Service Layer restricts the SQL it accepts (checked on 10.0 FP 2111):
/// no derived tables or subqueries, no `:param = ''` comparisons, no `*`,
/// no access to OWHS, OUSR or OUPT, and a `NULL` literal crashes the
/// worker (HTTP 502). Use
/// `LIKE :param` with `%` for "all", and `''` for empty columns.
/// Change a query's text only together with a new `_Vn` code, because
/// existing servers keep the old definition.
@immutable
class SlQuery {
  const SlQuery(this.code, this.name, this.sql);
  final String code;
  final String name;
  final String sql;

  Map<String, Object?> toJson() => {'SqlCode': code, 'SqlName': name, 'SqlText': sql};
}

abstract final class SlQueries {
  /// Stock rows: `Lvl` B = bin level (OIBQ/OBBQ/OSBQ), W = warehouse level
  /// (OITW/OBTQ/OSRQ). Warehouse-level rows of bin-managed warehouses
  /// duplicate the bin rows and are dropped by the app.
  /// Params: `item`, `whs` (LIKE patterns).
  static const stock = SlQuery('MWM_STOCK_V1', 'CIT MWM stock by location', _stock);

  /// Batch (`Kind` B) and serial (`Kind` S) master data with dates. Param: `item`.
  static const lots = SlQuery(
    'MWM_LOTS_V1',
    'CIT MWM batch and serial dates',
    "SELECT 'B' AS \"Kind\", N.\"ItemCode\", N.\"DistNumber\", N.\"ExpDate\", N.\"InDate\" FROM OBTN N "
        'WHERE N."ItemCode" LIKE :item '
        "UNION ALL SELECT 'S', N.\"ItemCode\", N.\"DistNumber\", N.\"ExpDate\", N.\"InDate\" FROM OSRN N "
        'WHERE N."ItemCode" LIKE :item',
  );

  /// Item of a serial number. Param: `serial`.
  static const serial = SlQuery(
    'MWM_SERIAL_V1',
    'CIT MWM serial lookup',
    'SELECT N."ItemCode", N."DistNumber" FROM OSRN N WHERE N."DistNumber" = :serial',
  );

  /// Serial numbers of one item with their system number (OSRN.SysNumber,
  /// Service Layer's `SystemSerialNumber`). Param: `item`.
  static const serialNumbers = SlQuery(
    'MWM_SERIAL_SYS_V1',
    'CIT MWM serial system numbers',
    'SELECT N."DistNumber", N."SysNumber" FROM OSRN N WHERE N."ItemCode" = :item',
  );

  /// Distinct items per bin. Param: `whs`.
  static const binItems = SlQuery(
    'MWM_BIN_ITEMS_V1',
    'CIT MWM items per bin',
    'SELECT B."BinCode", B."WhsCode", COUNT(DISTINCT Q."ItemCode") AS "Items" FROM OIBQ Q '
        'INNER JOIN OBIN B ON B."AbsEntry" = Q."BinAbs" WHERE Q."OnHandQty" > 0 AND Q."WhsCode" LIKE :whs '
        'GROUP BY B."BinCode", B."WhsCode"',
  );

  /// On hand and committed per item and warehouse (OITW). Param: `whs`.
  static const onHand = SlQuery(
    'MWM_ONHAND_V1',
    'CIT MWM on hand per warehouse',
    'SELECT W."ItemCode", W."WhsCode", W."OnHand", W."IsCommited" FROM OITW W '
        'WHERE W."OnHand" > 0 AND W."WhsCode" LIKE :whs',
  );

  /// Item cost in one warehouse (OITW.AvgPrice), as the legacy backend read
  /// it for Goods Receipts. Params: `item`, `whs`.
  static const itemCost = SlQuery(
    'MWM_ITEM_COST_V1',
    'CIT MWM item cost per warehouse',
    'SELECT W."AvgPrice" FROM OITW W WHERE W."ItemCode" = :item AND W."WhsCode" = :whs',
  );

  /// Whether the company keeps perpetual inventory (OADM.ContInvnt Y/N).
  static const perpetual = SlQuery(
    'MWM_PERPETUAL_V1',
    'CIT MWM perpetual inventory flag',
    'SELECT A."ContInvnt" FROM OADM A',
  );

  static const _stock = "SELECT 'B' AS \"Lvl\", Q.\"ItemCode\", Q.\"WhsCode\", B.\"BinCode\", Q.\"OnHandQty\" AS \"Qty\", "
      "'' AS \"Batch\", '' AS \"Serial\" FROM OIBQ Q INNER JOIN OBIN B ON B.\"AbsEntry\" = Q.\"BinAbs\" "
      'INNER JOIN OITM I ON I."ItemCode" = Q."ItemCode" WHERE Q."OnHandQty" > 0 AND I."ManBtchNum" = \'N\' '
      'AND I."ManSerNum" = \'N\' AND Q."ItemCode" LIKE :item AND Q."WhsCode" LIKE :whs '
      "UNION ALL SELECT 'B', Q.\"ItemCode\", Q.\"WhsCode\", B.\"BinCode\", Q.\"OnHandQty\", N.\"DistNumber\", '' "
      'FROM OBBQ Q INNER JOIN OBIN B ON B."AbsEntry" = Q."BinAbs" INNER JOIN OBTN N ON N."AbsEntry" = Q."SnBMDAbs" '
      'WHERE Q."OnHandQty" > 0 AND Q."ItemCode" LIKE :item AND Q."WhsCode" LIKE :whs '
      "UNION ALL SELECT 'B', Q.\"ItemCode\", Q.\"WhsCode\", B.\"BinCode\", Q.\"OnHandQty\", '', N.\"DistNumber\" "
      'FROM OSBQ Q INNER JOIN OBIN B ON B."AbsEntry" = Q."BinAbs" INNER JOIN OSRN N ON N."AbsEntry" = Q."SnBMDAbs" '
      'WHERE Q."OnHandQty" > 0 AND Q."ItemCode" LIKE :item AND Q."WhsCode" LIKE :whs '
      "UNION ALL SELECT 'W', W.\"ItemCode\", W.\"WhsCode\", '', W.\"OnHand\", '', '' FROM OITW W "
      'INNER JOIN OITM I ON I."ItemCode" = W."ItemCode" WHERE W."OnHand" > 0 AND I."ManBtchNum" = \'N\' '
      'AND I."ManSerNum" = \'N\' AND W."ItemCode" LIKE :item AND W."WhsCode" LIKE :whs '
      "UNION ALL SELECT 'W', T.\"ItemCode\", T.\"WhsCode\", '', T.\"Quantity\", N.\"DistNumber\", '' FROM OBTQ T "
      'INNER JOIN OBTN N ON N."ItemCode" = T."ItemCode" AND N."SysNumber" = T."SysNumber" '
      'WHERE T."Quantity" > 0 AND T."ItemCode" LIKE :item AND T."WhsCode" LIKE :whs '
      "UNION ALL SELECT 'W', T.\"ItemCode\", T.\"WhsCode\", '', T.\"Quantity\", '', N.\"DistNumber\" FROM OSRQ T "
      'INNER JOIN OSRN N ON N."ItemCode" = T."ItemCode" AND N."SysNumber" = T."SysNumber" '
      'WHERE T."Quantity" > 0 AND T."ItemCode" LIKE :item AND T."WhsCode" LIKE :whs';

  static const all = [stock, lots, serial, serialNumbers, binItems, onHand, itemCost, perpetual];
}

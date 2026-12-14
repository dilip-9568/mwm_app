import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/item.dart';
import '../../models/location.dart';
import 'service_layer_client.dart';

/// Master data of the signed-in company, loaded once per session and
/// shared by all Service Layer repositories.
class SlMasterData {
  SlMasterData({
    required this.warehouses,
    required this.bins,
    required this.binCodeByAbs,
    required this.items,
    required this.itemByBarcode,
  });

  final Map<String, Warehouse> warehouses;
  final Map<String, BinLocation> bins;
  final Map<int, String> binCodeByAbs;
  final Map<String, Item> items;

  /// Barcode → item code, from `Items.BarCode` and the `BarCodes` table.
  final Map<String, String> itemByBarcode;

  late final Map<String, int> binAbsByCode = {for (final e in binCodeByAbs.entries) e.value: e.key};

  bool binManaged(String warehouseCode) => warehouses[warehouseCode]?.binManaged ?? false;

  /// `BinLocations` fields read for a bin.
  static const binSelect = 'AbsEntry,BinCode,Warehouse,Sublevel1,ReceivingBinLocation';

  /// A bin from a `BinLocations` row selected with [binSelect].
  static BinLocation binFromRow(Json b) => BinLocation(
        code: '${b['BinCode']}',
        warehouseCode: '${b['Warehouse']}',
        zone: '${b['Sublevel1'] ?? ''}',
        // SAP has no shipping or quality flag; those need a bin attribute.
        type: b['ReceivingBinLocation'] == 'tYES' ? BinType.receiving : BinType.storage,
      );

  /// Adds a bin found in SAP after the master data was loaded.
  void addBin(int absEntry, BinLocation bin) {
    bins[bin.code] = bin;
    binCodeByAbs[absEntry] = bin.code;
    binAbsByCode[bin.code] = absEntry;
  }

  /// AbsEntry of [binCode] in [warehouseCode], or null when the warehouse
  /// does not use bins. Throws when a bin warehouse gets an unknown bin.
  int? binAbs(String warehouseCode, String? binCode) {
    if (!binManaged(warehouseCode)) return null;
    final code = binCode ?? warehouses[warehouseCode]?.defaultBin;
    final abs = code == null ? null : binAbsByCode[code];
    if (abs == null) throw SapException('Bin location "${code ?? '-'}" not found in warehouse $warehouseCode.');
    return abs;
  }

  /// Barcodes without leading zeros, so GTIN-14 `04012345000054` finds
  /// EAN-13 `4012345000054`.
  late final Map<String, String> _byStrippedBarcode = {
    for (final e in itemByBarcode.entries) _stripZeros(e.key): e.value,
  };

  static String _stripZeros(String s) => s.replaceFirst(RegExp('^0+'), '');

  Item? itemByGtin(String gtin) {
    final code = itemByBarcode[gtin] ?? _byStrippedBarcode[_stripZeros(gtin)];
    return code == null ? null : items[code];
  }
}

/// A signed-in Service Layer session: the HTTP client plus lazily loaded
/// master data.
class SlSession {
  SlSession(this.client, {required this.companyDb, this.postingDate});

  final ServiceLayerClient client;
  final String companyDb;

  /// Fixed document date for postings. Null = today (SAP default). Only for
  /// test databases whose posting periods do not cover today.
  final DateTime? postingDate;
  Future<SlMasterData>? _master;

  Future<SlMasterData> get master => _master ??= _loadMaster().catchError((Object e) {
        _master = null;
        throw e;
      });

  /// Drops cached master data, e.g. after the item catalogue changed.
  void refreshMaster() => _master = null;

  final _userFields = <String, Future<bool>>{};

  /// Whether user-defined field `U_[name]` exists on SAP table [table]
  /// (e.g. OWTR / stType), cached for the session. Postings set a UDF only
  /// when it exists, as the old CIT_EWS did (`Info.UDfExists`): sending an
  /// unknown `U_` property makes Service Layer reject the whole document.
  /// A failed lookup is not cached and counts as "missing".
  Future<bool> hasUserField(String table, String name) {
    final key = '$table.$name';
    return _userFields[key] ??= client.getAll('UserFieldsMD', query: {
      r'$select': 'TableName,Name',
      r'$filter': "TableName eq '$table' and Name eq '$name'",
    }).then((rows) => rows.isNotEmpty).catchError((Object e) {
      _userFields.remove(key);
      debugPrint('UDF lookup $key failed: $e');
      return false;
    });
  }

  final _partnerCity = <String, String>{};

  /// City of each business partner (`BusinessPartners.City`), cached for
  /// the session. Unknown partners map to ''.
  Future<Map<String, String>> partnerCities(Iterable<String> cardCodes) async {
    final codes = cardCodes.toSet();
    final missing = codes.where((c) => !_partnerCity.containsKey(c)).toList();
    // Short `or` filters keep the URL well below server limits.
    for (var i = 0; i < missing.length; i += 20) {
      final chunk = missing.skip(i).take(20).toList();
      final rows = await client.getAll('BusinessPartners', query: {
        r'$select': 'CardCode,City',
        r'$filter': chunk.map((c) => "CardCode eq '${c.replaceAll("'", "''")}'").join(' or '),
      });
      for (final r in rows) {
        _partnerCity['${r['CardCode']}'] = '${r['City'] ?? ''}'.trim();
      }
      for (final c in chunk) {
        _partnerCity.putIfAbsent(c, () => '');
      }
    }
    return {for (final c in codes) c: _partnerCity[c] ?? ''};
  }

  Future<SlMasterData> _loadMaster() async {
    final results = await Future.wait([
      client.getAll('Warehouses', query: {
        r'$select': 'WarehouseCode,WarehouseName,City,Country,EnableBinLocations,DefaultBin',
        r'$filter': "Inactive eq 'tNO'",
      }),
      client.getAll('BinLocations', query: {
        r'$select': SlMasterData.binSelect,
        r'$filter': "Inactive eq 'tNO'",
      }),
      client.getAll('Items', query: {
        r'$select': 'ItemCode,ItemName,ItemsGroupCode,InventoryUOM,BarCode,ManageBatchNumbers,'
            'ManageSerialNumbers,MinInventory,AvgStdPrice,Mainsupplier,DefaultWarehouse',
        r'$filter': "InventoryItem eq 'tYES' and Valid eq 'tYES'",
      }),
      client.getAll('ItemGroups', query: {r'$select': 'Number,GroupName'}),
      client.getAll('BarCodes', query: {r'$select': 'ItemNo,Barcode'}),
    ]);
    final [whsRows, binRows, itemRows, groupRows, barcodeRows] = results;

    final binCodeByAbs = <int, String>{};
    final bins = <String, BinLocation>{};
    for (final b in binRows) {
      final bin = SlMasterData.binFromRow(b);
      binCodeByAbs[(b['AbsEntry'] as num).toInt()] = bin.code;
      bins[bin.code] = bin;
    }

    final warehouses = <String, Warehouse>{
      for (final w in whsRows)
        '${w['WarehouseCode']}': Warehouse(
          code: '${w['WarehouseCode']}',
          name: '${w['WarehouseName'] ?? w['WarehouseCode']}',
          city: '${w['City'] ?? ''}',
          country: '${w['Country'] ?? ''}',
          binManaged: w['EnableBinLocations'] == 'tYES',
          defaultBin: binCodeByAbs[(w['DefaultBin'] as num?)?.toInt()],
        ),
    };

    final groups = {for (final g in groupRows) (g['Number'] as num).toInt(): '${g['GroupName']}'};
    final itemByBarcode = <String, String>{};
    final items = <String, Item>{};
    for (final i in itemRows) {
      final code = '${i['ItemCode']}';
      final barcode = (i['BarCode'] as String?)?.trim() ?? '';
      if (barcode.isNotEmpty) itemByBarcode[barcode] = code;
      items[code] = Item(
        code: code,
        description: '${i['ItemName'] ?? code}',
        group: groups[(i['ItemsGroupCode'] as num?)?.toInt()] ?? '',
        uom: '${i['InventoryUOM'] ?? ''}',
        gtin: barcode,
        management: i['ManageSerialNumbers'] == 'tYES'
            ? ItemManagement.serial
            : i['ManageBatchNumbers'] == 'tYES'
                ? ItemManagement.batch
                : ItemManagement.none,
        reorderLevel: (i['MinInventory'] as num?)?.toDouble() ?? 0,
        unitPrice: (i['AvgStdPrice'] as num?)?.toDouble() ?? 0,
        preferredVendor: i['Mainsupplier'] as String?,
        defaultWarehouse: (i['DefaultWarehouse'] as String?)?.trim(),
      );
    }
    for (final b in barcodeRows) {
      final code = (b['Barcode'] as String?)?.trim() ?? '';
      if (code.isNotEmpty) itemByBarcode.putIfAbsent(code, () => '${b['ItemNo']}');
    }

    return SlMasterData(
      warehouses: warehouses,
      bins: bins,
      binCodeByAbs: binCodeByAbs,
      items: items,
      itemByBarcode: itemByBarcode,
    );
  }
}

/// The live Service Layer session, or null when signed out.
class SlSessionController extends Notifier<SlSession?> {
  @override
  SlSession? build() => null;

  void start(SlSession session) {
    state?.client.close();
    state = session;
  }

  Future<void> end() async {
    final s = state;
    state = null;
    if (s == null) return;
    await s.client.logout();
    s.client.close();
  }
}

final slSessionProvider = NotifierProvider<SlSessionController, SlSession?>(SlSessionController.new);

/// The live session for repositories. Throws if a live repository is used
/// without one, which would be a wiring bug.
SlSession requireSl(Ref ref) =>
    ref.read(slSessionProvider) ?? (throw const SapException('Not signed in to SAP Business One.'));

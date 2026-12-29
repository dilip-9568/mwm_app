import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/documents.dart';
import '../../models/item.dart';
import '../../models/location.dart';
import 'service_layer_client.dart';
import 'sl_posting.dart';

/// Master data of the signed-in company.
///
/// Only warehouses (with their default bins) and item groups are read at
/// sign-in, behind the login button's progress. Items, barcodes and bins
/// are looked up in SAP when a scan or a document first needs them, by key,
/// and kept for the session. The legacy app worked the same way
/// (`ScannerBase.InitData`: "no more caching"): a copy of the whole
/// catalogue took minutes to load, and every device loading it again put
/// that load on the shared Service Layer.
///
/// A lookup that finds nothing is never remembered, so items and bins added
/// in SAP during a shift are found at the next scan.
class SlMasterData {
  SlMasterData._(this._sl, this._groups);

  /// Reads what every screen needs before the first scan: warehouses,
  /// their default bins and the item groups.
  ///
  /// Service Layer applies the user's SAP authorizations. Warehouses are
  /// required: a refusal fails the sign-in and names what SAP refused.
  /// Item groups (only for group names) and default bins (also read at the
  /// first scan) are optional.
  static Future<SlMasterData> load(ServiceLayerClient sl) async {
    final List<Json> whsRows;
    try {
      whsRows = await sl.getAll('Warehouses', query: {
        r'$select': 'WarehouseCode,WarehouseName,City,Country,EnableBinLocations,DefaultBin',
        r'$filter': "Inactive eq 'tNO'",
      });
    } on SapException catch (e) {
      if (e.unreachable) rethrow;
      throw SapException('Warehouses could not be read: ${e.message}', code: e.code, status: e.status);
    }
    var groupRows = const <Json>[];
    try {
      groupRows = await sl.getAll('ItemGroups', query: {r'$select': 'Number,GroupName'});
    } on SapException catch (e) {
      if (e.unreachable) rethrow;
    }
    final md = SlMasterData._(sl, {for (final g in groupRows) (g['Number'] as num).toInt(): '${g['GroupName']}'});
    int? abs(Json w) => (w['DefaultBin'] as num?)?.toInt();
    try {
      await md.loadBins([for (final w in whsRows) ?abs(w)]);
    } on SapException catch (e) {
      if (e.unreachable) rethrow;
    }
    for (final w in whsRows) {
      final code = '${w['WarehouseCode']}';
      md.warehouses[code] = Warehouse(
        code: code,
        name: '${w['WarehouseName'] ?? code}',
        city: '${w['City'] ?? ''}',
        country: '${w['Country'] ?? ''}',
        binManaged: w['EnableBinLocations'] == 'tYES',
        defaultBin: md.binCode(abs(w)),
      );
    }
    return md;
  }

  final ServiceLayerClient _sl;
  final Map<int, String> _groups;

  /// Active warehouses by code, read at sign-in.
  final Map<String, Warehouse> warehouses = {};

  bool binManaged(String warehouseCode) => warehouses[warehouseCode]?.binManaged ?? false;

  // ---------------------------------------------------------------------
  // Items
  // ---------------------------------------------------------------------

  final _items = <String, Item>{};
  final _itemByUpper = <String, String>{};
  final _byBarcode = <String, String>{};
  final _byStrippedBarcode = <String, String>{};

  /// Items read so far, by item code: a live, read-only view, so items
  /// read later (e.g. by a scan) show up in it too.
  late final Map<String, Item> items = UnmodifiableMapView(_items);

  /// `Items` fields read for an item.
  static const _itemSelect = 'ItemCode,ItemName,ItemsGroupCode,InventoryUOM,BarCode,ManageBatchNumbers,'
      'ManageSerialNumbers,MinInventory,AvgStdPrice,Mainsupplier,DefaultWarehouse,InventoryItem,Valid';

  /// Only valid inventory items take part in warehouse transactions.
  static const stockItemFilter = "InventoryItem eq 'tYES' and Valid eq 'tYES'";

  static bool _isStockItem(Json i) => i['InventoryItem'] == 'tYES' && i['Valid'] == 'tYES';

  /// An item already read, by its code in any letter case.
  Item? knownItem(String code) => _items[code] ?? _items[_itemByUpper[code.toUpperCase()] ?? ''];

  /// Item [code] (`Items('code')`), read from SAP when not known yet. Null
  /// when SAP has no valid inventory item with that code.
  Future<Item?> item(String code) async {
    final c = code.trim();
    if (c.isEmpty) return null;
    if (knownItem(c) case final known?) return known;
    final Json row;
    try {
      row = await _sl.get("Items('${_esc(c)}')", query: {r'$select': _itemSelect});
    } on SapException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
    return _isStockItem(row) ? _addItem(row) : null;
  }

  /// Makes sure the items of [codes] are known: the missing ones are read
  /// in small batches, in one round trip. Codes of non-inventory or invalid
  /// items stay unknown.
  Future<void> loadItems(Iterable<String> codes) async {
    final missing = {for (final c in codes) c.trim()}.where((c) => c.isNotEmpty && knownItem(c) == null);
    if (missing.isEmpty) return;
    await _readItems([for (final c in missing) "ItemCode eq '${_esc(c)}'"]);
  }

  /// The item a barcode (EAN/GTIN) belongs to: `Items.BarCode` first, then
  /// the `BarCodes` table. Leading zeros do not matter, so GTIN-14
  /// `04012345000054` finds EAN-13 `4012345000054`.
  Future<Item?> itemByBarcode(String barcode) async {
    final b = barcode.trim();
    if (b.isEmpty) return null;
    if (_knownByBarcode(b) case final known?) return known;
    final forms = _barcodeForms(b);
    await _readItems([for (final f in forms) "BarCode eq '${_esc(f)}'"]);
    if (_knownByBarcode(b) case final known?) return known;
    final rows = await _sl.getAll('BarCodes', query: {
      r'$select': 'ItemNo,Barcode',
      r'$filter': [for (final f in forms) "Barcode eq '${_esc(f)}'"].join(' or '),
    });
    await loadItems(rows.map((r) => '${r['ItemNo']}'));
    for (final r in rows) {
      // Only barcodes of known items are kept: a miss is never remembered.
      if (knownItem('${r['ItemNo']}') case final i?) _addBarcode('${r['Barcode'] ?? ''}', i.code);
    }
    return _knownByBarcode(b);
  }

  /// Items whose code, name or barcode contains [text] (or whose group
  /// name does), searched in SAP: at most [top], by [orderBy]. [filter]
  /// adds an OData condition, e.g. batch-managed only.
  Future<List<Item>> search({String text = '', String? filter, String orderBy = 'ItemCode', int top = 50}) async {
    final t = text.trim();
    final q = _esc(t);
    final textFilter = q.isEmpty
        ? null
        : [
            "contains(ItemCode,'$q')",
            "contains(ItemName,'$q')",
            "contains(BarCode,'$q')",
            for (final g in _groups.entries)
              if (g.value.toLowerCase().contains(t.toLowerCase())) 'ItemsGroupCode eq ${g.key}',
          ].join(' or ');
    final rows = await _sl.getAll('Items', query: {
      r'$select': _itemSelect,
      r'$filter': [stockItemFilter, ?filter, if (textFilter != null) '($textFilter)'].join(' and '),
      r'$orderby': orderBy,
      r'$top': '$top',
    });
    return [for (final r in rows) _addItem(r)];
  }

  Future<void> _readItems(List<String> conditions) async {
    for (final r in await readIn('Items', _itemSelect, conditions, and: stockItemFilter)) {
      _addItem(r);
    }
  }

  Item _addItem(Json i) {
    final code = '${i['ItemCode']}';
    final barcode = (i['BarCode'] as String?)?.trim() ?? '';
    final item = Item(
      code: code,
      description: '${i['ItemName'] ?? code}',
      group: _groups[(i['ItemsGroupCode'] as num?)?.toInt()] ?? '',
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
    _items[code] = item;
    _itemByUpper[code.toUpperCase()] = code;
    _addBarcode(barcode, code);
    return item;
  }

  void _addBarcode(String barcode, String itemCode) {
    final b = barcode.trim();
    if (b.isEmpty) return;
    _byBarcode.putIfAbsent(b, () => itemCode);
    _byStrippedBarcode.putIfAbsent(_stripZeros(b), () => itemCode);
  }

  Item? _knownByBarcode(String b) {
    final code = _byBarcode[b] ?? _byStrippedBarcode[_stripZeros(b)];
    return code == null ? null : knownItem(code);
  }

  static String _stripZeros(String s) => s.replaceFirst(RegExp('^0+'), '');

  /// [b] as stored with any usual number of leading zeros (EAN-8, UPC-A,
  /// EAN-13, GTIN-14).
  static Set<String> _barcodeForms(String b) {
    final bare = _stripZeros(b);
    return {
      b,
      if (bare.isNotEmpty) bare,
      for (final n in const [8, 12, 13, 14])
        if (RegExp(r'^\d+$').hasMatch(bare) && bare.length < n) bare.padLeft(n, '0'),
    };
  }

  // ---------------------------------------------------------------------
  // Bins
  // ---------------------------------------------------------------------

  final _bins = <String, BinLocation>{};
  final _binAbsByCode = <String, int>{};
  final _binCodeByAbs = <int, String>{};
  final _binsOfWarehouse = <String, Future<List<BinLocation>>>{};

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

  BinLocation _addBin(Json row) {
    final bin = binFromRow(row);
    final abs = (row['AbsEntry'] as num).toInt();
    _bins[bin.code] = bin;
    _binCodeByAbs[abs] = bin.code;
    _binAbsByCode[bin.code] = abs;
    return bin;
  }

  /// A bin already read, by its code in any letter case.
  BinLocation? knownBin(String code) => _bins[code] ?? _bins[code.toUpperCase()];

  /// Code of the bin with [absEntry], when it has been read.
  String? binCode(int? absEntry) => absEntry == null ? null : _binCodeByAbs[absEntry];

  /// AbsEntry of a bin already read, without asking SAP.
  int? knownBinAbs(String binCode) => _binAbsByCode[knownBin(binCode)?.code ?? binCode];

  /// Bin [code] (`BinLocations?$filter=BinCode eq …`) with whether it is
  /// active, read from SAP when not known. Inactive bins are not kept.
  /// Null when SAP has no such bin.
  Future<({BinLocation bin, bool active})?> bin(String code) async {
    final c = code.trim();
    if (c.isEmpty) return null;
    if (knownBin(c) case final b?) return (bin: b, active: true);
    final rows = await _sl.getAll('BinLocations', query: {
      r'$select': '$binSelect,Inactive',
      r'$filter': "BinCode eq '${_esc(c)}'",
    });
    final row = rows.firstOrNull;
    if (row == null) return null;
    if (row['Inactive'] == 'tYES') return (bin: binFromRow(row), active: false);
    return (bin: _addBin(row), active: true);
  }

  /// Makes sure the bins with [absEntries] are known (one round trip).
  Future<void> loadBins(Iterable<int> absEntries) async {
    final missing = absEntries.toSet().where((a) => !_binCodeByAbs.containsKey(a));
    if (missing.isEmpty) return;
    for (final r in await readIn('BinLocations', binSelect, [for (final a in missing) 'AbsEntry eq $a'])) {
      _addBin(r);
    }
  }

  /// Makes sure the active bins with [codes] are known (one round trip).
  Future<void> loadBinCodes(Iterable<String> codes) async {
    final missing = {for (final c in codes) c.trim()}.where((c) => c.isNotEmpty && knownBin(c) == null);
    if (missing.isEmpty) return;
    for (final r in await readIn('BinLocations', binSelect, [for (final c in missing) "BinCode eq '${_esc(c)}'"],
        and: "Inactive eq 'tNO'")) {
      _addBin(r);
    }
  }

  /// Active bins of [warehouseCode] (for the bin pickers), read once per
  /// session.
  Future<List<BinLocation>> binsIn(String warehouseCode) =>
      _binsOfWarehouse[warehouseCode] ??= _sl.getAll('BinLocations', query: {
        r'$select': binSelect,
        r'$filter': "Warehouse eq '${_esc(warehouseCode)}' and Inactive eq 'tNO'",
      }).then((rows) => [for (final r in rows) _addBin(r)]).catchError((Object e) {
        _binsOfWarehouse.remove(warehouseCode);
        throw e;
      });

  /// AbsEntry of [binCode] (default: the warehouse's default bin) in
  /// [warehouseCode], or null when the warehouse does not use bins.
  /// Throws when a bin warehouse gets an unknown bin.
  Future<int?> binAbs(String warehouseCode, String? binCode) async {
    if (!binManaged(warehouseCode)) return null;
    final code = binCode ?? warehouses[warehouseCode]?.defaultBin;
    if (code != null && knownBin(code) == null) await bin(code);
    final abs = code == null ? null : knownBinAbs(code);
    if (abs == null) throw SapException('Bin location "${code ?? '-'}" not found in warehouse $warehouseCode.');
    return abs;
  }

  // ---------------------------------------------------------------------

  /// Rows of [entity] matching any of [conditions] (and [and]): small
  /// batches of 20 conditions per request, up to 25 requests per `$batch`
  /// round trip. Short `or` filters keep each URL well below server limits.
  Future<List<Json>> readIn(String entity, String select, List<String> conditions, {String? and}) async {
    if (conditions.isEmpty) return const [];
    const chunk = 20;
    const perBatch = 25 * chunk;
    if (conditions.length > perBatch) {
      return [
        for (var i = 0; i < conditions.length; i += perBatch)
          ...await readIn(entity, select, conditions.skip(i).take(perBatch).toList(), and: and),
      ];
    }
    final queries = <Map<String, String>>[
      for (var i = 0; i < conditions.length; i += chunk)
        {
          r'$select': select,
          r'$filter': ['(${conditions.skip(i).take(chunk).join(' or ')})', ?and].join(' and '),
        },
    ];
    if (queries.length == 1) return _sl.getAll(entity, query: queries.single);
    final replies = await _sl.batchGet([for (final q in queries) (entity, q)]);
    final out = <Json>[];
    for (final text in replies) {
      final j = jsonDecode(text) as Json;
      out.addAll(((j['value'] as List?) ?? const []).cast<Json>());
      // A server with a small page size pages a part's reply.
      if (j['odata.nextLink'] case final String next) out.addAll(await _sl.getAll(next.replaceAll(' ', '%20')));
    }
    return out;
  }
}

String _esc(String key) => key.replaceAll("'", "''");

/// A signed-in Service Layer session: the HTTP client plus the company's
/// master data.
class SlSession {
  SlSession(this.client, this.master, {required this.companyDb, this.postingDate});

  /// A session for signed-in [client]: reads the master data every screen
  /// needs before its first scan.
  static Future<SlSession> open(ServiceLayerClient client, {required String companyDb, DateTime? postingDate}) async =>
      SlSession(client, await SlMasterData.load(client), companyDb: companyDb, postingDate: postingDate);

  final ServiceLayerClient client;
  final SlMasterData master;
  final String companyDb;

  /// Fixed document date for postings. Null = today (SAP default). Only for
  /// test databases whose posting periods do not cover today.
  final DateTime? postingDate;

  /// The load of the open pick lists running now, if any, so that screens
  /// asking for them meanwhile wait for it instead of starting another.
  Future<List<PickList>>? pickListLoad;

  /// Posts new documents and remembers those SAP has not answered for.
  late final posting = SlPosting(client);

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
    final rows = await master.readIn('BusinessPartners', 'CardCode,City', [
      for (final c in missing) "CardCode eq '${_esc(c)}'",
    ]);
    for (final r in rows) {
      _partnerCity['${r['CardCode']}'] = '${r['City'] ?? ''}'.trim();
    }
    for (final c in missing) {
      _partnerCity.putIfAbsent(c, () => '');
    }
    return {for (final c in codes) c: _partnerCity[c] ?? ''};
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

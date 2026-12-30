import 'dart:convert';
import 'dart:math' show min;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

import '../../../core/utilities/sap_trace.dart';
import '../../models/documents.dart';
import '../../models/location.dart';
import '../../models/transaction.dart';
import '../dashboard_repository.dart';
import '../document_repositories.dart';
import 'local_activity_repository.dart';
import 'service_layer_client.dart';
import 'sl_inventory_repository.dart';
import 'sl_session.dart';

// Document workflows on SAP Business One Service Layer. Payload shapes were
// verified against 10.0 FP 2111 (SBODEMOGB): bin allocations use
// BinAbsEntry and SerialAndBatchNumbersBaseLine (-1 = no batch/serial),
// transfers add BinActionType, base documents use BaseType/BaseEntry/BaseLine.

/// The device's name in the Android settings, or its model when it has none:
/// what the old app sent as CIT_MWM_DEVICE (MAUI `DeviceInfo.Name`).
Future<String> androidDeviceName() async {
  final info = await DeviceInfoPlugin().androidInfo;
  return deviceNameOf(name: info.name, model: info.model);
}

@visibleForTesting
String deviceNameOf({required String name, required String model}) => name.trim().isEmpty ? model : name;

/// Shared helpers for building and recording postings.
class _Docs {
  _Docs(this.session, this.activity, this.inventory, {this.deviceName = androidDeviceName});

  final SlSession session;
  final LocalActivityRepository activity;
  final SlInventoryRepository inventory;
  final Future<String> Function() deviceName;

  ServiceLayerClient get sl => session.client;

  /// Stock transfer type UDF (OWTR.U_stType) of a free bin-to-bin transfer:
  /// always 'I' (Internal). Empty when the company lacks the UDF.
  Future<Json> binTransferType() async {
    if (!await session.hasUserField('OWTR', 'stType')) return const {};
    return {'U_stType': 'I'};
  }

  /// Mandatory UDFs of a goods receipt ([table] OIGN) or issue (OIGE), as
  /// the old CIT_EWS sent and "Updating Mandatory fields" v2.1, II asks:
  /// U_GItype always 'A' (Stock Adjustments), U_PickerNm the name of the
  /// scanning device. A UDF the company lacks is left out.
  Future<Json> goodsFields(String table) async => {
        if (await session.hasUserField(table, 'GItype')) 'U_GItype': 'A',
        if (await session.hasUserField(table, 'PickerNm')) 'U_PickerNm': await deviceName(),
      };

  /// OWTR.U_stType of a transfer based on a request of [requestType], see
  /// [transferTypeFor]. Empty when the company lacks the UDF or the request
  /// has no value (SAP then keeps the field's default).
  Future<Json> requestTransferType(String? requestType) async {
    final type = transferTypeFor(requestType);
    if (type == null || !await session.hasUserField('OWTR', 'stType')) return const {};
    return {'U_stType': type};
  }

  /// DocDate/TaxDate when the session fixes the posting date.
  Json get dates {
    final d = session.postingDate;
    return d == null ? const {} : {'DocDate': sapDate(d), 'TaxDate': sapDate(d)};
  }

  Future<PostingResult> record(
    SapObject object,
    int docNum,
    Iterable<double> quantities,
    String summary,
    String user, {
    bool partial = false,
  }) =>
      activity.record(
        PostingResult(
          object: object,
          docNum: docNum,
          postedAt: DateTime.now(),
          lineCount: quantities.length,
          quantity: quantities.fold(0, (s, q) => s + q),
          summary: summary,
          partial: partial,
        ),
        user,
      );

  /// System numbers of [serials] of [itemCode], for serials SAP already
  /// holds (issues, transfers, picks). SAP finds such a serial in its bin by
  /// `SystemSerialNumber`: with only `InternalSerialNumber` it reads system
  /// number 0 and refuses with 1980000073 'Serial number "" of item ...
  /// does not exist in bin location ...'. A serial SAP lacks is named here.
  Future<Map<String, int>> sysNumbers(String itemCode, Iterable<String> serials) async {
    if (serials.isEmpty) return const {};
    final known = await inventory.serialSysNumbers(itemCode);
    final missing = serials.where((s) => !known.containsKey(s)).toList();
    if (missing.isNotEmpty) {
      throw SapException('Serial number ${missing.join(', ')} of item $itemCode does not exist in SAP.');
    }
    return known;
  }

  /// Batches, serials and bin allocations of one document line. [to] is the
  /// receiving (or, for issues, the issuing) location; transfers pass both.
  /// A part with its own bin ([_Part.from], [_Part.to]) goes there instead:
  /// a batch split over bins gives one batch row and one row per bin.
  /// Serials taken [from] a location are existing ones of [itemCode] and go
  /// with their system number; received serials are new and have none.
  Future<Json> details(List<_Part> parts,
      {required String itemCode, LocationRef? to, LocationRef? from, bool transfer = false}) async {
    final md = session.master;
    // A batch read from a label (GS1 AI 10) is not sent for an item that is
    // not batch-managed: its quantity goes as plain stock.
    final batchManaged = (await md.item(itemCode))?.isBatch ?? true;
    final batches = <String, List<_Part>>{};
    final serials = <String>[];
    final bySerial = <_Part>[];
    final plain = <_Part>[];
    for (final p in parts) {
      if (p.serial != null) {
        serials.add(p.serial!);
        bySerial.add(p);
      } else if (p.batch != null && batchManaged) {
        batches.putIfAbsent(p.batch!, () => []).add(p);
      } else if (p.qty > 0) {
        plain.add(p);
      }
    }
    final sys = from == null ? const <String, int>{} : await sysNumbers(itemCode, serials);
    final entries = <({int baseLine, List<_Part> parts})>[
      for (final (i, b) in batches.values.indexed) (baseLine: i, parts: b),
      for (final (i, p) in bySerial.indexed) (baseLine: i, parts: [p]),
      if (plain.isNotEmpty) (baseLine: -1, parts: plain),
    ];
    Future<List<Json>> alloc(LocationRef? Function(_Part) at, String? action) async {
      final out = <Json>[];
      for (final e in entries) {
        final byBin = <int, double>{};
        for (final p in e.parts) {
          final loc = at(p);
          final abs = loc == null ? null : await md.binAbs(loc.warehouseCode, loc.binCode);
          if (abs != null) byBin[abs] = (byBin[abs] ?? 0) + p.qty;
        }
        for (final MapEntry(key: abs, value: qty) in byBin.entries) {
          out.add({
            'BinAbsEntry': abs,
            'Quantity': qty,
            'SerialAndBatchNumbersBaseLine': e.baseLine,
            'BinActionType': ?action,
          });
        }
      }
      return out;
    }

    LocationRef? source(_Part p) => p.from ?? from;
    LocationRef? target(_Part p) => p.to ?? to;

    return {
      if (batches.isNotEmpty)
        'BatchNumbers': [
          for (final e in batches.entries)
            {
              'BatchNumber': e.key,
              'Quantity': e.value.fold<double>(0, (s, p) => s + p.qty),
              if (e.value.map((p) => p.expiry).nonNulls.firstOrNull case final expiry?) 'ExpiryDate': sapDate(expiry),
            },
        ],
      if (serials.isNotEmpty)
        'SerialNumbers': [
          for (final s in serials) serialRow(s, sys),
        ],
      if (transfer)
        'StockTransferLinesBinAllocations': [
          ...await alloc(source, 'batFromWarehouse'),
          ...await alloc(target, 'batToWarehouse'),
        ]
      else
        'DocumentLinesBinAllocations': await alloc(to != null ? target : source, null),
    };
  }

  /// Splits [qty] of an item at [from] into batches (first expiry first)
  /// or serials when the caller did not choose them. [taken] (batch ->
  /// quantity) is already used at [from] and is not handed out again.
  Future<List<_Part>> allocate(String itemCode, LocationRef from, double qty,
      {Map<String, double> taken = const {}}) async {
    final md = session.master;
    final item = await md.item(itemCode);
    if (item == null || (!item.isBatch && !item.isSerial)) return [_Part(qty)];
    final bin = md.binManaged(from.warehouseCode) ? from.binCode : null;
    final rows = (await inventory.stockRows(item: itemCode, whs: from.warehouseCode, withDates: true))
        .where((r) => bin == null || r.binCode == bin)
        .toList()
      ..sort((a, b) => (a.expiry ?? DateTime(2100)).compareTo(b.expiry ?? DateTime(2100)));
    final parts = <_Part>[];
    final used = {...taken};
    var left = qty;
    for (final r in rows) {
      if (left <= 0) break;
      if (item.isSerial) {
        parts.add(_Part(1, serial: r.serial));
        left -= 1;
      } else {
        var free = r.quantity;
        if (used[r.batch] case final u? when u > 0) {
          final d = u < free ? u : free;
          free -= d;
          used[r.batch!] = u - d;
        }
        if (free <= 1e-9) continue;
        final take = left < free ? left : free;
        parts.add(_Part(take, batch: r.batch));
        left -= take;
      }
    }
    if (left > 1e-9) {
      throw SapException('Not enough stock of $itemCode in ${from.label} to allocate batches or serial numbers.');
    }
    return parts;
  }
}

class _Part {
  const _Part(this.qty, {this.batch, this.serial, this.expiry, this.from, this.to});
  final double qty;
  final String? batch;
  final String? serial;
  final DateTime? expiry;

  /// This part's own bins; null = those of its document line.
  final LocationRef? from;
  final LocationRef? to;
}

/// One picked quantity of a pick list line: its bin (null when the
/// warehouse has no bins) and its batch or serial, if any.
typedef PickPart = ({int? binAbs, String? batch, String? serial, double qty});

/// The `PickListsLines` entry for one line. Each batch or serial is listed
/// once; each bin gets one allocation per batch/serial picked there, which
/// points at it by index. So 5 of batch X from bin 11 and 5 of batch X from
/// bin 375 give one batch row (X × 10) and two bin rows (11 × 5, 375 × 5).
/// Batches, serials and (in a bin warehouse) bin allocations are always
/// sent, empty when none, so a reset line drops what it held. Each serial
/// goes with its system number from [sysNumbers] (see [_Docs.sysNumbers]).
@visibleForTesting
Json pickListLine(int lineNum, double pickedQty, List<PickPart> parts,
    {required bool binManaged, Map<String, int> sysNumbers = const {}}) {
  final batchQty = <String, double>{};
  final serials = <String>[];
  final alloc = <(int, int), double>{};
  for (final p in parts) {
    final int baseLine;
    if (p.serial != null) {
      baseLine = serials.length;
      serials.add(p.serial!);
    } else if (p.batch != null) {
      final i = batchQty.keys.toList().indexOf(p.batch!);
      baseLine = i < 0 ? batchQty.length : i;
      batchQty[p.batch!] = (batchQty[p.batch!] ?? 0) + p.qty;
    } else {
      baseLine = -1;
    }
    if (p.binAbs case final abs?) alloc[(abs, baseLine)] = (alloc[(abs, baseLine)] ?? 0) + p.qty;
  }
  return {
    'LineNumber': lineNum,
    'PickedQuantity': pickedQty,
    if (binManaged)
      'DocumentLinesBinAllocations': [
        for (final e in alloc.entries)
          {
            'BinAbsEntry': e.key.$1,
            'Quantity': e.value,
            'SerialAndBatchNumbersBaseLine': e.key.$2,
            'AllowNegativeQuantity': 'tNO',
            'BaseLineNumber': lineNum,
          },
      ],
    'BatchNumbers': [
      for (final e in batchQty.entries) {'BatchNumber': e.key, 'Quantity': e.value, 'BaseLineNumber': lineNum},
    ],
    'SerialNumbers': [
      for (final s in serials) serialRow(s, sysNumbers, baseLineNumber: lineNum),
    ],
  };
}

/// The `PickListsLines` entry that leaves a line as SAP holds it ([raw]).
Json _pickListLineAsHeld(Json raw, {required bool binManaged}) {
  final n = _int(raw['LineNumber']);
  return {
    'LineNumber': n,
    'PickedQuantity': _num(raw['PickedQuantity']),
    if (binManaged)
      'DocumentLinesBinAllocations': [for (final a in _list(raw['DocumentLinesBinAllocations'])) _binRow(a, n)],
    'BatchNumbers': [
      for (final b in _list(raw['BatchNumbers']))
        {'BatchNumber': b['BatchNumber'], 'Quantity': b['Quantity'], 'BaseLineNumber': n},
    ],
    'SerialNumbers': [
      for (final s in _list(raw['SerialNumbers']))
        {
          'SystemSerialNumber': ?s['SystemSerialNumber'],
          'InternalSerialNumber': ?s['InternalSerialNumber'],
          'Quantity': 1,
          'BaseLineNumber': n,
        },
    ],
  };
}

/// One `SerialNumbers` entry: the serial by number and, when SAP already
/// holds it, by its system number too ([sysNumbers]: serial -> OSRN.SysNumber).
@visibleForTesting
Json serialRow(String serial, Map<String, int> sysNumbers, {int? baseLineNumber}) => {
      'SystemSerialNumber': ?sysNumbers[serial],
      'InternalSerialNumber': serial,
      'Quantity': 1,
      'BaseLineNumber': ?baseLineNumber,
    };

// Stock transfer types (U_stType on OWTQ/OWTR), from "Updating Mandatory
// fields" v2.1 and "BC_Stock Transfer with Transit" v1.1: I Internal /
// Bin-to-Bin, B Branch Transfer, R Branch Transfer Received, T Branch
// Transfer Transit, C Consignment Fillup, D Consignment Pickup, A
// Consignment Addition, S Consignment Transit, J Jobwork; -1 = not chosen.

/// U_stType of a stock transfer based on a request of [requestType]
/// ("Updating Mandatory fields" v2.1, I.B: take OWTQ.U_stType over, never
/// the bin-to-bin 'I', which is only for transfers without a request). The
/// request's value is copied, '-1' (default) included; a transfer that
/// receives a branch transit request (T) is 'R' (Branch Transfer Received).
/// Null when the request has no value.
@visibleForTesting
String? transferTypeFor(String? requestType) => switch (requestType?.trim()) {
      null || '' => null,
      'T' => 'R',
      final t => t,
    };

/// Goods in transit: a transfer from a request of type B (branch) or C/A
/// (consignment) moves the stock into the GIT warehouse (the request's To
/// warehouse); a second request, RFST-2, then asks to move it on from there
/// to the line's destination warehouse (WTQ1.U_dWhsCode). Returns RFST-2's
/// type (T = Branch Transfer Transit, S = Consignment Transit), or null when
/// the request is not a GIT one.
@visibleForTesting
String? gitRequestTypeFor(String? requestType) => switch (requestType?.trim()) {
      'B' => 'T',
      'C' || 'A' => 'S',
      _ => null,
    };

/// The GIT follow-up request (RFST-2) for a transfer into [gitWarehouse]:
/// each posted transfer line moves on from [gitWarehouse] to its destination
/// warehouse ([destinations]: transfer line index -> WTQ1.U_dWhsCode) with
/// the same batches and serials. Lines without a destination, or whose
/// destination is the GIT warehouse itself, are left out; null when none is
/// left.
@visibleForTesting
Json? gitRequestBody({
  required String type,
  required String gitWarehouse,
  required List<Json> transferLines,
  required Map<int, String> destinations,
  required String comments,
  Json dates = const {},
  bool withType = true,
}) {
  final lines = <Json>[
    for (final (i, l) in transferLines.indexed)
      if (destinations[i] case final dest? when dest.isNotEmpty && dest != gitWarehouse)
        {
          'ItemCode': l['ItemCode'],
          'Quantity': l['Quantity'],
          'FromWarehouseCode': gitWarehouse,
          'WarehouseCode': dest,
          if (_list(l['BatchNumbers']).isNotEmpty)
            'BatchNumbers': [
              for (final b in _list(l['BatchNumbers'])) {'BatchNumber': b['BatchNumber'], 'Quantity': b['Quantity']},
            ],
          if (_list(l['SerialNumbers']).isNotEmpty)
            'SerialNumbers': [
              for (final s in _list(l['SerialNumbers']))
                {
                  'SystemSerialNumber': ?s['SystemSerialNumber'],
                  'InternalSerialNumber': s['InternalSerialNumber'],
                  'Quantity': 1,
                },
            ],
        },
  ];
  if (lines.isEmpty) return null;
  return {
    ...dates,
    if (withType) 'U_stType': type,
    'FromWarehouse': gitWarehouse,
    'ToWarehouse': lines.first['WarehouseCode'],
    'Comments': comments,
    'StockTransferLines': lines,
  };
}

/// Bin stock of one batch: the bin and the quantity it holds.
typedef BinStock = ({int binAbs, double qty});

/// Every `DocumentLines` entry of a sales order / reserve invoice with the
/// batches and serials picked from it ([picked]: LineNum -> parts) added,
/// serials with their system number from [sysNumbers] (item -> serial ->
/// OSRN.SysNumber), for a PATCH
/// with replaceCollections. Each line carries ItemCode, WarehouseCode,
/// Quantity, its full BatchNumbers and, in a bin warehouse, bin allocations
/// that cover every batch in full; SAP refuses a batch without them (-4014
/// "Cannot add row without complete selection of batch/serial numbers").
/// Bins come from the pick first, then from the bins the line already
/// holds, then from [binStock] (by batch or serial number). A picked serial
/// the line does not hold yet is added after those it holds, with one bin
/// allocation where it was picked. Returns null when no line changes.
@visibleForTesting
Future<List<Json>?> baseDocumentLines(
  List<Json> lines,
  Map<int, List<PickPart>> picked, {
  required bool Function(String warehouseCode) binManaged,
  required Future<List<BinStock>> Function(String itemCode, String warehouseCode, String lot) binStock,
  Map<String, Map<String, int>> sysNumbers = const {},
}) async {
  var changed = false;
  final out = <Json>[];
  for (final l in lines) {
    final lineNum = _int(l['LineNum']);
    final item = '${l['ItemCode'] ?? ''}';
    final whs = '${l['WarehouseCode'] ?? ''}';
    final oldBatches = _list(l['BatchNumbers']);
    final oldBins = _list(l['DocumentLinesBinAllocations']);
    final oldSerials = _list(l['SerialNumbers']);

    // Batch -> quantity the line must hold: what it holds, raised to what was picked.
    final target = <String, double>{};
    for (final b in oldBatches) {
      final no = '${b['BatchNumber']}';
      target[no] = (target[no] ?? 0) + _num(b['Quantity']);
    }
    final pickedQty = <String, double>{};
    final pickedBins = <String, Map<int, double>>{};
    for (final p in picked[lineNum] ?? const <PickPart>[]) {
      final no = p.batch;
      if (no == null) continue;
      pickedQty[no] = (pickedQty[no] ?? 0) + p.qty;
      if (p.binAbs case final abs?) {
        final at = pickedBins.putIfAbsent(no, () => {});
        at[abs] = (at[abs] ?? 0) + p.qty;
      }
    }
    for (final MapEntry(key: no, value: qty) in pickedQty.entries) {
      if (qty > (target[no] ?? 0)) target[no] = qty;
    }

    // Serials picked that the line does not hold yet (by number or system number).
    final sys = sysNumbers[item] ?? const <String, int>{};
    bool holds(String serial) => oldSerials.any((s) =>
        s['InternalSerialNumber'] == serial ||
        (sys[serial] != null && _int(s['SystemSerialNumber']) == sys[serial]));
    final newSerials = <String, int?>{};
    for (final p in picked[lineNum] ?? const <PickPart>[]) {
      if (p.serial case final no? when !holds(no)) newSerials[no] = p.binAbs;
    }

    final bins = <Json>[];
    if (target.isEmpty) {
      bins.addAll([for (final a in oldBins) _binRow(a, lineNum)]);
      if (newSerials.isNotEmpty) changed = true;
      if (newSerials.isNotEmpty && binManaged(whs)) {
        for (final (i, MapEntry(key: no, value: pickedBin)) in newSerials.entries.indexed) {
          final abs = pickedBin ?? (await binStock(item, whs, no)).where((s) => s.qty > 0).firstOrNull?.binAbs;
          if (abs == null) {
            throw SapException('Line ${lineNum + 1} ($item): serial number $no is in no bin of $whs, '
                'so it cannot be allocated in SAP.');
          }
          bins.add({
            'BinAbsEntry': abs,
            'Quantity': 1.0,
            'AllowNegativeQuantity': 'tNO',
            'SerialAndBatchNumbersBaseLine': oldSerials.length + i,
            'BaseLineNumber': lineNum,
          });
        }
      }
    } else if (binManaged(whs)) {
      for (final (i, MapEntry(key: no, value: qty)) in target.entries.indexed) {
        final at = <int, double>{...?pickedBins[no]};
        var left = qty - at.values.fold<double>(0, (s, v) => s + v);
        void take(int abs, double holds) {
          final t = holds - (at[abs] ?? 0);
          if (left <= 1e-9 || t <= 1e-9) return;
          final q = t < left ? t : left;
          at[abs] = (at[abs] ?? 0) + q;
          left -= q;
        }

        for (final a in oldBins) {
          final ref = _int(a['SerialAndBatchNumbersBaseLine']);
          if (ref >= 0 && ref < oldBatches.length && '${oldBatches[ref]['BatchNumber']}' == no) {
            take(_int(a['BinAbsEntry']), _num(a['Quantity']));
          }
        }
        if (left > 1e-9) {
          for (final s in await binStock(item, whs, no)) {
            take(s.binAbs, s.qty);
          }
        }
        if (left > 1e-9) {
          throw SapException('Line ${lineNum + 1} ($item): no bin in $whs holds the remaining '
              '${_qty(left)} of batch $no, so it cannot be allocated in SAP.');
        }
        for (final MapEntry(key: abs, value: q) in at.entries) {
          if (q > 1e-9) {
            bins.add({
              'BinAbsEntry': abs,
              'Quantity': q,
              'AllowNegativeQuantity': 'tNO',
              'SerialAndBatchNumbersBaseLine': i,
              'BaseLineNumber': lineNum,
            });
          }
        }
      }
    }
    final batches = [
      for (final MapEntry(key: no, value: qty) in target.entries) {'BatchNumber': no, 'Quantity': qty},
    ];
    if (target.isNotEmpty &&
        (_canon(batches, const ['BatchNumber', 'Quantity']) != _canon(oldBatches, const ['BatchNumber', 'Quantity']) ||
            _canon(bins, _binKeys) != _canon(oldBins, _binKeys))) {
      changed = true;
    }
    out.add({
      'LineNum': lineNum,
      'ItemCode': item,
      'WarehouseCode': whs,
      'Quantity': _num(l['Quantity']),
      if (batches.isNotEmpty) 'BatchNumbers': batches,
      if (oldSerials.isNotEmpty || newSerials.isNotEmpty)
        'SerialNumbers': [
          for (final s in oldSerials)
            {
              'SystemSerialNumber': ?s['SystemSerialNumber'],
              'InternalSerialNumber': ?s['InternalSerialNumber'],
              'Quantity': _num(s['Quantity']),
            },
          for (final no in newSerials.keys) serialRow(no, sys),
        ],
      if (bins.isNotEmpty) 'DocumentLinesBinAllocations': bins,
    });
  }
  return changed ? out : null;
}

const _binKeys = ['BinAbsEntry', 'SerialAndBatchNumbersBaseLine', 'Quantity'];

Json _binRow(Json a, int lineNum) => {
      'BinAbsEntry': _int(a['BinAbsEntry']),
      'Quantity': _num(a['Quantity']),
      'AllowNegativeQuantity': 'tNO',
      'SerialAndBatchNumbersBaseLine': a['SerialAndBatchNumbersBaseLine'] ?? -1,
      'BaseLineNumber': lineNum,
    };

/// Order-independent form of [rows] over [keys], to tell whether they changed.
String _canon(List<Json> rows, List<String> keys) =>
    ([for (final r in rows) keys.map((k) => r[k] is num ? _num(r[k]).toString() : '${r[k]}').join('|')]..sort())
        .join(';');

String sapDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _comments(Iterable<String?> parts) {
  final s = parts.where((p) => p != null && p.trim().isNotEmpty).join(' · ');
  return s.length > 250 ? s.substring(0, 250) : s;
}

double _num(Object? v) => (v as num?)?.toDouble() ?? 0;
/// The picker-facing message for scanned batches that SAP does not hold
/// for their item in the pick list's warehouse ([known]: item -> batches
/// in stock there), or null when every batch is known.
@visibleForTesting
/// [known]: batches SAP holds per "item|warehouse".
String? unknownBatchesMessage(PickList pl, List<PickInput> picks, Map<String, Set<String>> known) {
  final rows = <String>[];
  final warehouses = <String>{};
  for (final pick in picks) {
    if (pick.pickedQty <= 0) continue;
    final line = pl.lines.where((l) => l.lineNum == pick.lineNum).firstOrNull;
    if (line == null) continue;
    final whs = pl.warehouseOf(line);
    final inStock = known['${line.itemCode}|$whs'];
    if (inStock == null) continue;
    for (final MapEntry(key: bin, value: batches) in pick.batchesByBin.entries) {
      for (final MapEntry(key: batch, value: qty) in batches.entries) {
        if (qty > 0 && !inStock.contains(batch)) {
          rows.add('• ${line.itemCode}\n   Batch $batch · Qty ${_qty(qty)}${bin.isEmpty || bin == whs ? '' : ' · Bin $bin'}');
          warehouses.add(whs);
        }
      }
    }
  }
  if (rows.isEmpty) return null;
  final one = rows.length == 1;
  return '${one ? 'This batch is' : 'These batches are'} not in SAP for ${one ? 'its' : 'their'} item '
      '(not created, or no stock in warehouse ${warehouses.join(', ')}):\n\n'
      '${rows.join('\n')}\n\n'
      'Remove ${one ? 'it' : 'them'} from the line and scan a batch that SAP holds. Nothing was saved.';
}

/// What [line], as SAP holds it now, held before the picks of this session.
/// That is what it holds now, unless a save that SAP never answered
/// ([unanswered]) got through after all: then it is what it held before that
/// one, whose picks are sent again. Throws when the line holds neither.
@visibleForTesting
List<SavedPick> picksBefore(PickLine line, PickAttempts? unanswered) {
  if (unanswered == null) return line.savedPicks;
  return unanswered.before(line) ??
      (throw SapException('SAP did not answer the last save, and ${line.itemCode} was changed on this pick list '
          'since. It is not certain whether that save is in SAP.\n\n'
          'Go back and open the pick list again: it then asks what to do with these scans. Nothing was saved now.'));
}

/// All [line] holds with [add] on top of [before]. A serial it already holds
/// counts once.
@visibleForTesting
PickInput withPicks(PickLine line, List<SavedPick> before, PickInput? add) {
  final byBin = <String, double>{};
  final batches = <String, Map<String, double>>{};
  final serials = {for (final p in before) ?p.serial, ...?add?.serials};
  void put(String bin, double qty) => byBin[bin] = (byBin[bin] ?? 0) + qty;
  void putBatch(String bin, String batch, double qty) {
    final m = batches.putIfAbsent(bin, () => {});
    m[batch] = (m[batch] ?? 0) + qty;
  }

  for (final p in before) {
    put(p.bin, p.quantity);
    if (p.batch case final batch?) putBatch(p.bin, batch, p.quantity);
  }
  if (add != null && add.pickedQty > 0) {
    (add.byBin.isNotEmpty ? add.byBin : {add.binCode: add.pickedQty}).forEach(put);
    add.batchesByBin.forEach((bin, m) => m.forEach((batch, qty) => putBatch(bin, batch, qty)));
  }
  return PickInput(
    lineNum: line.lineNum,
    pickedQty: serials.isNotEmpty ? serials.length.toDouble() : byBin.values.fold(0, (s, q) => s + q),
    binCode: add?.binCode ?? line.binCode,
    byBin: byBin,
    batchesByBin: batches,
    serials: [...serials],
  );
}

/// The message for lines that would hold more than they require, because SAP
/// holds more of them than when the list was opened here, or their sales order
/// or transfer request was lowered since; null when none does.
/// [held]: before this save, [whole]: with it, [added]: picked here.
String? _tooMuchPickedMessage(
    PickList pl, Map<int, List<SavedPick>> held, Map<int, PickInput?> whole, Map<int, PickInput> added) {
  final rows = <String>[];
  for (final line in pl.lines) {
    final n = line.lineNum;
    if (!added.containsKey(n) || (whole[n]?.pickedQty ?? 0) <= line.requiredQty + 1e-6) continue;
    final before = held[n]!.fold<double>(0, (s, p) => s + p.quantity);
    final open = line.requiredQty - before;
    rows.add('• ${line.itemCode}\n   In SAP ${_qty(before)} of ${_qty(line.requiredQty)}'
        ' · Still open ${_qty(open > 0 ? open : 0)} · Picked here ${_qty(added[n]!.pickedQty)}');
  }
  if (rows.isEmpty) return null;
  final order = pl.transferRequestNum == null ? 'sales order' : 'transfer request';
  return 'More was picked on this pick list in SAP, or its $order was lowered, after it was opened here:'
      '\n\n${rows.join('\n')}\n\n'
      'Lower or remove these scans, or open the pick list again. Nothing was saved.';
}

/// The message for a [line] whose picks SAP does not describe in full: they
/// could only be guessed, and a save would overwrite them with the guess.
String _unreadablePicksMessage(PickLine line) =>
    'SAP does not say which bin, batch or serial number all of the ${_qty(line.pickedQty)} already picked of '
    '${line.itemCode} came from, so nothing can be added to this line here. '
    'Finish it in SAP Business One. Nothing was saved.';

/// To the 6 decimals SAP keeps: 50 - 49.9 is 0.1.
String _qty(double v) {
  final r = (v * 1e6).roundToDouble() / 1e6;
  return r == r.roundToDouble() ? r.toInt().toString() : '$r';
}
int _int(Object? v) => (v as num?)?.toInt() ?? 0;
List<Json> _list(Object? v) => ((v as List?) ?? const []).cast<Json>();

/// Item codes of a document's lines.
Iterable<String> _lineItems(Object? lines) => _list(lines).map((l) => '${l['ItemCode']}');
String _since(int days) => sapDate(DateTime.now().subtract(Duration(days: days)));

/// What [doc] has open of each line of [rows] (line and quantity), given its
/// [lines] (item and open quantity) as SAP holds them now. Throws when the
/// rows of a line take more.
Map<int, double> _stillOpen(String doc, List<(int, double)> rows, Map<int, (String, double)> lines) {
  final wanted = <int, double>{};
  for (final (n, qty) in rows) {
    wanted[n] = (wanted[n] ?? 0) + qty;
  }
  for (final MapEntry(key: n, value: qty) in wanted.entries) {
    final (item, open) = lines[n] ?? (null, 0.0);
    if (qty > open + 1e-9) {
      throw SapException('$doc line ${n + 1}${item == null ? '' : ' ($item)'} has only ${_qty(open)} open, '
          'not ${_qty(qty)}. It changed in SAP: go back and open it again. Nothing was saved.');
    }
  }
  return {for (final n in wanted.keys) n: lines[n]!.$2};
}

// ---------------------------------------------------------------------------
// Goods Receipt PO (OPDN) against purchase orders (OPOR)
// ---------------------------------------------------------------------------

class SlPurchaseOrderRepository implements PurchaseOrderRepository {
  SlPurchaseOrderRepository(SlSession s, LocalActivityRepository a, SlInventoryRepository i) : _d = _Docs(s, a, i);
  final _Docs _d;

  static const _select = 'DocEntry,DocNum,CardCode,CardName,DocDate,DocDueDate,NumAtCard,DocumentLines';

  @override
  Future<List<PurchaseOrder>> openOrders() async {
    final rows = await _d.sl.getAll('PurchaseOrders', query: {
      r'$select': _select,
      r'$filter': "DocumentStatus eq 'bost_Open'",
      r'$orderby': 'DocDueDate,DocEntry',
    });
    final md = _d.session.master;
    await md.loadItems([for (final r in rows) ..._lineItems(r['DocumentLines'])]);
    final cities = await _d.session.partnerCities(rows.map((r) => '${r['CardCode']}'));
    return [
      for (final r in rows)
        if (_po(r, md, cities) case final po when po.lines.isNotEmpty && po.status != PoStatus.received) po,
    ];
  }

  @override
  Future<PurchaseOrder> order(int docEntry) async {
    final j = await _d.sl.get('PurchaseOrders($docEntry)', query: {r'$select': _select});
    final md = _d.session.master;
    await md.loadItems(_lineItems(j['DocumentLines']));
    return _po(j, md, await _d.session.partnerCities(['${j['CardCode']}']));
  }

  PurchaseOrder _po(Json j, SlMasterData md, Map<String, String> cities) {
    final lines = [
      for (final l in _list(j['DocumentLines']))
        if (md.knownItem('${l['ItemCode']}') != null)
          PoLine(
            lineNum: _int(l['LineNum']),
            itemCode: '${l['ItemCode']}',
            orderedQty: _num(l['Quantity']),
            receivedQty: _num(l['Quantity']) - _num(l['RemainingOpenQuantity']),
            warehouseCode: '${l['WarehouseCode'] ?? ''}',
            unitPrice: _num(l['UnitPrice']),
          ),
    ];
    final firstLine = _list(j['DocumentLines']).firstOrNull;
    return PurchaseOrder(
      docEntry: _int(j['DocEntry']),
      docNum: _int(j['DocNum']),
      vendor: BusinessPartner(
        cardCode: '${j['CardCode']}',
        name: '${j['CardName'] ?? ''}',
        city: cities['${j['CardCode']}'] ?? '',
      ),
      docDate: parseSapDate(j['DocDate']) ?? DateTime.now(),
      dueDate: parseSapDate(j['DocDueDate']) ?? DateTime.now(),
      warehouseCode: '${firstLine?['WarehouseCode'] ?? ''}',
      lines: lines,
      vendorRef: j['NumAtCard'] as String?,
    );
  }

  @override
  Future<PostingResult> postReceipt(int docEntry, LocationRef destination, List<ReceiptLineInput> lines,
      {required String user, Future<void> Function(Map<int, double> open)? onSend}) async {
    // Read again: a receipt posted elsewhere since the screen loaded the
    // order must not push a line over its open quantity.
    final po = await order(docEntry);
    final open = _stillOpen('PO ${po.docNum}', [for (final l in lines) (l.lineNum, l.quantity)],
        {for (final l in po.lines) l.lineNum: (l.itemCode, l.openQty)});
    final byLine = <int, List<_Part>>{};
    // Each line stays in its own warehouse (a PO may mix MGS and FGS); its
    // scans may go into several bins there.
    final toByLine = <int, LocationRef>{};
    for (final input in lines) {
      final to = input.to ?? destination;
      toByLine.putIfAbsent(input.lineNum, () => to);
      byLine.putIfAbsent(input.lineNum, () => []).addAll(input.serials.isNotEmpty
          ? [for (final s in input.serials) _Part(1, serial: s, to: to)]
          : [_Part(input.quantity, batch: input.batch, expiry: input.expiry, to: to)]);
    }
    final docLines = <Json>[
      for (final e in byLine.entries)
        {
          'BaseType': SapObject.purchaseOrder.objType,
          'BaseEntry': docEntry,
          'BaseLine': e.key,
          'Quantity': e.value.fold<double>(0, (s, p) => s + p.qty),
          'WarehouseCode': toByLine[e.key]!.warehouseCode,
          ...await _d.details(e.value,
              itemCode: po.lines.firstWhere((l) => l.lineNum == e.key).itemCode, to: toByLine[e.key]!),
        },
    ];
    final receipt = {
      ..._d.dates,
      'CardCode': po.vendor.cardCode,
      'Comments': _comments(['MWM', 'PO ${po.docNum}']),
      'DocumentLines': docLines,
    };
    await onSend?.call(open);
    final res = await _d.sl.post('PurchaseDeliveryNotes', receipt);
    return _d.record(SapObject.goodsReceiptPo, _int(res['DocNum']), [for (final l in lines) l.quantity], po.vendor.name, user);
  }
}

// ---------------------------------------------------------------------------
// Pick lists (OPKL) and deliveries (ODLN)
// ---------------------------------------------------------------------------

/// The documents pick lists are released from that are picked here, and their
/// Service Layer entity. SAP also releases production orders (202): the app
/// does not pick those, and must not take them for another document.
const _pickSources = {
  SapObject.salesOrder: 'Orders',
  SapObject.reserveInvoice: 'Invoices',
  SapObject.transferRequest: 'InventoryTransferRequests',
};

/// What [pickLine] was released from; null when that is not picked here.
SapObject? _pickSource(Json pickLine) =>
    _pickSources.keys.where((o) => '${o.objType}' == '${pickLine['BaseObjectType']}').firstOrNull;

/// The document of [pickLine]. Both parts are needed: a sales order and a
/// transfer request may have the same DocEntry.
String _baseKey(Json pickLine) => '${pickLine['BaseObjectType']}:${pickLine['OrderEntry']}';

/// A transfer request with its lines also as `DocumentLines`, as a sales order
/// has them: picked in the warehouse, and from the bins, they leave. Where
/// they go is `ToWarehouseCode`.
Json _requestAsOrder(Json request) {
  String from(Json l) => switch ('${l['FromWarehouseCode'] ?? ''}') {
        '' => '${request['FromWarehouse'] ?? ''}',
        final whs => whs,
      };
  return {
    ...request,
    'DocumentLines': [
      for (final l in _list(request['StockTransferLines']))
        {
          ...l,
          'WarehouseCode': from(l),
          'ToWarehouseCode': switch ('${l['WarehouseCode'] ?? ''}') {
            '' => '${request['ToWarehouse'] ?? ''}',
            final whs => whs,
          },
          'DocumentLinesBinAllocations': [
            for (final a in _list(l['StockTransferLinesBinAllocations']))
              if (a['BinActionType'] != 'batToWarehouse') a,
          ],
        },
    ],
  };
}

/// The other way round: [lines] of [baseDocumentLines] as the
/// `StockTransferLines` of [request]. The warehouse and bins a line goes to
/// stay as they are.
@visibleForTesting
List<Json> transferRequestLines(Json request, List<Json> lines) {
  final held = {for (final l in _list(request['StockTransferLines'])) _int(l['LineNum']): l};
  return [
    for (final l in lines)
      {
        'LineNum': l['LineNum'],
        'ItemCode': l['ItemCode'],
        'Quantity': l['Quantity'],
        'FromWarehouseCode': l['WarehouseCode'],
        'WarehouseCode': ?held[l['LineNum']]?['WarehouseCode'],
        'BatchNumbers': ?l['BatchNumbers'],
        'SerialNumbers': ?l['SerialNumbers'],
        if ([
          for (final a in _list(l['DocumentLinesBinAllocations'])) {...a, 'BinActionType': 'batFromWarehouse'},
          for (final a in _list(held[l['LineNum']]?['StockTransferLinesBinAllocations']))
            if (a['BinActionType'] == 'batToWarehouse')
              {..._binRow(a, _int(l['LineNum'])), 'BinActionType': 'batToWarehouse'},
        ]
            case final bins when bins.isNotEmpty)
          'StockTransferLinesBinAllocations': bins,
      },
  ];
}

/// What a pick list line ([pick]) requires by now, in all, given the [row] of
/// the document it was released from: what was released, but no more than the
/// row orders or requests, nor than is picked already and still open on it.
/// SAP leaves the released quantity (PKL1) as it was when the row is lowered,
/// closed or delivered otherwise later on.
@visibleForTesting
double pickRequired(Json pick, Json row) {
  final picked = _num(pick['PickedQuantity']);
  final before = _num(pick['PreviouslyReleasedQuantity']);
  final released = before > 0 ? before : _num(pick['ReleasedQuantity']) + picked;
  // A reserve invoice can't be changed once it is added.
  if (_pickSource(pick) == SapObject.reserveInvoice || row['Quantity'] == null) return released;
  final ordered = _num(row['Quantity']);
  final open = row['LineStatus'] == 'bost_Close' ? 0.0 : _num(row['RemainingOpenQuantity'] ?? ordered);
  // Ordered in another unit than it is stocked in, the larger number counts, as
  // SAP does not say which unit the pick list is in: no pick is refused that
  // the row still needs.
  final stocked = _num(row['InventoryQuantity']);
  final unit = ordered > 0 && stocked > ordered ? stocked / ordered : 1.0;
  // SAP does not say either whether the picks were delivered, and so left the
  // open quantity already. Both limits together are right either way.
  return min(released, min(ordered * unit, picked + open * unit));
}

/// Reads pick lists together with the documents they were released from
/// ([_pickSources]): item, warehouse, customer and what is still ordered live
/// there.
class _PickLists {
  _PickLists(this._d);
  final _Docs _d;

  Future<Json> raw(int absEntry) => _d.sl.get('PickLists($absEntry)');

  Future<List<Json>> rawOpen() => _d.sl.getAll('PickLists', query: {r'$filter': "Status ne 'ps_Closed'"});

  /// Base documents by [_baseKey], a few per round trip: read one by one, the
  /// 38 orders of the client's open pick lists took 9 s (log of 2026-12-28).
  /// Those of a kind not picked here are left out, and with [skipUnreadable]
  /// also those SAP does not hold or does not let the user read; otherwise
  /// such a document throws. [withType]: with the type of the transfer
  /// requests, which only some companies have.
  Future<Map<String, Json>> bases(Iterable<Json> pickLists,
      {bool skipUnreadable = false, bool withType = false}) async {
    final sources = <String, (SapObject, Object?)>{
      for (final p in pickLists)
        for (final l in _list(p['PickListsLines']))
          if (_pickSource(l) case final source?) _baseKey(l): (source, l['OrderEntry']),
    };
    const perBatch = 20;
    final paths = [
      for (final (source, entry) in sources.values)
        (
          '${_pickSources[source]}($entry)',
          {
            r'$select': source == SapObject.transferRequest
                ? 'DocEntry,DocNum,FromWarehouse,ToWarehouse,StockTransferLines${withType ? ',U_stType' : ''}'
                : 'DocEntry,DocNum,CardCode,CardName,Address2,DocumentLines',
          },
        ),
    ];
    final docs = <Json?>[
      if (paths.length == 1 && !skipUnreadable)
        await _d.sl.get(paths.single.$1, query: paths.single.$2)
      else
        for (var i = 0; i < paths.length; i += perBatch)
          for (final text in await switch (paths.skip(i).take(perBatch).toList()) {
            final some when skipUnreadable => _d.sl.batchGetAllowed(some, orMissing: true),
            final some => _d.sl.batchGet(some),
          })
            text == null ? null : jsonDecode(text) as Json,
    ];
    return {
      for (final (i, MapEntry(:key, value: (source, _))) in sources.entries.indexed)
        if (docs[i] case final doc?) key: source == SapObject.transferRequest ? _requestAsOrder(doc) : doc,
    };
  }

  /// Whether the bin rows [allocs] add up to [quantity].
  static bool _total(List<Json> allocs, double quantity) =>
      (allocs.fold<double>(0, (s, a) => s + _num(a['Quantity'])) - quantity).abs() <= 1e-9;

  static Json? baseLine(Json pickLine, Map<String, Json> bases) {
    final doc = bases[_baseKey(pickLine)];
    return _list(doc?['DocumentLines']).where((l) => l['LineNum'] == pickLine['OrderRowID']).firstOrNull;
  }

  Future<PickList> toModel(Json p, Map<String, Json> bases) async {
    final md = _d.session.master;
    final pickLines = _list(p['PickListsLines']);
    await md.loadBins([
      for (final l in pickLines)
        for (final a in _list(l['DocumentLinesBinAllocations'])) _int(a['BinAbsEntry']),
    ]);
    // A list may mix documents: a sales order or invoice names it first, as
    // that is what the delivery is for.
    final read = pickLines.where((l) => bases.containsKey(_baseKey(l)));
    final first =
        read.where((l) => _pickSource(l) != SapObject.transferRequest).firstOrNull ?? read.firstOrNull;
    final source = first == null ? null : _pickSource(first);
    final base = first == null ? null : bases[_baseKey(first)];
    final lines = <PickLine>[];
    String? warehouse;
    for (final l in pickLines) {
      final bl = baseLine(l, bases);
      if (bl == null) continue;
      final whs = '${bl['WarehouseCode']}';
      warehouse ??= whs;
      final allocs = _list(l['DocumentLinesBinAllocations']);
      final suggested = allocs.isEmpty ? null : md.binCode(_int(allocs.first['BinAbsEntry']));
      final defaultBin = md.binManaged(whs) ? md.warehouses[whs]?.defaultBin ?? '' : whs;
      final bin = md.binManaged(whs) ? suggested ?? defaultBin : whs;
      final picked = _num(l['PickedQuantity']);
      final batchRows = _list(l['BatchNumbers']);
      final byBin = <String, double>{};
      final batchesByBin = <String, Map<String, double>>{};
      // Service Layer may give an unset number as "" rather than null.
      final serialRows = [
        for (final s in _list(l['SerialNumbers']))
          [s['InternalSerialNumber'], s['ManufacturerSerialNumber']]
              .whereType<String>()
              .where((v) => v.trim().isNotEmpty)
              .firstOrNull,
      ];
      final serialsByBin = <String, List<String>>{};
      void addBatch(String bin, String batch, double qty) {
        final m = batchesByBin.putIfAbsent(bin, () => {});
        m[batch] = (m[batch] ?? 0) + qty;
      }

      if (md.binManaged(whs)) {
        // On a batch or serial line only the rows naming one are picks: SAP
        // may list a bin for the open quantity too.
        final named = [for (final a in allocs) if (_int(a['SerialAndBatchNumbersBaseLine'] ?? -1) >= 0) a];
        for (final a in _total(allocs, picked) || !_total(named, picked) ? allocs : named) {
          final code = md.binCode(_int(a['BinAbsEntry']));
          final q = _num(a['Quantity']);
          if (code == null || q <= 0) continue;
          byBin[code] = (byBin[code] ?? 0) + q;
          final ref = _int(a['SerialAndBatchNumbersBaseLine'] ?? -1);
          final no = ref >= 0 && ref < batchRows.length ? batchRows[ref]['BatchNumber'] : null;
          if (no is String) addBatch(code, no, q);
          final serial = batchRows.isEmpty && ref >= 0 && ref < serialRows.length ? serialRows[ref] : null;
          if (serial != null) serialsByBin.putIfAbsent(code, () => []).add(serial);
        }
        // Bins that do not add up to the picked quantity are not trusted.
        if ((byBin.values.fold<double>(0, (s, q) => s + q) - picked).abs() > 1e-9) {
          byBin.clear();
          batchesByBin.clear();
          serialsByBin.clear();
        }
      } else {
        for (final b in batchRows) {
          if (b['BatchNumber'] case final String no) addBatch(whs, no, _num(b['Quantity']));
        }
      }
      lines.add(PickLine(
        lineNum: _int(l['LineNumber']),
        itemCode: '${bl['ItemCode']}',
        binCode: bin,
        defaultBin: defaultBin,
        warehouseCode: whs,
        requiredQty: pickRequired(l, bl),
        pickedQty: picked,
        batches: [
          for (final b in batchRows)
            if (b['BatchNumber'] case final String no) no,
        ],
        serials: [...serialRows.nonNulls],
        pickedByBin: byBin,
        batchesByBin: batchesByBin,
        serialsByBin: serialsByBin,
        request: _pickSource(l) != SapObject.transferRequest
            ? null
            : RequestRow(
                docNum: _int(bases[_baseKey(l)]!['DocNum']),
                toWarehouse: '${bl['ToWarehouseCode']}',
                quantity: _num(bl['Quantity']),
                openQty: _num(bl['RemainingOpenQuantity'] ?? bl['Quantity']),
                closed: bl['LineStatus'] == 'bost_Close' ||
                    l['PickStatus'] == 'ps_Closed' ||
                    p['Status'] == 'ps_Closed',
              ),
      ));
    }
    final docNum = _int(base?['DocNum']);
    return PickList(
      absEntry: _int(p['Absoluteentry'] ?? p['AbsoluteEntry']),
      salesOrderNum: source == SapObject.transferRequest ? 0 : docNum,
      reserveInvoiceNum: source == SapObject.reserveInvoice ? docNum : null,
      transferRequestNum: source == SapObject.transferRequest ? docNum : null,
      toWarehouse: '${base?['ToWarehouse'] ?? ''}',
      customer: BusinessPartner(cardCode: '${base?['CardCode'] ?? ''}', name: '${base?['CardName'] ?? ''}', city: ''),
      shipTo: '${base?['Address2'] ?? ''}'.replaceAll('\r', ', '),
      pickDate: parseSapDate(p['PickDate']) ?? DateTime.now(),
      warehouseCode: warehouse ?? '',
      lines: lines,
      delivered: p['Status'] == 'ps_Closed',
    );
  }

  /// Every open pick list. A load still running is shared, by Picking and
  /// Delivery alike: leaving the list and opening it again started a second
  /// one, which then waited for the first (log of 2026-12-28).
  Future<List<PickList>> open() {
    final session = _d.session;
    if (session.pickListLoad case final running?) return running;
    final load = _load();
    session.pickListLoad = load;
    void ended() {
      if (identical(session.pickListLoad, load)) session.pickListLoad = null;
    }

    load.then((_) => ended(), onError: (_) => ended());
    return load;
  }

  /// Runs [write], which changes what the pick lists hold. A load that began
  /// before it ended may show them as they were, so it is not shared further.
  Future<T> changing<T>(Future<T> Function() write) async {
    try {
      return await write();
    } finally {
      _d.session.pickListLoad = null;
    }
  }

  /// A line whose document cannot be read here is left out, so that one such
  /// pick list does not keep all others from being shown. A list without any
  /// other line has nothing to pick, and is not offered.
  Future<List<PickList>> _load() async {
    final raws = await rawOpen();
    final b = await bases(raws, skipUnreadable: true);
    for (final p in raws) {
      final out = {for (final l in _list(p['PickListsLines'])) if (!b.containsKey(_baseKey(l))) _baseKey(l)};
      if (out.isEmpty) continue;
      SapTrace.event('PICKLIST', '${p['Absoluteentry'] ?? p['AbsoluteEntry']}: lines of ${out.join(', ')} left out '
          '(object type:DocEntry), not picked here, not in SAP or not permitted');
    }
    return [for (final p in raws) await toModel(p, b)];
  }
}

class SlPickListRepository implements PickListRepository {
  SlPickListRepository(SlSession s, LocalActivityRepository a, SlInventoryRepository i)
      : _d = _Docs(s, a, i),
        _p = _PickLists(_Docs(s, a, i));
  final _Docs _d;
  final _PickLists _p;

  @override
  Future<List<PickList>> openPickLists() async => (await _p.open())
      // One with too much picked needs somebody to correct it.
      .where((p) => p.status == PickStatus.released || p.status == PickStatus.partiallyPicked || p.overPicked)
      .toList()
    ..sort((a, b) => a.absEntry.compareTo(b.absEntry));

  @override
  Future<PickList> pickList(int absEntry) async {
    final raw = await _p.raw(absEntry);
    if (kDebugMode) {
      for (final l in _list(raw['PickListsLines'])) {
        debugPrint('MWMDBG PickLists($absEntry) line ${l['LineNumber']}: picked=${l['PickedQuantity']} '
            'bins=${jsonEncode(l['DocumentLinesBinAllocations'])} batches=${jsonEncode(l['BatchNumbers'])}');
      }
    }
    return _p.toModel(raw, await _p.bases([raw]));
  }

  /// Whether SAP names the bin, and the batch or serial, of everything picked
  /// on [line], so that it can be sent back as it is.
  Future<bool> _readable(PickLine line, String whs) async {
    final md = _d.session.master;
    if (line.pickedQty <= 0) return true;
    if (md.binManaged(whs) && line.pickedByBin.isEmpty) return false;
    final item = await md.item(line.itemCode);
    return line.savedPicks.every((p) =>
        (item?.isBatch ?? false) ? p.batch != null : !(item?.isSerial ?? false) || p.serial != null);
  }

  @override
  Future<PostingResult> savePick(int absEntry, List<PickInput> picks,
      {required String user, PickAttempts? unanswered, Future<void> Function(PickAttempts)? onSend}) async {
    final md = _d.session.master;
    // Read again right here: the save replaces what the lines hold, so it
    // must start from what SAP holds now, not when the list was opened.
    final raw = await _p.raw(absEntry);
    final bases = await _p.bases([raw]);
    final pl = await _p.toModel(raw, bases);
    final rawLines = {for (final l in _list(raw['PickListsLines'])) _int(l['LineNumber']): l};
    final added = {for (final p in picks) p.lineNum: p};
    for (final n in added.keys) {
      if (pl.lines.every((l) => l.lineNum != n)) {
        throw SapException('Line ${n + 1} is no longer on this pick list in SAP. '
            'Open the pick list again. Nothing was saved.');
      }
    }
    // Every line with all it will hold; null = left exactly as SAP has it.
    final held = <int, List<SavedPick>>{};
    final whole = <int, PickInput?>{};
    for (final line in pl.lines) {
      final n = line.lineNum;
      final changes = added.containsKey(n) || (unanswered?.held.containsKey(n) ?? false);
      // A line SAP holds too much of stays as it is: the lowered row of its
      // document can't take all of its batches again.
      final leave = !changes && line.overPicked > 0;
      if (leave || !await _readable(line, pl.warehouseOf(line))) {
        if (changes) throw SapException(_unreadablePicksMessage(line));
        whole[n] = null;
        continue;
      }
      final before = picksBefore(line, unanswered);
      if (changes) held[n] = before;
      whole[n] = withPicks(line, before, added[n]);
    }
    if (_tooMuchPickedMessage(pl, held, whole, added) case final message?) throw SapException(message);
    // Batches picked per base document line: `objType:docEntry` -> line -> parts.
    final baseBatches = <String, Map<int, List<PickPart>>>{};
    // System numbers of the picked serials per item, for the base document too.
    final serialSys = <String, Map<String, int>>{};
    final lines = <Json>[];
    // A scanned batch SAP does not hold for the item is named here, before
    // anything is sent: SAP itself only says "Batch/serial number selected
    // in row 1 does not exist" (480000112).
    final known = <String, Set<String>>{};
    for (final pick in picks) {
      if (pick.pickedQty <= 0 || pick.batchesByBin.values.every((m) => m.isEmpty)) continue;
      final line = pl.lines.firstWhere((l) => l.lineNum == pick.lineNum);
      final whs = pl.warehouseOf(line);
      final key = '${line.itemCode}|$whs';
      if (known.containsKey(key)) continue;
      known[key] = {
        for (final r in await _d.inventory.stockRows(item: line.itemCode, whs: whs)) ?r.batch,
      };
    }
    if (unknownBatchesMessage(pl, picks, known) case final message?) throw SapException(message);
    final sent = <int, List<SavedPick>>{};
    for (final line in pl.lines) {
      final pick = whole[line.lineNum];
      if (pick == null) {
        lines.add(_pickListLineAsHeld(rawLines[line.lineNum]!, binManaged: md.binManaged(pl.warehouseOf(line))));
        continue;
      }
      // Each line is picked in its own warehouse (a list may mix MGS and FGS).
      final whs = pl.warehouseOf(line);
      LocationRef at(String bin) => LocationRef(whs, bin.isEmpty ? null : bin);
      final located = <(LocationRef, _Part)>[];
      if (pick.pickedQty > 0 && pick.serials.isNotEmpty) {
        final serialBins = {
          for (final r in await _d.inventory.stockRows(item: line.itemCode, whs: whs))
            if (r.serial != null) r.serial!: r.binCode,
        };
        for (final s in pick.serials) {
          located.add((at(serialBins[s] ?? pick.binCode), _Part(1, serial: s)));
        }
      } else {
        for (final MapEntry(key: bin, value: qty) in pick.byBin.entries) {
          if (qty <= 0) continue;
          // The batches picked in this bin go as they are; only a new
          // quantity beyond them gets batches from the bin's stock.
          final scanned = pick.batchesByBin[bin] ?? const <String, double>{};
          final parts = <_Part>[];
          var left = qty;
          for (final MapEntry(key: batch, value: q) in scanned.entries) {
            if (left <= 1e-9) break;
            final take = q < left ? q : left;
            parts.add(_Part(take, batch: batch));
            left -= take;
          }
          if (left > 1e-9) parts.addAll(await _d.allocate(line.itemCode, at(bin), left, taken: scanned));
          for (final p in parts) {
            located.add((at(bin), p));
          }
        }
      }
      if (held.containsKey(line.lineNum)) {
        sent[line.lineNum] = [
          for (final (loc, p) in located) (bin: loc.binCode ?? '', quantity: p.qty, batch: p.batch, serial: p.serial),
        ];
      }
      final parts = <PickPart>[
        for (final (loc, p) in located)
          (binAbs: await md.binAbs(loc.warehouseCode, loc.binCode), batch: p.batch, serial: p.serial, qty: p.qty),
      ];
      if (rawLines[pick.lineNum] case final rl?) {
        baseBatches
            .putIfAbsent(_baseKey(rl), () => {})
            .putIfAbsent(_int(rl['OrderRowID']), () => [])
            .addAll(parts.where((p) => p.batch != null || p.serial != null));
      }
      final sys = await _d.sysNumbers(line.itemCode, [for (final p in parts) ?p.serial]);
      if (sys.isNotEmpty) serialSys[line.itemCode] = sys;
      lines.add(pickListLine(pick.lineNum, pick.pickedQty, parts,
          binManaged: md.binManaged(whs), sysNumbers: sys));
    }
    // Lines not picked here (a production order's) must not get lost either.
    for (final MapEntry(key: n, value: rl) in rawLines.entries) {
      if (pl.lines.any((l) => l.lineNum == n)) continue;
      lines.add(_pickListLineAsHeld(rl, binManaged: _list(rl['DocumentLinesBinAllocations']).isNotEmpty));
    }
    await _allocateOnBase(bases, baseBatches, serialSys);
    if (kDebugMode) debugPrint('MWMDBG PATCH PickLists($absEntry) ${jsonEncode({'PickListsLines': lines})}');
    await onSend?.call(PickAttempts(held: {...?unanswered?.held, ...held}, sent: [...?unanswered?.sent, sent]));
    try {
      // Every line is sent, so replacing collections drops no line; without
      // it Service Layer appends to the batches/bins a line already holds
      // and a re-save fails with 1470000341 "Fully allocate item ...".
      await _p.changing(
          () => _d.sl.patch('PickLists($absEntry)', {'PickListsLines': lines}, replaceCollections: true));
    } on SapException {
      if (kDebugMode) debugPrint('SL PickLists($absEntry) lines before save: ${jsonEncode(raw['PickListsLines'])}');
      rethrow;
    }
    return _d.record(SapObject.pickList, absEntry, [for (final p in picks) p.pickedQty], pl.title, user,
        // Lines still open, by what SAP holds now.
        partial: pl.lines.any((l) => (whole[l.lineNum]?.pickedQty ?? l.pickedQty) < l.requiredQty - 1e-9));
  }

  /// SAP accepts a picked batch or serial only when the base document line
  /// (see [_pickSources]) holds it as an allocation; otherwise the pick list
  /// update fails with -4014 "Cannot add row without complete
  /// selection of batch/serial numbers". The old CIT_EWS server therefore
  /// added the picked batches to the base line before updating the pick list
  /// (UpdateDocuments.UpdatePicklist); this does the same. Every line of the
  /// base document is sent (see [baseDocumentLines]) with its batches and
  /// their bins in full, and the collections are replaced, so a re-save
  /// does not append the same batch twice.
  ///
  /// The old server did the same on transfer requests. Sending their bins
  /// through Service Layer has not been tried on a real SAP yet (2026-12-29);
  /// SAP 10.0 does keep them (WTQ19). If it refuses, nothing is saved.
  Future<void> _allocateOnBase(Map<String, Json> bases, Map<String, Map<int, List<PickPart>>> picked,
      Map<String, Map<String, int>> serialSys) async {
    final md = _d.session.master;
    for (final MapEntry(key: key, value: byLine) in picked.entries) {
      final doc = bases[key];
      if (doc == null || byLine.values.every((p) => p.isEmpty)) continue;
      final docLines = await baseDocumentLines(
        _list(doc['DocumentLines']),
        byLine,
        binManaged: md.binManaged,
        sysNumbers: serialSys,
        binStock: (item, whs, lot) async {
          final rows = [
            for (final r in await _d.inventory.stockRows(item: item, whs: whs))
              if (r.batch == lot || r.serial == lot) r,
          ];
          if (md.binManaged(whs)) await md.loadBinCodes(rows.map((r) => r.binCode));
          return [
            for (final r in rows)
              if (md.knownBinAbs(r.binCode) case final abs?) (binAbs: abs, qty: r.quantity),
          ];
        },
      );
      if (docLines == null) continue;
      final [type, entry] = key.split(':');
      final source = _pickSources.keys.firstWhere((o) => '${o.objType}' == type);
      final path = '${_pickSources[source]}($entry)';
      final body = source == SapObject.transferRequest
          ? {'StockTransferLines': transferRequestLines(doc, docLines)}
          : {'DocumentLines': docLines};
      if (kDebugMode) debugPrint('MWMDBG PATCH $path ${jsonEncode(body)}');
      await _d.sl.patch(path, body, replaceCollections: true);
    }
  }
}

class SlDeliveryRepository implements DeliveryRepository {
  SlDeliveryRepository(SlSession s, LocalActivityRepository a, SlInventoryRepository i)
      : _d = _Docs(s, a, i),
        _p = _PickLists(_Docs(s, a, i));
  final _Docs _d;
  final _PickLists _p;

  @override
  Future<List<PickList>> deliverable() async =>
      [for (final p in await _p.open()) if (!p.delivered) p.forDelivery].where((p) => p.pickedTotal > 0).toList()
        ..sort((a, b) => b.progress.compareTo(a.progress));

  @override
  Future<PostingResult> postDelivery(int absEntry, {required String user}) {
    var quantities = const <double>[];
    var customer = '';
    return _p.changing(() => _d.session.posting.post(
          'DeliveryNotes',
          key: 'DeliveryNotes of pick list $absEntry',
          bodies: () async {
            final raw = await _p.raw(absEntry);
            final bases = await _p.bases([raw]);
            customer = (await _p.toModel(raw, bases)).customer.name;
            final Map<String, List<Json>> byCard;
            (byCard, quantities) = _picked(raw, bases);
            // One delivery per customer; a pick list normally holds one.
            return [
              for (final MapEntry(key: card, value: lines) in byCard.entries)
                {
                  ..._d.dates,
                  'CardCode': card,
                  'Comments': _comments(['MWM', 'Pick list $absEntry']),
                  'DocumentLines': lines,
                },
            ];
          },
          saved: (docNum) => _d.record(SapObject.delivery, docNum, quantities, customer, user),
        ));
  }

  /// What is picked on pick list [raw]: the delivery lines per customer, and
  /// the quantity of every line. Transfer requests have no delivery.
  static (Map<String, List<Json>>, List<double>) _picked(Json raw, Map<String, Json> bases) {
    final byCard = <String, List<Json>>{};
    final quantities = <double>[];
    for (final l in _list(raw['PickListsLines'])) {
      final picked = _num(l['PickedQuantity']);
      final bl = _PickLists.baseLine(l, bases);
      if (picked <= 0 || bl == null || _pickSource(l) == SapObject.transferRequest) continue;
      final base = bases[_baseKey(l)]!;
      quantities.add(picked);
      byCard.putIfAbsent('${base['CardCode']}', () => []).add({
        'BaseType': _int(l['BaseObjectType']),
        'BaseEntry': _int(l['OrderEntry']),
        'BaseLine': _int(l['OrderRowID']),
        'Quantity': picked,
        if (_list(l['BatchNumbers']).isNotEmpty)
          'BatchNumbers': [
            for (final b in _list(l['BatchNumbers'])) {'BatchNumber': b['BatchNumber'], 'Quantity': b['Quantity']},
          ],
        if (_list(l['SerialNumbers']).isNotEmpty)
          'SerialNumbers': [
            for (final s in _list(l['SerialNumbers']))
              {
                'SystemSerialNumber': ?s['SystemSerialNumber'],
                'InternalSerialNumber': s['InternalSerialNumber'],
                'Quantity': 1,
              },
          ],
        if (_list(l['DocumentLinesBinAllocations']).isNotEmpty)
          'DocumentLinesBinAllocations': [
            for (final a in _list(l['DocumentLinesBinAllocations']))
              {
                'BinAbsEntry': a['BinAbsEntry'],
                'Quantity': a['Quantity'],
                'SerialAndBatchNumbersBaseLine': a['SerialAndBatchNumbersBaseLine'] ?? -1,
              },
          ],
      });
    }
    if (byCard.isEmpty) throw const SapException('Nothing has been picked on this pick list yet.');
    return (byCard, quantities);
  }
}

/// Stock transfers of what was picked for transfer requests, as the old
/// CIT_EWS made them (UpdateDocuments.AddStockTransferForPicklist): one for the
/// pick list, each line based on its request row, taken from the picked bins.
class SlPickedTransferRepository implements PickedTransferRepository {
  SlPickedTransferRepository(SlSession s, LocalActivityRepository a, SlInventoryRepository i)
      : _d = _Docs(s, a, i),
        _p = _PickLists(_Docs(s, a, i));
  final _Docs _d;
  final _PickLists _p;

  @override
  Future<List<PickList>> transferable() async =>
      [for (final p in await _p.open()) p.forTransfer].where((p) => p.toTransferTotal > 0).toList()
        ..sort((a, b) => a.absEntry.compareTo(b.absEntry));

  @override
  Future<PostingResult> postTransfer(int absEntry, List<PickedTransferInput> rows,
      {required String user, Future<void> Function(Map<int, double> open)? onSend}) async {
    // The requests' type (OWTQ.U_stType) and, per line, its destination
    // warehouse (WTQ1.U_dWhsCode, read only when the company has it).
    final hasType = await _d.session.hasUserField('OWTQ', 'stType');
    // Read again: the pick list or its requests may have changed since they
    // were opened here.
    final raw = await _p.raw(absEntry);
    final rawLines = {
      for (final l in _list(raw['PickListsLines']))
        if (_pickSource(l) == SapObject.transferRequest) _int(l['LineNumber']): l,
    };
    final own = {...raw, 'PickListsLines': [...rawLines.values]};
    final bases = await _p.bases([own], withType: hasType);
    final pl = (await _p.toModel(own, bases)).forTransfer;
    final lines = {for (final l in pl.lines) l.lineNum: l};
    _stillOpen('Pick list $absEntry', [for (final r in rows) (r.lineNum, r.quantity)],
        {for (final l in pl.lines) l.lineNum: (l.itemCode, l.toTransfer)});
    if (notPickedMessage(pl, rows) case final message?) throw SapException(message);

    final byLine = <int, List<PickedTransferInput>>{};
    for (final r in rows) {
      byLine.putIfAbsent(r.lineNum, () => []).add(r);
    }
    final requests = {for (final n in byLine.keys) _baseKey(rawLines[n]!): bases[_baseKey(rawLines[n]!)]!}.values;
    final nums = [for (final r in requests) _int(r['DocNum'])].join(', ');
    final types = {for (final r in requests) hasType ? '${r['U_stType'] ?? ''}'.trim() : ''};
    final targets = {for (final n in byLine.keys) lines[n]!.request!.toWarehouse};
    final gitType = gitRequestTypeFor(types.first);
    if (types.length > 1 || (gitType != null && targets.length > 1)) {
      throw SapException('The requests $nums are of different transfer types or go to different transit warehouses, so '
          'their items cannot go on one stock transfer. Transfer the items of one request first, then the others. '
          'Nothing was saved.');
    }

    // One document line per pick list line, with every scan's batch and bins.
    final docLines = <Json>[];
    for (final MapEntry(key: n, value: scans) in byLine.entries) {
      final line = lines[n]!;
      final from = LocationRef(pl.warehouseOf(line)), to = LocationRef(line.request!.toWarehouse);
      docLines.add({
        'ItemCode': line.itemCode,
        'Quantity': scans.fold<double>(0, (s, r) => s + r.quantity),
        'FromWarehouseCode': from.warehouseCode,
        'WarehouseCode': to.warehouseCode,
        'BaseType': 'InventoryTransferRequest',
        'BaseEntry': _int(rawLines[n]!['OrderEntry']),
        'BaseLine': _int(rawLines[n]!['OrderRowID']),
        ...await _d.details([
          for (final r in scans)
            _Part(r.quantity,
                batch: r.batch,
                serial: r.serial,
                from: LocationRef(from.warehouseCode, r.fromBin.isEmpty ? null : r.fromBin),
                to: LocationRef(to.warehouseCode, r.toBin)),
        ], itemCode: line.itemCode, from: from, to: to, transfer: true),
      });
    }
    final transfer = {
      ..._d.dates,
      'FromWarehouse': docLines.first['FromWarehouseCode'],
      'ToWarehouse': docLines.first['WarehouseCode'],
      'Comments': _comments(['MWM', 'Pick list $absEntry', 'Request $nums']),
      ...await _d.requestTransferType(types.first),
      'StockTransferLines': docLines,
    };
    final git = gitType == null
        ? null
        : gitRequestBody(
            type: gitType,
            gitWarehouse: targets.first,
            transferLines: docLines,
            destinations: {
              for (final (i, n) in byLine.keys.indexed)
                i: '${_PickLists.baseLine(rawLines[n]!, bases)?['U_dWhsCode'] ?? ''}'.trim(),
            },
            comments: _comments(['MWM', 'GIT', 'Request $nums']),
            dates: _d.dates,
            withType: hasType,
          );
    final bins = {for (final r in rows) r.toBin ?? lines[r.lineNum]!.request!.toWarehouse};
    final summary = 'OPKL $absEntry · OWTQ $nums · ${pl.warehouseLabel} → ${bins.join(', ')}';
    final quantities = [for (final l in docLines) _num(l['Quantity'])];
    await onSend?.call({for (final n in byLine.keys) n: lines[n]!.request!.openQty});
    return _p.changing(() async {
      if (git == null) {
        final res = await _d.sl.post('StockTransfers', transfer);
        return _d.record(SapObject.stockTransfer, _int(res['DocNum']), quantities, summary, user);
      }
      // Both documents in one changeset, like the old CIT_EWS transaction: a
      // transfer into the GIT warehouse without its onward request (or the
      // other way round) is never left behind.
      final [st, rfst] = await _d.sl.postAll([('StockTransfers', transfer), ('InventoryTransferRequests', git)]);
      await _d.record(
          SapObject.transferRequest,
          _int(rfst['DocNum']),
          [for (final l in _list(git['StockTransferLines'])) _num(l['Quantity'])],
          '${targets.first} → ${git['ToWarehouse']} · GIT',
          user);
      return _d.record(
          SapObject.stockTransfer, _int(st['DocNum']), quantities, '$summary · GIT OWTQ ${_int(rfst['DocNum'])}', user);
    });
  }
}

/// The message for [rows] that take more from a bin, or of a batch or serial
/// there, than SAP holds as picked on [pl]; null when none does.
@visibleForTesting
String? notPickedMessage(PickList pl, List<PickedTransferInput> rows) {
  final taken = <(int, String, String?, String?), double>{};
  for (final r in rows) {
    final key = (r.lineNum, r.fromBin, r.batch, r.serial);
    taken[key] = (taken[key] ?? 0) + r.quantity;
  }
  final wrong = <String>[];
  for (final MapEntry(key: (n, bin, batch, serial), value: qty) in taken.entries) {
    final line = pl.lines.firstWhere((l) => l.lineNum == n);
    final picked = line.savedPicks
        .where((p) => p.bin == bin && p.batch == batch && p.serial == serial)
        .fold<double>(0, (s, p) => s + p.quantity);
    if (qty <= picked + 1e-6) continue;
    wrong.add('• ${[line.itemCode, ?batch, ?serial].join(' · ')}\n   Bin $bin · Picked ${_qty(picked)} · Scanned ${_qty(qty)}');
  }
  if (wrong.isEmpty) return null;
  return 'More was scanned than is picked on pick list ${pl.absEntry} in SAP by now:\n\n${wrong.join('\n')}\n\n'
      'Go back and open the pick list again. Nothing was saved.';
}

// ---------------------------------------------------------------------------
// Inventory transfer requests (OWTQ)
// ---------------------------------------------------------------------------

class SlTransferRequestRepository implements TransferRequestRepository {
  SlTransferRequestRepository(SlSession s, LocalActivityRepository a, SlInventoryRepository i) : _d = _Docs(s, a, i);
  final _Docs _d;

  static const _select = 'DocEntry,DocNum,FromWarehouse,ToWarehouse,DocDate,DueDate,Comments,StockTransferLines';

  @override
  Future<List<TransferRequest>> requests() async {
    final rows = await _d.sl.getAll('InventoryTransferRequests', query: {
      r'$select': _select,
      r'$filter': "DocumentStatus eq 'bost_Open' or DocDate ge '${_since(30)}'",
      r'$orderby': 'DocEntry desc',
    });
    final mine = await _createdHere();
    final md = _d.session.master;
    await md.loadItems([for (final r in rows) ..._lineItems(r['StockTransferLines'])]);
    return [for (final r in rows) _model(r, md, mine)];
  }

  Future<Set<int>> _createdHere() async => {
        for (final a in await _d.activity.deviceLog(limit: 200))
          if (a.object == SapObject.transferRequest) a.docNum,
      };

  TransferRequest _model(Json j, SlMasterData md, Set<int> createdHere) => TransferRequest(
        docEntry: _int(j['DocEntry']),
        docNum: _int(j['DocNum']),
        fromWarehouse: '${j['FromWarehouse'] ?? ''}',
        toWarehouse: '${j['ToWarehouse'] ?? ''}',
        docDate: parseSapDate(j['DocDate']) ?? DateTime.now(),
        dueDate: parseSapDate(j['DueDate']) ?? parseSapDate(j['DocDate']) ?? DateTime.now(),
        requester: '',
        remarks: '${j['Comments'] ?? ''}',
        createdOnDevice: createdHere.contains(_int(j['DocNum'])),
        lines: [
          for (final l in _list(j['StockTransferLines']))
            if (md.knownItem('${l['ItemCode']}') != null)
              TransferRequestLine(
                lineNum: _int(l['LineNum']),
                itemCode: '${l['ItemCode']}',
                quantity: _num(l['Quantity']),
                transferredQty: _num(l['Quantity']) - _num(l['RemainingOpenQuantity']),
              ),
        ],
      );

  @override
  Future<PostingResult> create(TxDraft draft, {required String user}) {
    final from = draft.lines.firstOrNull?.from ?? draft.from!;
    final to = draft.lines.firstOrNull?.to ?? draft.to!;
    final body = {
      ..._d.dates,
      'FromWarehouse': from.warehouseCode,
      'ToWarehouse': to.warehouseCode,
      'DueDate': ?(draft.dueDate == null ? null : sapDate(draft.dueDate!)),
      'Comments': _comments(['MWM', draft.remarks]),
      'StockTransferLines': [
        // One line per scanned row, as the old backend posted them.
        for (final l in draft.lines)
          {
            'ItemCode': l.item.code,
            'Quantity': l.quantity,
            'FromWarehouseCode': from.warehouseCode,
            'WarehouseCode': to.warehouseCode,
          },
      ],
    };
    return _d.session.posting.post(
      'InventoryTransferRequests',
      rows: draft.lines,
      bodies: () async => [body],
      saved: (docNum) => _d.record(SapObject.transferRequest, docNum, [for (final l in draft.lines) l.quantity],
          '${from.warehouseCode} → ${to.warehouseCode}', user),
    );
  }
}

// ---------------------------------------------------------------------------
// Inventory counting (OINC): the counts are saved, the document stays open.
// Posting the differences and closing it is done in SAP.
// ---------------------------------------------------------------------------

class SlCountingRepository implements CountingRepository {
  SlCountingRepository(SlSession s, LocalActivityRepository a, SlInventoryRepository i) : _d = _Docs(s, a, i);
  final _Docs _d;

  @override
  Future<List<InventoryCounting>> countings() async {
    final heads = await _d.sl.getAll('InventoryCountings', query: {
      r'$filter': "DocumentStatus eq 'cdsOpen' or CountDate ge '${_since(30)}'",
      r'$orderby': 'DocumentEntry desc',
    });
    // The list reply holds no lines (log of 2026-12-23: 873 B, the same
    // document read by its key 9.7 KB), so each card showed 0/0 bins. The
    // documents are read by key, a few per round trip.
    const perBatch = 20;
    final paths = [for (final h in heads) ('InventoryCountings(${_int(h['DocumentEntry'])})', null)];
    final rows = <Json>[
      for (var i = 0; i < paths.length; i += perBatch)
        for (final text in await _d.sl.batchGet(paths.skip(i).take(perBatch).toList())) jsonDecode(text) as Json,
    ];
    final md = _d.session.master;
    await _loadLines(rows);
    return [for (final r in rows) _model(r, md)]
      ..sort((a, b) {
        final byStatus = a.completed == b.completed ? 0 : (a.completed ? 1 : -1);
        return byStatus != 0 ? byStatus : b.docNum.compareTo(a.docNum);
      });
  }

  @override
  Future<InventoryCounting> counting(int docEntry) async {
    final raw = await _d.sl.get('InventoryCountings($docEntry)');
    await _loadLines([raw]);
    return _model(raw, _d.session.master);
  }

  /// Reads the items and bins the lines of [docs] use.
  Future<void> _loadLines(List<Json> docs) async {
    final md = _d.session.master;
    await md.loadItems([for (final d in docs) ..._lineItems(d['InventoryCountingLines'])]);
    await md.loadBins([
      for (final d in docs)
        for (final l in _list(d['InventoryCountingLines']))
          if (_int(l['BinEntry']) > 0) _int(l['BinEntry']),
    ]);
  }

  static Map<String, double> _countedBatches(Json line) {
    final out = <String, double>{};
    for (final b in _list(line['InventoryCountingBatchNumbers'])) {
      if (b['BatchNumber'] case final String no) out[no] = (out[no] ?? 0) + _num(b['Quantity']);
    }
    return out..removeWhere((_, q) => q <= 0);
  }

  static List<String> _countedSerials(Json line) => [
        for (final s in _list(line['InventoryCountingSerialNumbers'])) ?s['InternalSerialNumber'] as String?,
      ];

  InventoryCounting _model(Json j, SlMasterData md) {
    final lines = <CountLine>[];
    String? warehouse;
    for (final l in _list(j['InventoryCountingLines'])) {
      if (md.knownItem('${l['ItemCode']}') == null) continue;
      final whs = '${l['WarehouseCode']}';
      warehouse ??= whs;
      final binEntry = _int(l['BinEntry']);
      final bin = binEntry > 0 ? md.binCode(binEntry) ?? whs : whs;
      final counted = l['Counted'] == 'tYES';
      final expected = _num(l['InWarehouseQuantity']);
      lines.add(CountLine(
        lineNum: _int(l['LineNumber']),
        itemCode: '${l['ItemCode']}',
        binCode: bin,
        expectedQty: expected,
        countedQty: counted ? _num(l['CountedQuantity']) : null,
        batches: _countedBatches(l),
        serials: _countedSerials(l),
        unexpected: counted && expected == 0,
      ));
    }
    final docNum = _int(j['DocumentNumber']);
    final remarks = '${j['Remarks'] ?? ''}'.trim();
    return InventoryCounting(
      docEntry: _int(j['DocumentEntry']),
      docNum: docNum,
      warehouseCode: warehouse ?? '',
      title: remarks.isEmpty ? 'Inventory counting $docNum' : remarks,
      countDate: parseSapDate(j['CountDate']) ?? DateTime.now(),
      lines: lines,
      completed: j['DocumentStatus'] == 'cdsClosed',
    );
  }

  /// Whether SAP's line [l] holds the batches and serials of [c].
  static bool _sameDetails(CountInput c, Json l, {double tolerance = 1e-6}) {
    final batches = _countedBatches(l);
    return batches.length == c.batches.length &&
        c.batches.entries.every((b) => ((batches[b.key] ?? double.infinity) - b.value).abs() <= tolerance) &&
        setEquals(c.serials.toSet(), _countedSerials(l).toSet());
  }

  /// The batches and serials of [c] for line [lineNum]. Each entry names its
  /// line in `BaseLineNumber`, as on pick lists: sent without it, SAP
  /// answered 204 but the count came back without them (log of 2026-12-23).
  static Json _details(CountInput c, int lineNum, {bool always = false}) => {
        if (always || c.batches.isNotEmpty)
          'InventoryCountingBatchNumbers': [
            for (final b in c.batches.entries)
              {
                'BatchNumber': b.key,
                'Quantity': b.value,
                'ExpiryDate': ?(c.expiry[b.key] == null ? null : sapDate(c.expiry[b.key]!)),
                'BaseLineNumber': lineNum,
              },
          ],
        if (always || c.serials.isNotEmpty)
          'InventoryCountingSerialNumbers': [
            for (final s in c.serials) {'InternalSerialNumber': s, 'Quantity': 1, 'BaseLineNumber': lineNum},
          ],
      };

  Future<(Json, Map<int, Json>)> _storedLines(int docEntry) async {
    final raw = await _d.sl.get('InventoryCountings($docEntry)');
    return (raw, {for (final l in _list(raw['InventoryCountingLines'])) _int(l['LineNumber']): l});
  }

  @override
  Future<void> saveBinCount(int docEntry, String binCode, List<CountInput> counts, {bool retry = false}) async {
    final (raw, stored) = await _storedLines(docEntry);
    final md = _d.session.master;
    if (!retry) {
      await _loadLines([raw]);
      if (_model(raw, md).isLocked(binCode)) throw const BinCountedException();
    }
    // With only items the document does not list, the bin tells the warehouse.
    final whs = '${counts.map((c) => stored[c.lineNum]).nonNulls.firstOrNull?['WarehouseCode'] ?? //
        md.warehouses[binCode]?.code ?? (await md.bin(binCode))?.bin.warehouseCode ?? ''}';
    final abs = await md.binAbs(whs, binCode);

    Json count(CountInput c) => {'CountedQuantity': c.quantity ?? 0, 'Counted': c.quantity == null ? 'tNO' : 'tYES'};
    final known = {for (final c in counts) ?c.lineNum: c};

    /// The line of [lines] for an item the document did not list.
    int? lineFor(CountInput c, Map<int, Json> lines) => lines.entries
        .where((e) =>
            !known.containsKey(e.key) &&
            e.value['ItemCode'] == c.itemCode &&
            e.value['WarehouseCode'] == whs &&
            _int(e.value['BinEntry']) == (abs ?? 0))
        .firstOrNull
        ?.key;

    // A save that failed half-way may have added the line already: use it,
    // so that saving again does not add a second one.
    final fresh = <CountInput>[];
    for (final c in counts.where((c) => c.lineNum == null)) {
      final n = lineFor(c, stored);
      n == null ? fresh.add(c) : known[n] = c;
    }
    final added = [
      for (final c in fresh) {'ItemCode': c.itemCode, 'WarehouseCode': whs, 'BinEntry': ?abs, ...count(c)},
    ];

    // A line whose batches or serials SAP already holds is counted again with
    // others: a plain PATCH would add the new ones to the old. Only then the
    // collections are replaced, which needs every line of the document.
    final recount = known.entries.any((e) {
      final l = stored[e.key];
      return l != null &&
          (_countedBatches(l).isNotEmpty || _countedSerials(l).isNotEmpty) &&
          !_sameDetails(e.value, l);
    });
    // The other lines go as they are.
    Json kept(Json l) => {
          'LineNumber': l['LineNumber'],
          if (l['Counted'] == 'tYES') ...{'CountedQuantity': l['CountedQuantity'], 'Counted': 'tYES'},
          for (final key in ['InventoryCountingBatchNumbers', 'InventoryCountingSerialNumbers'])
            key: [
              for (final d in _list(l[key]))
                {'BaseLineNumber': l['LineNumber'], for (final e in d.entries) e.key: ?e.value},
            ],
        };
    await _d.sl.patch(
      'InventoryCountings($docEntry)',
      {
        'InventoryCountingLines': [
          if (recount)
            for (final MapEntry(key: n, value: l) in stored.entries)
              if (known[n] case final c?)
                {'LineNumber': n, ...count(c), ..._details(c, n, always: true)}
              else
                kept(l)
          else
            for (final MapEntry(key: n, value: c) in known.entries)
              {
                'LineNumber': n,
                ...count(c),
                if (stored[n] == null || !_sameDetails(c, stored[n]!)) ..._details(c, n),
              },
          ...added,
        ],
      },
      replaceCollections: recount,
    );

    // SAP numbers a new line itself, so its batches and serials, which name
    // that number, follow once it is known.
    var (_, after) = await _storedLines(docEntry);
    final unplaced = <CountInput>[];
    final toComplete = <int, CountInput>{};
    for (final c in fresh) {
      final n = lineFor(c, after);
      if (n == null) {
        unplaced.add(c);
        continue;
      }
      known[n] = c;
      if (c.batches.isNotEmpty || c.serials.isNotEmpty) toComplete[n] = c;
    }
    if (toComplete.isNotEmpty) {
      await _d.sl.patch('InventoryCountings($docEntry)', {
        'InventoryCountingLines': [
          for (final MapEntry(key: n, value: c) in toComplete.entries) {'LineNumber': n, ...count(c), ..._details(c, n)},
        ],
      });
      (_, after) = await _storedLines(docEntry);
    }

    // SAP may answer 204 and still drop batches or serials, so every save is
    // read back. The tolerance allows for SAP rounding quantities.
    const tolerance = 0.01;
    bool near(Object? a, double b) => (_num(a) - b).abs() <= tolerance;
    bool asSent(int n, CountInput c) {
      final now = after[n];
      if (now == null || (now['Counted'] == 'tYES') != (c.quantity != null)) return false;
      return near(now['CountedQuantity'], c.quantity ?? 0) && _sameDetails(c, now, tolerance: tolerance);
    }

    // Replacing the collections sent the other lines too.
    bool asBefore(int n, Json was) {
      final now = after[n];
      return now != null &&
          near(now['CountedQuantity'], _num(was['CountedQuantity'])) &&
          mapEquals(_countedBatches(now), _countedBatches(was)) &&
          setEquals(_countedSerials(now).toSet(), _countedSerials(was).toSet());
    }

    final wrong = {
      for (final e in known.entries) if (!asSent(e.key, e.value)) e.value.itemCode,
      for (final c in unplaced) c.itemCode,
      if (recount)
        for (final e in stored.entries)
          if (!known.containsKey(e.key) && !asBefore(e.key, e.value)) '${e.value['ItemCode']}',
    };
    if (wrong.isNotEmpty) {
      throw SapException('SAP did not store the new count of ${wrong.join(', ')} as sent (quantity, batches or serials). '
          'Check inventory counting ${_int(raw['DocumentNumber'])} in SAP before posting it.');
    }
  }
}

// ---------------------------------------------------------------------------
// Dashboard counters: one $batch of $count requests instead of six lists
// ---------------------------------------------------------------------------

/// Counts with the same rules as the list screens, read from document
/// status. Pick lists carry no priority in SAP, so there are no
/// high-priority picks (as in the list).
class SlDashboardRepository implements DashboardRepository {
  SlDashboardRepository(this._session, this._inventory);
  final SlSession _session;
  final SlInventoryRepository _inventory;

  @override
  Future<DashboardStats> summary() async {
    final today = sapDate(DateTime.now());
    (String, Map<String, String>) count(String entity, String filter) => ('$entity/\$count', {r'$filter': filter});
    // A count of documents the user may not read (SAP authorizations) is 0.
    final replies = await _session.client.batchGetAllowed([
      count('PurchaseOrders', "DocumentStatus eq 'bost_Open'"),
      count('PurchaseOrders', "DocumentStatus eq 'bost_Open' and DocDueDate le '$today'"),
      count('PickLists', "Status eq 'ps_Released' or Status eq 'ps_PartiallyPicked'"),
      count('PickLists', "Status eq 'ps_Picked' or Status eq 'ps_PartiallyPicked' or Status eq 'ps_PartiallyDelivered'"),
      count('InventoryCountings', "DocumentStatus eq 'cdsOpen'"),
    ]);
    final [orders, due, picks, deliverable, countings] = [for (final r in replies) int.tryParse(r ?? '') ?? 0];
    int lowStock;
    try {
      lowStock = await _inventory.lowStockCount();
    } on SapException catch (e) {
      if (!e.notPermitted) rethrow;
      lowStock = 0;
    }
    return DashboardStats(
      openOrders: orders,
      ordersDueToday: due,
      openPickLists: picks,
      highPriorityPicks: 0,
      deliverable: deliverable,
      openCounts: countings,
      lowStockCount: lowStock,
    );
  }
}

// ---------------------------------------------------------------------------
// Free-entry Goods Receipt (OIGN), Goods Issue (OIGE), Stock Transfer (OWTR)
// ---------------------------------------------------------------------------

class SlTransactionRepository implements TransactionRepository {
  SlTransactionRepository(
    SlSession s,
    LocalActivityRepository a,
    SlInventoryRepository i, {
    Future<String> Function() deviceName = androidDeviceName,
  }) : _d = _Docs(s, a, i, deviceName: deviceName);
  final _Docs _d;

  @override
  Future<PostingResult> post(TxDraft draft, {required String user}) {
    final from = draft.lines.firstOrNull?.from ?? draft.from;
    final to = draft.lines.firstOrNull?.to ?? draft.to;
    final summary = switch (draft.kind) {
      TxKind.goodsReceipt => draft.reference.isNotEmpty ? draft.reference : '→ ${to!.label}',
      TxKind.goodsIssue => draft.reason ?? from!.label,
      _ => '${from!.label} → ${to!.label}',
    };
    return _d.session.posting.post(
      switch (draft.kind) {
        TxKind.goodsReceipt => 'InventoryGenEntries',
        TxKind.goodsIssue => 'InventoryGenExits',
        TxKind.stockTransfer => 'StockTransfers',
        TxKind.transferRequest => throw UnsupportedError('Transfer requests are created via TransferRequestRepository'),
      },
      rows: draft.lines,
      bodies: () async => [await _body(draft)],
      saved: (docNum) =>
          _d.record(draft.kind.sapObject, docNum, [for (final l in draft.lines) l.quantity], summary, user),
    );
  }

  Future<Json> _body(TxDraft draft) async {
    final docLines = <Json>[];
    for (final l in draft.lines) {
      final from = l.from ?? draft.from;
      final to = l.to ?? draft.to;
      final parts = [_Part(l.quantity, batch: l.batch, serial: l.serial, expiry: l.expiry)];
      // As the legacy backend did: with perpetual inventory a receipt line
      // is priced at the item cost of its warehouse (OITW.AvgPrice), not
      // left to SAP's price list. A cost of zero is refused at the scan.
      final cost = draft.kind == TxKind.goodsReceipt ? await _d.inventory.warehouseCost(l.item.code, to!.warehouseCode) : null;
      docLines.add(switch (draft.kind) {
        TxKind.goodsReceipt => {
            'ItemCode': l.item.code,
            'Quantity': l.quantity,
            'WarehouseCode': to!.warehouseCode,
            if (cost != null && cost > 0) 'Price': cost,
            ...await _d.details(parts, itemCode: l.item.code, to: to),
          },
        TxKind.goodsIssue => {
            'ItemCode': l.item.code,
            'Quantity': l.quantity,
            'WarehouseCode': from!.warehouseCode,
            ...await _d.details(parts, itemCode: l.item.code, from: from),
          },
        TxKind.stockTransfer => {
            'ItemCode': l.item.code,
            'Quantity': l.quantity,
            'FromWarehouseCode': from!.warehouseCode,
            'WarehouseCode': to!.warehouseCode,
            ...await _d.details(parts, itemCode: l.item.code, from: from, to: to, transfer: true),
          },
        TxKind.transferRequest => throw UnsupportedError('Transfer requests are created via TransferRequestRepository'),
      });
    }
    final firstFrom = draft.lines.firstOrNull?.from ?? draft.from;
    final firstTo = draft.lines.firstOrNull?.to ?? draft.to;
    final comments = _comments(['MWM', draft.reference, draft.reason, draft.remarks]);
    return switch (draft.kind) {
      TxKind.goodsReceipt => {
          ..._d.dates,
          'Comments': comments,
          ...await _d.goodsFields('OIGN'),
          'DocumentLines': docLines,
        },
      TxKind.goodsIssue => {
          ..._d.dates,
          'Comments': comments,
          ...await _d.goodsFields('OIGE'),
          'DocumentLines': docLines,
        },
      TxKind.stockTransfer => {
          ..._d.dates,
          'FromWarehouse': firstFrom!.warehouseCode,
          'ToWarehouse': firstTo!.warehouseCode,
          'Comments': comments,
          ...await _d.binTransferType(),
          'StockTransferLines': docLines,
        },
      TxKind.transferRequest => throw UnsupportedError('Transfer requests are created via TransferRequestRepository'),
    };
  }
}

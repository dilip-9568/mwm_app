import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/repositories/providers.dart';
import '../scanner/barcode_parser.dart';
import 'mock_store.dart';
import 'seed_data.dart';

/// Kind of demo barcode, used for the icon in the demo scan picker.
enum DemoKind { item, gs1, serial, pallet, bin, warehouse, invalid }

@immutable
class DemoBarcode {
  const DemoBarcode(this.code, this.kind, this.label);

  /// Raw scanner payload (may contain AIM identifiers and GS separators).
  final String code;
  final DemoKind kind;
  final String label;
}

/// Builds realistic sample barcodes from the demo dataset so the
/// simulated Scan button always produces codes that resolve correctly.
class DemoBarcodes {
  DemoBarcodes(this._store);

  final MockStore _store;

  static const gs = BarcodeParser.gs;

  /// Items from a live SAP company are not in the demo dataset: their demo
  /// barcode is then the plain item code, which resolves against SAP.
  DemoBarcode item(String itemCode) {
    final i = _store.items[itemCode];
    if (i == null) return DemoBarcode(itemCode, DemoKind.item, itemCode);
    return DemoBarcode(i.gtin, DemoKind.item, '${i.code} · ${i.description}');
  }

  /// GS1-128 with AIM identifier `]C1`. Variable-length fields are
  /// terminated with GS where another field follows.
  DemoBarcode gs1(String itemCode, {String? batch, String? serial, DateTime? expiry, int? count}) {
    final i = _store.items[itemCode];
    if (i == null) return item(itemCode);
    final b = StringBuffer(']C1')..write('01${i.gtin.padLeft(14, '0')}');
    if (expiry != null) {
      b.write('17${(expiry.year % 100).toString().padLeft(2, '0')}'
          '${expiry.month.toString().padLeft(2, '0')}${expiry.day.toString().padLeft(2, '0')}');
    }
    final variable = <String>[
      if (count != null) '30$count',
      if (batch != null) '10$batch',
      if (serial != null) '21$serial',
    ];
    b.write(variable.join(gs));
    final what = [?batch, ?serial, if (count != null) '×$count'].join(' · ');
    return DemoBarcode(b.toString(), serial != null ? DemoKind.serial : DemoKind.gs1, '${i.code} · $what');
  }

  /// Legacy label: item identifier (AI 240) + container (AI 91), batch
  /// and net quantity with one decimal (AI 3101), e.g. `41UGB5000M-0132` + `L`.
  DemoBarcode gs1Ident(String ident, {String? container, String? batch, double? qty}) {
    final parts = <String>[
      '240$ident',
      if (container != null) '91$container',
      if (batch != null) '10$batch',
    ];
    final b = StringBuffer(']C1');
    if (qty != null) b.write('3101${(qty * 10).round().toString().padLeft(6, '0')}');
    b.write(parts.join(gs));
    final code = container == null ? ident : '$ident-$container';
    final what = [?batch, if (qty != null) '${qty.toStringAsFixed(1)} kg'].join(' · ');
    return DemoBarcode(b.toString(), DemoKind.gs1, '(240)$ident${container == null ? '' : '(91)$container'} → $code · $what');
  }

  DemoBarcode serial(String serial) {
    final r = _store.recordForSerial(serial);
    return DemoBarcode(serial, DemoKind.serial, r == null ? serial : '${r.itemCode} · $serial');
  }

  DemoBarcode pallet(int ref) {
    final sscc = demoSscc(ref);
    final p = _store.pallets[sscc];
    return DemoBarcode(']C100$sscc', DemoKind.pallet, p == null ? 'SSCC $sscc' : 'NVE · ${p.origin}');
  }

  DemoBarcode bin(String code) => DemoBarcode(code, DemoKind.bin, code);

  DemoBarcode warehouse(String code) =>
      DemoBarcode(code, DemoKind.warehouse, '$code · ${_store.warehouses[code]?.name ?? ''}');

  /// Serial numbers of [itemCode] currently stored in [bin].
  List<String> serialsAt(String itemCode, String bin) => [
        for (final r in _store.stockFor(itemCode))
          if (r.binCode == bin && r.serial != null) r.serial!,
      ];

  DemoBarcode get invalid => const DemoBarcode('XJ-4040-UNKNOWN', DemoKind.invalid, 'Unknown code');

  /// Mixed set covering every supported barcode scenario.
  List<DemoBarcode> get showcase => [
        item('FAS-1001'),
        gs1('BRG-2001', batch: 'B2410-017', count: 12),
        gs1('LUB-8001', batch: 'L2408-221', expiry: _store.today.add(const Duration(days: 200))),
        gs1('HYD-3010', serial: 'SN-HYD3010-0007'),
        gs1Ident('41UGB5000M-0132', container: 'L', batch: '150923-01', qty: 2.5),
        gs1Ident('PKG-6002', container: 'R', batch: 'F2409-03', qty: 2),
        pallet(1),
        bin('01-A-01-02'),
        warehouse('02'),
        serial('SN-ELE4005-0012'),
        invalid,
      ];
}

final demoBarcodesProvider = Provider<DemoBarcodes>((ref) => DemoBarcodes(ref.watch(mockStoreProvider)));

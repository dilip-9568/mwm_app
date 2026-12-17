import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/stock.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:mwm_app/shared/transaction/tx_session_controller.dart';

const _batchItem =
    Item(code: '42P0031-0100', description: 'Ink', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch);
const _plainItem = Item(code: 'P', description: 'Plain', group: '', uom: 'Kg', gtin: '');

/// A pallet (TP code) of two boxes, as rows of the NVE table.
const _pallet = '00440428712002027829';
const _rows = [
  PalletLine(itemCode: '42P0031-0100', quantity: 5, box: '00140428710338983993', batch: '36231645'),
  PalletLine(itemCode: 'P', quantity: 2, box: '00140428710338984006', batch: '36231645'),
];

/// "MGS…" are bins of MGS; [_pallet] is a known NVE; "00UNKNOWNITEM…" is
/// an NVE whose item SAP lacks.
class _Scans implements InventoryRepository {
  final noCost = <String>{};

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    final parsed = ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.sscc, symbology: '');
    if (raw.startsWith('MGS')) {
      return ScanResolution(
        parsed: parsed,
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: 'MGS', zone: ''),
      );
    }
    final rows = raw == _pallet ? _rows : const [PalletLine(itemCode: 'GONE', quantity: 1)];
    final items = {'42P0031-0100': _batchItem, 'P': _plainItem};
    return ScanResolution(
      parsed: parsed,
      target: ScanTarget.pallet,
      pallet: Pallet(sscc: raw, lines: rows),
      contents: [for (final r in rows) ScanResolution.palletLine(parsed: parsed, item: items[r.itemCode], palletLine: r)],
    );
  }

  @override
  Future<List<Warehouse>> warehouses() async => const [Warehouse(code: 'MGS', name: 'MGS', city: '', country: '')];

  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async =>
      noCost.contains(itemCode) ? 0 : 12.5;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ProviderContainer container;
  late _Scans repo;
  const kind = TxKind.goodsReceipt;

  setUp(() {
    repo = _Scans();
    container = ProviderContainer(overrides: [
      inventoryRepositoryProvider.overrideWithValue(repo),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
  });
  tearDown(() => container.dispose());

  TxSessionController session() {
    container.listen(txSessionProvider(kind), (_, _) {});
    return container.read(txSessionProvider(kind).notifier);
  }

  TxSessionState state() => container.read(txSessionProvider(kind));

  test('a pallet needs its bin first: the NVE table holds no location', () async {
    final c = session();

    expect(await c.handleScan(_pallet), ScanTone.error);
    expect(state().notice!.code, NoticeCode.scanTargetFirst);
    expect(state().lines, isEmpty);
  });

  test('every NVE row becomes a row with its batch and quantity in the locked bin', () async {
    final c = session();
    await c.handleScan('MGS0101');

    expect(await c.handleScan(_pallet), ScanTone.success);
    final s = state();
    expect(s.notice!.code, NoticeCode.palletAdded);
    expect(s.notice!.arg('lines'), '2');
    final ink = s.lines.firstWhere((l) => l.item.code == '42P0031-0100');
    expect(ink.quantity, 5);
    expect(ink.batch, '36231645');
    expect(ink.to, const LocationRef('MGS', 'MGS0101'));
    // A batch only counts for a batch-managed item.
    expect(s.lines.firstWhere((l) => l.item.code == 'P').batch, isNull);
  });

  test('the same NVE twice is refused', () async {
    final c = session();
    await c.handleScan('MGS0101');
    await c.handleScan(_pallet);

    expect(await c.handleScan(_pallet), ScanTone.warning);
    expect(state().notice!.code, NoticeCode.duplicateBarcode);
    expect(state().lines, hasLength(2));
  });

  test('an NVE with an item SAP does not know is not taken in', () async {
    final c = session();
    await c.handleScan('MGS0101');

    expect(await c.handleScan('00UNKNOWNITEM0000000'), ScanTone.error);
    expect(state().notice!.code, NoticeCode.palletItemUnknown);
    expect(state().notice!.arg('item'), 'GONE');
    expect(state().lines, isEmpty);
  });

  test('an unknown scan says what SAP lacks', () {
    const parser = BarcodeParser();
    ScanResolution unknown(String raw) => ScanResolution(parsed: parser.parse(raw), target: ScanTarget.unknown);

    // Hubergroup tin DataMatrix: AI 240 item + AI 91 container + AI 10 batch.
    final tin = unknown(']d224043HIT9921\u001D91H\u001D1076212178');
    expect(tin.unknownNotice, NoticeCode.itemNotInSap);
    expect(tin.unknownArgs['code'], '43HIT9921-H');

    final box = unknown('00140428710240035469');
    expect(box.unknownNotice, NoticeCode.nveNotFound);
    expect(box.unknownArgs['code'], '00140428710240035469');

    expect(unknown('NO-SUCH-CODE').unknownNotice, NoticeCode.unknownBarcode);
  });

  test('a refused row undoes the whole NVE and names the reason', () async {
    repo.noCost.add('P');
    final c = session();
    await c.handleScan('MGS0101');

    expect(await c.handleScan(_pallet), ScanTone.error);
    expect(state().notice!.code, NoticeCode.noItemCost);
    expect(state().lines, isEmpty);

    // Once fixed in SAP, the same NVE can be scanned again.
    repo.noCost.clear();
    expect(await c.handleScan(_pallet), ScanTone.success);
    expect(state().lines, hasLength(2));
  });
}

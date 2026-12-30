import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/widgets/scan/scan_panel.dart';
import 'package:mwm_app/core/widgets/surfaces.dart';
import 'package:mwm_app/features/stock_take/application/stock_take_controller.dart';
import 'package:mwm_app/features/stock_take/presentation/bin_count_page.dart';
import 'package:mwm_app/features/stock_take/presentation/count_tiles.dart';
import 'package:mwm_app/features/stock_take/presentation/counting_bins_page.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/session_controller.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/signed_in.dart';

const _item = Item(
    code: '41RS260-0101-LONG-CODE',
    description: 'Offset printing ink process magenta 2.5 kg vacuum tin',
    group: '',
    uom: 'Kg',
    gtin: '',
    management: ItemManagement.batch);

/// "MGS…" is a bin, anything else a 20 kg container of that batch.
class _Inventory implements InventoryRepository {
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    final bin = raw.startsWith('MGS');
    return ScanResolution(
      parsed: ParsedBarcode(
        raw: raw,
        normalized: raw,
        format: BarcodeFormat.plain,
        symbology: '',
        elements: bin ? const [] : [Gs1Element('10', raw), const Gs1Element('3100', '000020')],
      ),
      target: bin ? ScanTarget.bin : ScanTarget.item,
      bin: bin ? BinLocation(code: raw, warehouseCode: 'MGS', zone: '') : null,
      item: bin ? null : _item,
    );
  }

  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => {_item.code: _item};
  @override
  Future<List<Warehouse>> warehouses() async => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Countings implements CountingRepository {
  final saved = <String, List<CountInput>>{};
  Object? fail;

  /// Whether every bin is counted, and whether SAP closed the document.
  bool allCounted = false, closed = false;

  /// What SAP holds for the item in MGS10803C, and whether a second item
  /// there is not counted yet.
  double third = 60;
  bool partly = false;

  @override
  Future<InventoryCounting> counting(int docEntry) async {
    CountLine line(int n, String bin, double expected, double? counted, {Map<String, double> batches = const {}}) =>
        CountLine(
            lineNum: n, itemCode: _item.code, binCode: bin, expectedQty: expected, countedQty: counted, batches: batches);
    final lines = [
      line(1, 'MGS10801A', 12500.5, allCounted ? 12000 : null),
      line(2, 'MGS10802B', 40, allCounted ? 40 : null),
      line(3, 'MGS10803C', 100, third, batches: {if (third > 0) 'B1': third}),
      if (partly) line(4, 'MGS10803C', 5, null),
    ];
    return InventoryCounting(
      docEntry: docEntry,
      docNum: 1,
      warehouseCode: 'MGS',
      title: 'Year end',
      countDate: DateTime(2026),
      completed: closed,
      lines: lines,
    );
  }

  @override
  Future<void> saveBinCount(int docEntry, String binCode, List<CountInput> counts, {bool retry = false}) async {
    if (fail case final e?) throw e;
    saved[binCode] = counts;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The scan indicator animates forever, so time is stepped instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Stock take from the bin list on, on a small handheld (360 x 640).
void main() {
  late _Countings countings;

  Future<void> start(WidgetTester tester,
      {String locale = 'en', bool allCounted = false, bool closed = false, Set<SapObject> denied = const {}}) async {
    countings = _Countings()
      ..allCounted = allCounted
      ..closed = closed;
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(initialLocation: '/stock-take/5', routes: [
      GoRoute(
        path: '/stock-take/:doc',
        builder: (_, _) => const CountingBinsPage(docEntry: 5),
        routes: [
          GoRoute(
            path: 'bin/:bin',
            builder: (_, s) => BinCountPage(
              docEntry: 5,
              binCode: s.pathParameters['bin']!,
              binScanned: s.uri.queryParameters['scanned'] == '1',
            ),
          ),
        ],
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        inventoryRepositoryProvider.overrideWithValue(_Inventory()),
        countingRepositoryProvider.overrideWithValue(countings),
        barcodeParserProvider.overrideWithValue(const BarcodeParser()),
        sessionProvider.overrideWith(() => SignedIn(denied)),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light(),
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
      ),
    ));
    await _settle(tester);
  }

  /// Scans into the page on top, as the scanner does.
  Future<void> scan(WidgetTester tester, String raw) async {
    await tester.widget<ScanPanel>(find.byType(ScanPanel).last).onScan(raw);
    await _settle(tester);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await _settle(tester);
  }

  /// The bin being counted; null on the bin list.
  String? openBin(WidgetTester tester) =>
      tester.widgetList<BinCountPage>(find.byType(BinCountPage)).lastOrNull?.binCode;

  BinCountState state(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(BinCountPage).last))
      .read(binCountProvider((5, openBin(tester)!)))
      .requireValue;

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await _settle(tester);
  }

  testWidgets('the bin list shows no counted quantity, and asks for the bin first', (tester) async {
    await start(tester);
    // High enough for the header and every bin.
    tester.view.physicalSize = const Size(720, 2400);
    await _settle(tester);
    expect(find.text('Counted'), findsOneWidget);
    expect(find.text('Not counted'), findsNWidgets(2));
    expect(find.textContaining('60'), findsNothing);
    expect(find.textContaining('Total counted'), findsNothing);
    await scan(tester, 'B1');
    expect(openBin(tester), isNull);
    expect(find.textContaining('scan the bin location first'), findsOneWidget);
    await scan(tester, 'MGS10801A');
    expect(openBin(tester), 'MGS10801A');
    expect(state(tester).binConfirmed, isTrue);
    expect(tester.takeException(), isNull);
  });

  /// The arrow of a bin that can be opened.
  final opens = find.byIcon(Icons.chevron_right_rounded);
  const locked =
      'Bin MGS10803C is already counted. To count it again, set all its counted quantities to zero in SAP Business One.';

  testWidgets('a fully counted document stays open, with every bin locked and no button to close it', (tester) async {
    await start(tester, allCounted: true);
    expect(find.text('3/3 bins counted'), findsOneWidget);
    expect(find.bySubtype<ButtonStyleButton>(), findsNothing);
    expect(find.text('This inventory count is closed.'), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await _settle(tester);
    expect(opens, findsNothing);
    for (final bin in ['MGS10801A', 'MGS10802B', 'MGS10803C']) {
      await scan(tester, bin);
      expect(openBin(tester), isNull);
    }
  });

  testWidgets('a counted bin opens neither by a scan nor by a tap, until it is set to zero in SAP', (tester) async {
    await start(tester);
    await scan(tester, 'MGS10803C');
    expect(openBin(tester), isNull);
    expect(find.text(locked), findsOneWidget);

    await start(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await _settle(tester);
    expect(opens, findsNWidgets(2));
    await tap(tester, 'MGS10803C');
    expect(openBin(tester), isNull);
    expect(find.descendant(of: find.byType(SnackBar), matching: find.text(locked)), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);

    // Set to zero in SAP while the list is open: the next tap opens the bin,
    // as one not counted yet.
    countings.third = 0;
    await tap(tester, 'MGS10803C');
    expect(openBin(tester), 'MGS10803C');
    expect(find.byType(AlertDialog), findsNothing);
    expect((state(tester).rows.length, state(tester).countedLines), (0, 0));
    await back(tester);
    expect(openBin(tester), isNull);
    expect(find.text('Counted'), findsNothing);
    expect(find.text('Not counted'), findsNWidgets(3));
    expect(find.text('0/3 bins counted'), findsOneWidget);
    expect(find.text('0 of 1 items counted'), findsNWidgets(3));
    expect(find.textContaining('variance'), findsNothing);
    expect(opens, findsNWidgets(3));
    await scan(tester, 'MGS10803C');
    await scan(tester, 'B1');
    await back(tester);
    await tap(tester, 'Save count');
    expect(countings.saved['MGS10803C']!.single.batches, {'B1': 20});
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a bin counted on another device meanwhile shows nothing of its count', (tester) async {
    await start(tester);
    countings.allCounted = true;
    await scan(tester, 'MGS10801A');
    expect(openBin(tester), 'MGS10801A');
    expect(find.text('Bin already counted'), findsOneWidget);
    expect(find.byType(CountLineTile), findsNothing);
    expect(find.byType(CompactCountTile), findsNothing);
    expect(find.byType(ScanPanel), findsNothing);
    expect(find.text('Total counted: 12,000 Kg'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.f3);
    await _settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    // The list knows it now.
    await back(tester);
    expect(openBin(tester), isNull);
    expect(find.text('3/3 bins counted'), findsOneWidget);
  });

  testWidgets('counted on another device during the count: not overwritten, and said so', (tester) async {
    await start(tester);
    await scan(tester, 'MGS10801A');
    await scan(tester, 'B1');
    countings
      ..allCounted = true
      ..fail = const BinCountedException();
    await tester.sendKeyEvent(LogicalKeyboardKey.f3);
    await _settle(tester);
    await tap(tester, 'Save count');
    expect(find.text('Bin already counted'), findsOneWidget);
    expect(find.textContaining('Your count was not saved.'), findsOneWidget);
    await tap(tester, 'OK');
    await back(tester);
    await tap(tester, "Don't save");
    expect(openBin(tester), isNull);
    expect(find.text('3/3 bins counted'), findsOneWidget);
    expect(countings.saved, isEmpty);
  });

  testWidgets('a bin counted in part goes on; saving says when it will be locked', (tester) async {
    await start(tester);
    countings.partly = true;
    await scan(tester, 'MGS10803C');
    expect(openBin(tester), 'MGS10803C');
    expect(find.text('Part of this bin is counted'), findsOneWidget);
    await tap(tester, 'OK');
    expect(state(tester).rows.single.quantity, 60);
    expect(find.byTooltip('Re-count bin'), findsNothing);

    Future<void> save({required bool locks}) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.f3);
      await _settle(tester);
      expect(find.textContaining('Once saved, the bin is locked.'), locks ? findsOneWidget : findsNothing);
    }

    await scan(tester, 'B1');
    await save(locks: false);
    await tap(tester, 'Cancel');
    ProviderScope.containerOf(tester.element(find.byType(BinCountPage)))
        .read(binCountProvider((5, 'MGS10803C')).notifier)
        .addEntered(4, 0);
    await _settle(tester);
    await save(locks: true);
    await tap(tester, 'Save count');
    expect([for (final i in countings.saved['MGS10803C']!) i.quantity], [80, 0]);
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last bin scrolls clear of the system navigation bar', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 96);
    await start(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await _settle(tester);
    expect(tester.getBottomLeft(find.byType(AppCard).last).dy, lessThan(640 - 48));
  });

  testWidgets('a document closed in SAP can only be looked at', (tester) async {
    await start(tester, allCounted: true, closed: true);
    expect(find.text('This inventory count is closed.'), findsOneWidget);
    expect(find.byType(ScanPanel), findsNothing);
    await tester.tap(find.text('MGS10801A').last, warnIfMissed: false);
    await _settle(tester);
    expect(openBin(tester), isNull);
  });

  testWidgets('a bin opened by a tap is scanned before its items', (tester) async {
    await start(tester);
    await tap(tester, 'MGS10801A');
    expect(find.text('Scan bin MGS10801A first, then its items'), findsOneWidget);
    await scan(tester, 'B1');
    expect(state(tester).rows, isEmpty);
    await scan(tester, 'MGS10801A');
    await scan(tester, 'B1');
    expect(state(tester).rows.length, 1);
  });

  testWidgets('an item card labels the expected and the counted quantity; hidden, only the counted', (tester) async {
    /// The texts on the card of the document's only line in this bin.
    List<String?> card() => [
          for (final t in tester
              .widgetList<Text>(find.descendant(of: find.byType(CountLineTile), matching: find.byType(Text))))
            t.data,
        ];
    await start(tester);
    // High enough that the scan does not scroll the card away.
    tester.view.physicalSize = const Size(720, 2400);
    await scan(tester, 'MGS10802B');
    expect(card(), containsAllInOrder(['40', 'Expected', '–', 'Counted']));
    expect(card(), contains('Not counted'));
    await scan(tester, 'B1');
    expect(card(), containsAllInOrder(['40', 'Expected', '20', 'Counted']));
    expect(card(), contains('-20'));

    await tester.tap(find.byTooltip('Blind count').first);
    await _settle(tester);
    expect(card(), containsAllInOrder(['20', 'Counted']));
    expect(card().toSet().intersection({'Expected', '40', '-20'}), isEmpty);
    await tester.tap(find.byTooltip('Show expected').first);
    await _settle(tester);
    expect(card(), containsAllInOrder(['40', 'Expected', '20', 'Counted']));
  });

  testWidgets('+ and − on a scanned card change it by one container, down to the last', (tester) async {
    await start(tester);
    // Room for three cards of the six, so the list scrolls.
    tester.view.physicalSize = const Size(720, 1700);
    await scan(tester, 'MGS10801A');
    for (final batch in ['B1', 'B1', 'B2', 'B3', 'B4', 'B5', 'B6']) {
      await scan(tester, batch);
    }
    Finder card(String batch) => find.ancestor(of: find.text(batch), matching: find.byType(CompactCountTile));
    Future<void> scrollTo(String batch, double by) async {
      for (var i = 0; i < 40 && card(batch).evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView).first, Offset(0, by));
        await _settle(tester);
      }
    }

    Future<void> press(String batch, String tooltip) async {
      await tester.ensureVisible(card(batch));
      await _settle(tester);
      final top = tester.getTopLeft(card(batch)).dy;
      await tester.tap(find.descendant(of: card(batch), matching: find.byTooltip(tooltip)));
      await _settle(tester);
      // The border of the selected card is a little wider.
      expect(tester.getTopLeft(card(batch)).dy, closeTo(top, 2), reason: 'the card moved away');
    }

    void shows(String batch, String quantity, String containers) {
      for (final text in [quantity, containers]) {
        expect(find.descendant(of: card(batch), matching: find.text(text)), findsOneWidget);
      }
    }

    await scrollTo('B1', 60);
    await press('B1', 'Increase');
    shows('B1', '60', 'Kg (3)');
    await press('B1', 'Decrease');
    await press('B1', 'Decrease');
    shows('B1', '20', 'Kg (1)');
    // The last one is not taken away by a press too many: as on the other
    // pages, the keypad opens to type less.
    await press('B1', 'Decrease');
    expect(find.byType(BottomSheet), findsOneWidget);
    await back(tester);
    expect(find.byType(BottomSheet), findsNothing);
    shows('B1', '20', 'Kg (1)');
    await scrollTo('B2', -60);
    await press('B2', 'Increase');
    shows('B2', '40', 'Kg (2)');
    await back(tester);
    await tap(tester, 'Save count');
    expect(countings.saved['MGS10801A']!.single.batches, {'B1': 20, 'B2': 40, 'B3': 20, 'B4': 20, 'B5': 20, 'B6': 20});
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('back asks to save: cancel stays, save saves and leaves', (tester) async {
    await start(tester);
    await scan(tester, 'MGS10801A');
    for (var i = 0; i < 3; i++) {
      await scan(tester, 'B1');
    }
    expect(find.text('Kg (3)'), findsOneWidget);
    await back(tester);
    expect(find.text('Save this bin first?'), findsOneWidget);
    await tap(tester, 'Cancel');
    expect((openBin(tester), state(tester).rows.length), ('MGS10801A', 3));

    // Refused by SAP: the count stays.
    countings.fail = const SapException('refused');
    await back(tester);
    await tap(tester, 'Save count');
    await tap(tester, 'OK');
    expect((openBin(tester), state(tester).rows.length), ('MGS10801A', 3));

    countings.fail = null;
    await back(tester);
    await tap(tester, 'Save count');
    expect(openBin(tester), isNull);
    expect(countings.saved['MGS10801A']!.single.batches, {'B1': 60});
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a user who may not post a counting saves nothing, and keeps the count on the screen', (tester) async {
    await start(tester, denied: {SapObject.inventoryCounting});
    await scan(tester, 'MGS10801A');
    await scan(tester, 'B1');
    await back(tester);
    await tap(tester, 'Save count');
    expect(find.text('No permission in SAP'), findsOneWidget);
    expect(countings.saved, isEmpty);
    await tap(tester, 'OK');
    expect((openBin(tester), state(tester).rows.length), ('MGS10801A', 1));
  });

  testWidgets('back without changes, or with "Don\'t save", saves nothing', (tester) async {
    await start(tester);
    await scan(tester, 'MGS10801A');
    await back(tester);
    expect(openBin(tester), isNull);
    await scan(tester, 'MGS10801A');
    await scan(tester, 'B1');
    await back(tester);
    await tap(tester, "Don't save");
    expect(openBin(tester), isNull);
    expect(countings.saved, isEmpty);
  });

  testWidgets('scanning the next bin saves this one first, then opens it', (tester) async {
    await start(tester);
    await scan(tester, 'MGS10801A');
    await scan(tester, 'B1');
    await scan(tester, 'MGS10802B');
    expect(openBin(tester), 'MGS10801A');
    await tap(tester, 'Save count');
    expect(countings.saved.keys, ['MGS10801A']);
    expect((openBin(tester), state(tester).binConfirmed, state(tester).rows.length), ('MGS10802B', true, 0));
    // Nothing counted here yet: straight on, and back leads to the bin list.
    await scan(tester, 'MGS10801A');
    expect(openBin(tester), 'MGS10801A');
    await back(tester);
    expect(openBin(tester), isNull);
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  for (final locale in ['en', 'de', 'hu']) {
    testWidgets('$locale: nothing overlaps on a small screen, cards are two rows', (tester) async {
      await start(tester, locale: locale);
      expect(tester.takeException(), isNull);
      await scan(tester, 'MGS10803C');
      expect(openBin(tester), isNull);
      expect(tester.takeException(), isNull);
      countings.partly = true;
      await scan(tester, 'MGS10803C');
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(FilledButton).last);
      await _settle(tester);
      await scan(tester, 'A-VERY-LONG-BATCH-NO');
      ProviderScope.containerOf(tester.element(find.byType(BinCountPage)))
          .read(binCountProvider((5, 'MGS10803C')).notifier)
          .addEntered(4, 0);
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.f3);
      await _settle(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(OutlinedButton).last);
      await _settle(tester);
      for (final e in find.byType(CompactCountTile).evaluate()) {
        expect(e.size!.height, lessThan(75));
      }
      await back(tester);
      expect(tester.takeException(), isNull);
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/printing/label_drawing.dart';
import 'package:mwm_app/features/label_print/application/label_print_controller.dart';
import 'package:mwm_app/features/label_print/presentation/label_print_page.dart';
import 'package:mwm_app/features/label_print/presentation/label_printer_page.dart';
import 'package:mwm_app/features/label_print/presentation/widgets/label_preview.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/label_printing.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/repositories/label_print_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/data_providers.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _item = Item(
    code: '41RS260-0101',
    description: 'Offset ink magenta 2.5 kg',
    group: '',
    uom: 'Kg',
    gtin: '',
    management: ItemManagement.batch);

/// Records what is printed; [failure] makes the printer fail.
class _Printers implements LabelPrintRepository {
  PrintFailure? failure;
  final jobs = <(LabelPrinter, String, int)>[];

  @override
  Future<PrintJobResult> print(LabelContent content, {required LabelPrinter printer, required int copies}) async {
    if (failure case final f?) throw PrintException(f);
    jobs.add((printer, content.label.humanReadable, copies));
    return PrintJobResult(printer: printer, copies: copies, submittedAt: DateTime(2026));
  }

  @override
  Future<void> check(LabelPrinter printer) async {
    if (failure case final f?) throw PrintException(f);
  }
}

/// The scan panel is always animated, so the page never settles by itself.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late ProviderContainer container;
  late _Printers printers;

  Future<void> open(WidgetTester tester) async {
    // A Honeywell handheld in portrait.
    tester.view
      ..physicalSize = const Size(1080, 2160)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    printers = _Printers();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      labelPrintRepositoryProvider.overrideWithValue(printers),
      warehousesProvider.overrideWith(
          (ref) async => const [Warehouse(code: 'FGS', name: 'Finished goods', city: '', country: 'GB')]),
    ]);
    addTearDown(container.dispose);
    final router = GoRouter(initialLocation: '/label-print', routes: [
      GoRoute(
        path: '/label-print',
        builder: (_, _) => const LabelPrintPage(),
        routes: [
          GoRoute(path: 'printer', builder: (_, s) => LabelPrinterPage(printerId: s.uri.queryParameters['id'])),
        ],
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ));
    await settle(tester);
  }

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await settle(tester);
    await tester.tap(f);
    await settle(tester);
  }

  Future<void> addPrinter(WidgetTester tester, {required String brand, required String host}) async {
    await tap(tester, key('label-printer'));
    await tap(tester, key('printer-add'));
    await tap(tester, find.textContaining(brand));
    await tester.enterText(key('printer-name'), '$brand printer');
    await tester.enterText(key('printer-host'), host);
    await tap(tester, key('printer-save'));
  }

  Future<void> enterLabel(WidgetTester tester) async {
    container.read(labelPrintProvider.notifier)
      ..selectItem(_item)
      ..setBatch('36220085')
      ..setQuantity('2.5');
    await settle(tester);
  }

  testWidgets('a SATO printer is added, chosen, printed on, changed and removed', (tester) async {
    await open(tester);
    expect(find.text('No printer set up'), findsOneWidget);
    await enterLabel(tester);
    expect(tester.widget<FilledButton>(key('label-print')).onPressed, isNull);

    await tap(tester, key('label-printer'));
    await tap(tester, key('printer-add'));
    // Nothing is saved without a name and an address.
    await tap(tester, key('printer-save'));
    expect(find.text('Required'), findsNWidgets(2));
    await tap(tester, find.text('SATO (SBPL)'));
    await tester.enterText(key('printer-name'), 'FGS line 1');
    await tester.enterText(key('printer-host'), '10.0.0.7');
    await tap(tester, key('printer-warehouse'));
    await tap(tester, find.text('FGS').last);
    await tester.enterText(key('printer-width'), '20');
    await tap(tester, key('printer-save'));
    expect(find.text('40 to 170'), findsOneWidget);
    await tester.enterText(key('printer-width'), '76,2');
    await tap(tester, find.text('305 dpi'));
    await tap(tester, key('printer-test'));
    expect(find.text('Connected to 10.0.0.7:9100'), findsOneWidget);
    await tap(tester, key('printer-save'));

    // Back on the list; the new printer is the chosen one.
    await tap(tester, find.text('FGS line 1').last);
    final printer = container.read(selectedLabelPrinterProvider)!;
    expect((printer.brand, printer.host, printer.port, printer.warehouseCode, printer.dotsPerMm, printer.widthMm),
        (PrinterBrand.sato, '10.0.0.7', 9100, 'FGS', 12, 76.2));
    expect(find.text('SATO · Warehouse FGS · 76.2 × 50 mm'), findsOneWidget);

    // The preview has the size of its labels.
    await tester.scrollUntilVisible(find.byType(LabelPreview), 200,
        scrollable: find.byType(Scrollable).first);
    expect(tester.widget<LabelPreview>(find.byType(LabelPreview)).drawing.widthDots, 914);

    await tap(tester, key('label-print'));
    expect(printers.jobs.single, (printer, '(240)41RS260-0101(10)36220085(3103)002500', 1));
    expect(find.text('1 label sent to FGS line 1'), findsOneWidget);

    await tap(tester, key('label-printer'));
    await tap(tester, key('printer-edit-${printer.id}'));
    expect(find.text('Edit printer'), findsOneWidget);
    await tester.enterText(key('printer-host'), '10.0.0.8');
    await tap(tester, key('printer-save'));
    expect(container.read(labelPrintersProvider).single.host, '10.0.0.8');

    await tap(tester, key('printer-edit-${printer.id}'));
    await tap(tester, key('printer-remove'));
    await tap(tester, find.text('Remove'));
    expect(container.read(settingsProvider).labelPrinters, isEmpty);
    expect(container.read(selectedLabelPrinterProvider), isNull);
  });

  testWidgets('a failed print says whether labels may have come out', (tester) async {
    await open(tester);
    await addPrinter(tester, brand: 'Zebra', host: '10.0.0.5');
    await tap(tester, find.text('Zebra printer').last);
    await enterLabel(tester);

    printers.failure = PrintFailure.unreachable;
    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await settle(tester);
    expect(find.textContaining('could not be reached'), findsOneWidget);

    printers.failure = PrintFailure.interrupted;
    await tap(tester, key('label-print'));
    expect(find.textContaining('Check what was printed'), findsOneWidget);
    expect(container.read(labelPrintProvider).printing, isFalse);
    expect(container.read(labelPrintProvider).lastJob, isNull);
  });
}

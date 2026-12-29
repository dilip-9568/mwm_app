import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/printing/item_label.dart';
import 'package:mwm_app/core/printing/label_drawing.dart';
import 'package:mwm_app/core/printing/printer_language.dart';
import 'package:mwm_app/shared/models/app_settings.dart';
import 'package:mwm_app/shared/models/label_printing.dart';
import 'package:mwm_app/shared/repositories/label_print_repository.dart';

final _label = ItemLabel(
  itemCode: '41RS260-0101',
  batch: '36220085',
  quantity: 2.5,
  byWeight: true,
  expiry: DateTime(2028, 12, 31),
  batchRequired: true,
);

final _content = LabelContent(
  label: _label,
  description: 'Offset ink magenta 2.5 kg',
  uom: 'Kg',
  batchCaption: 'Batch',
  quantityCaption: 'Quantity',
  expiryCaption: 'Expiry',
);

LabelPrinter _printer(PrinterBrand brand, int port, {int dotsPerMm = 8}) =>
    LabelPrinter(id: '1', name: 'P1', brand: brand, host: '127.0.0.1', port: port, dotsPerMm: dotsPerMm);

/// 12 × 2 dots: a black dot in each corner.
final _corners = LabelBitmap(width: 12, height: 2, data: Uint8List.fromList([0x80, 0x10, 0x80, 0x10]));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('printer languages', () {
    test('Zebra gets ZPL with size, image and copies', () {
      expect(ascii.decode(encodePrintJob(PrinterBrand.zebra, _corners, 3)),
          '^XA^PW12^LL2^LH0,0^FO0,0^GFA,4,4,2,80108010^FS^PQ3^XZ');
    });

    test('SATO gets SBPL with size, image filled up to 8 rows, and copies', () {
      expect(
          ascii.decode(encodePrintJob(PrinterBrand.sato, _corners, 3)),
          '\x1BA\x1BA100020012\x1BZ'
          '\x1BA\x1BV0001\x1BH0001\x1BGH002001${'80108010'.padRight(32, '0')}\x1BQ3\x1BZ');
    });

    test('a ZPL image over the field limit is sent in strips', () {
      // 100 × 50 mm at 600 dpi.
      final big = LabelBitmap(width: 2400, height: 1200, data: Uint8List(300 * 1200));
      final fields = RegExp(r'\^FO0,(\d+)\^GFA,(\d+),(\d+),300,([0-9A-F]*)\^FS')
          .allMatches(ascii.decode(zplJob(big, 1)))
          .toList();
      var y = 0;
      for (final f in fields) {
        expect(int.parse(f[1]!), y);
        expect(int.parse(f[2]!), lessThanOrEqualTo(99999));
        expect(f[2], f[3]);
        expect(f[4]!.length, int.parse(f[2]!) * 2);
        y += int.parse(f[2]!) ~/ 300;
      }
      expect(y, 1200);
      expect(fields.length, greaterThan(1));
    });
  });

  group('drawing', () {
    for (final (w, h, dpmm) in [(100.0, 50.0, 8), (100.0, 50.0, 12), (50.0, 30.0, 8), (40.0, 25.0, 8)]) {
      test('$w × $h mm at $dpmm dots/mm holds every DataMatrix module, on whole dots', () async {
        final b = await LabelDrawing(content: _content, widthMm: w, heightMm: h, dotsPerMm: dpmm).toBitmap();
        expect((b.width, b.height), ((w * dpmm).round(), (h * dpmm).round()));

        // The solid left edge of the code is the first black column.
        var x0 = 0, y0 = 0;
        bool column(int x) => Iterable<int>.generate(b.height).any((y) => b.isBlack(x, y));
        while (!column(x0)) {
          x0++;
        }
        while (!b.isBlack(x0, y0)) {
          y0++;
        }
        var side = 0;
        while (b.isBlack(x0, y0 + side)) {
          side++;
        }
        final n = _label.dataMatrixModules;
        expect(side % n, 0, reason: 'modules are whole dots');
        final module = side ~/ n;
        expect(module / dpmm, greaterThanOrEqualTo(0.25), reason: 'module size in mm');

        final dark = {
          for (final bar in _label.dataMatrix(n.toDouble()))
            for (var i = bar.left.round(); i < bar.right.round(); i++) (i, bar.top.round()),
        };
        for (var y = 0; y < side; y++) {
          for (var x = 0; x < side; x++) {
            expect(b.isBlack(x0 + x, y0 + y), dark.contains((x ~/ module, y ~/ module)), reason: 'dot $x,$y');
          }
        }
      });
    }
  });

  group('sending', () {
    const repo = NetworkLabelPrintRepository();

    for (final brand in PrinterBrand.values) {
      test('${brand.label}: the whole job arrives, status replies do no harm', () async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(server.close);
        final received = Completer<List<int>>();
        server.listen((s) {
          final bytes = <int>[];
          s.add([0x02, 0x41, 0x03]);
          s.listen(bytes.addAll, onDone: () {
            s.destroy();
            received.complete(bytes);
          });
        });
        final printer = _printer(brand, server.port);
        final job = await repo.print(_content, printer: printer, copies: 2);
        expect((job.printer, job.copies), (printer, 2));
        final bitmap = await LabelDrawing(content: _content, widthMm: 100, heightMm: 50, dotsPerMm: 8).toBitmap();
        expect(await received.future, encodePrintJob(brand, bitmap, 2));
      });
    }

    test('a printer that is off is unreachable: nothing was printed', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = server.port;
      await server.close();
      final printer = _printer(PrinterBrand.zebra, port);
      final unreachable =
          throwsA(isA<PrintException>().having((e) => e.failure, 'failure', PrintFailure.unreachable));
      await expectLater(repo.check(printer), unreachable);
      await expectLater(repo.print(_content, printer: printer, copies: 1), unreachable);
    });

    test('a printer that hangs up (busy with another device) is not reported as printed', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((s) => s.destroy());
      await expectLater(
        repo.print(_content, printer: _printer(PrinterBrand.sato, server.port), copies: 1),
        throwsA(isA<PrintException>().having((e) => e.failure, 'failure', PrintFailure.interrupted)),
      );
    });
  });

  group('settings', () {
    AppSettings reload(Object? printers) =>
        AppSettings.fromJson({...const AppSettings(serverHost: 'sap').toJson(), 'labelPrinters': printers});

    test('printers survive a restart', () {
      const printer = LabelPrinter(
          id: '7', name: 'FGS', brand: PrinterBrand.sato, host: '10.0.0.7', warehouseCode: 'FGS', dotsPerMm: 12,
          widthMm: 101.6, heightMm: 50);
      final saved = jsonDecode(jsonEncode(const AppSettings(labelPrinters: [printer]).toJson()));
      expect(AppSettings.fromJson(saved as Map<String, Object?>).labelPrinters.single.toJson(), printer.toJson());
    });

    test('an unusable printer entry does not cost the other settings', () {
      final good = _printer(PrinterBrand.zebra, 9100).toJson();
      final s = reload([good, 'x', {...good, 'brand': 'epson'}, {...good, 'dotsPerMm': 5}]);
      expect(s.labelPrinters.map((p) => p.id), ['1']);
      expect(s.serverHost, 'sap');
      expect(reload(null).labelPrinters, isEmpty);
    });
  });
}

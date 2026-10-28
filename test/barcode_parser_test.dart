import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';

void main() {
  const parser = BarcodeParser();
  const gs = BarcodeParser.gs;

  group('check digits', () {
    test('valid and invalid EAN-13', () {
      expect(BarcodeParser.validCheckDigit('4006381333931'), isTrue);
      expect(BarcodeParser.validCheckDigit('4006381333932'), isFalse);
    });

    test('computes SSCC check digit', () {
      expect(BarcodeParser.checkDigit('34012345000000001'), 7);
    });
  });

  group('classification', () {
    test('EAN-13 is a GTIN', () {
      final r = parser.parse('4006381333931');
      expect(r.format, BarcodeFormat.gtin);
      expect(r.symbology, 'EAN-13');
      expect(r.gtin, '04006381333931');
    });

    test('plain 18-digit SSCC', () {
      final r = parser.parse('340123450000000017');
      expect(r.format, BarcodeFormat.sscc);
      expect(r.sscc, '340123450000000017');
    });

    test('bin and text codes are plain', () {
      expect(parser.parse('01-A-02-03').format, BarcodeFormat.plain);
      expect(parser.parse('SN-HYD3010-0007').format, BarcodeFormat.plain);
    });
  });

  group('GS1-128', () {
    test('raw string with symbology id and GS separators', () {
      final r = parser.parse(']C1010401234500005417270331${'30'}12${gs}10B2410-017');
      expect(r.format, BarcodeFormat.gs1);
      expect(r.symbology, 'GS1-128');
      expect(r.gtin, '04012345000054');
      expect(r.batch, 'B2410-017');
      expect(r.quantity, 12);
      expect(r.expiry, DateTime(2027, 3, 31));
      expect(r.checkDigitValid, isTrue);
    });

    test('bracketed human-readable form', () {
      final r = parser.parse('(01)04012345000054(21)SN-0001');
      expect(r.format, BarcodeFormat.gs1);
      expect(r.serial, 'SN-0001');
      expect(r.humanReadable, '(01)04012345000054(21)SN-0001');
    });

    test('AI 00 only is treated as SSCC', () {
      final r = parser.parse(']C100340123450000000017');
      expect(r.format, BarcodeFormat.sscc);
      expect(r.sscc, '340123450000000017');
    });

    test('net weight with implied decimals', () {
      final r = parser.parse('01040123450000543103012500');
      expect(r.quantity, closeTo(12.5, 0.0001));
    });

    test('day 00 means end of month', () {
      expect(BarcodeParser.parseGs1Date('260200'), DateTime(2026, 2, 28));
    });
  });

  group('scanner configuration', () {
    test('strips prefix and suffix and maps FNC1 replacement', () {
      const p = BarcodeParser(prefix: '#', suffix: '*', fnc1Replacement: '~');
      final r = p.parse('#0104012345000054${'10'}ABC~21XYZ*');
      expect(r.format, BarcodeFormat.gs1);
      expect(r.batch, 'ABC');
      expect(r.serial, 'XYZ');
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';

void main() {
  const parser = BarcodeParser();
  const gs = BarcodeParser.gs;

  group('legacy item code (AI 240 + AI 91)', () {
    test('container is appended to the item identifier', () {
      final r = parser.parse('(240)41UGB5000M-0132(91)L(10)150923-01(3101)000025');
      expect(r.itemIdent, '41UGB5000M-0132');
      expect(r.container, 'L');
      expect(r.itemCode, '41UGB5000M-0132-L');
      expect(r.batch, '150923-01');
      expect(r.quantity, 2.5);
    });

    test('raw GS-separated label decodes the same', () {
      final r = parser.parse(']C1310100002524041UGB5000M-0132${gs}91L${gs}10150923-01');
      expect(r.itemCode, '41UGB5000M-0132-L');
      expect(r.quantity, 2.5);
    });

    test('identifiers on the no-container list keep the plain identifier', () {
      const p = BarcodeParser(noContainerPrefixes: ['PKG-']);
      final r = p.parse('(240)PKG-6002(91)R');
      expect(r.containerIgnoredBy, 'PKG-');
      expect(r.itemCode, 'PKG-6002');
      expect(p.parse('(240)INK-1(91)L').itemCode, 'INK-1-L');
    });

    test('no container means the identifier alone', () {
      expect(parser.parse('(240)ABC-1(10)X').itemCode, 'ABC-1');
    });
  });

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

    test('Hubergroup tin DataMatrix starting with AI 93, as the phone camera reads it', () {
      // 25 kg tin of 43HIT9921 (photo 2026-12-17): 93 org, 240 item, 91
      // container, 10 batch, 3101 net weight, 11 production date.
      final r = parser.parse('930003\u001D24043HIT9921\u001D910312\u001D1076212178\u001D310100025011170424');
      expect(r.format, BarcodeFormat.gs1);
      expect(r.itemCode, '43HIT9921-0312');
      expect(r.batch, '76212178');
      expect(r.quantity, closeTo(25.0, 0.0001));
      expect(r.productionDate, DateTime(2017, 4, 24));
    });

    test('an unknown AI before the first separator is skipped, one later ends the label', () {
      final lead = parser.parse('ZZ0003\u001D24041UGB5000M-0132\u001D1012345');
      expect(lead.itemCode, '41UGB5000M-0132');
      expect(lead.batch, '12345');

      final tail = parser.parse('24041UGB5000M-0132\u001D1012345\u001D8888X');
      expect(tail.itemCode, '41UGB5000M-0132');
      expect(tail.batch, '12345');
    });

    test('Hubergroup box label NVE (20 digits, AI 00 without symbology id)', () {
      // 1D code on a 25 kg tin of 43HIT9921, read as printed.
      final r = parser.parse('00140428710240035469');
      expect(r.format, BarcodeFormat.sscc);
      expect(r.sscc, '140428710240035469');
      expect(r.checkDigitValid, isTrue);
    });

    test('net weight with implied decimals', () {
      final r = parser.parse('01040123450000543103012500');
      expect(r.quantity, closeTo(12.5, 0.0001));
    });

    // Real Hubergroup label ("2D Barcode Details.xlsx", Sheet3): 240 item,
    // 91 packaging code, 10 batch, 3103 net weight, 11 production, 15 expiry.
    for (final (name, raw) in [
      ('leading GS', '${gs}24046MGA8250${gs}910101${gs}1036220085${gs}31030011131123072715240123'),
      ('DataMatrix AIM id', ']d224046MGA8250${gs}910101${gs}1036220085${gs}31030011131123072715240123'),
      ('no leading GS', '24046MGA8250${gs}910101${gs}1036220085${gs}31030011131123072715240123'),
    ]) {
      test('Hubergroup 2D label – $name', () {
        final r = parser.parse(raw);
        expect(r.format, BarcodeFormat.gs1);
        expect([for (final e in r.elements) '${e.ai}=${e.value}'], [
          '240=46MGA8250',
          '91=0101',
          '10=36220085',
          '3103=001113',
          '11=230727',
          '15=240123',
        ]);
        expect(r.batch, '36220085');
        expect(r.quantity, closeTo(1.113, 0.00001));
        expect(r.productionDate, DateTime(2023, 7, 27));
        expect(r.expiry, DateTime(2024, 1, 23));
      });
    }

    test('ñ separator (Hubergroup labels, legacy EAN128Decoder) acts as GS', () {
      final r = parser.parse('24049MGA5250-0101ñ1026235660ñ3101000100');
      expect(r.format, BarcodeFormat.gs1);
      expect(r.itemCode, '49MGA5250-0101');
      expect(r.batch, '26235660');
      expect(r.quantity, closeTo(10, 0.0001));
      final s3 = parser.parse('ñ24046MGA8250ñ910101ñ1036220085ñ31030011131123072715240123');
      expect(s3.itemCode, '46MGA8250-0101');
      expect(s3.quantity, closeTo(1.113, 0.00001));
    });

    test('a label printed without a batch (empty AI 10) has no batch', () {
      final r = parser.parse('24007HX000WH6-0546ñ10ñ3101000010');
      expect(r.itemCode, '07HX000WH6-0546');
      expect(r.batch, isNull);
      expect(r.quantity, closeTo(1, 0.0001));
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

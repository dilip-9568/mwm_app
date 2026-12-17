import 'package:flutter/foundation.dart';

/// Structural barcode classification, independent of master data.
enum BarcodeFormat {
  /// EAN-8, UPC-A, EAN-13 or GTIN-14 with a valid check digit.
  gtin,

  /// GS1-128 / GS1 DataMatrix with application identifiers.
  gs1,

  /// Serial Shipping Container Code (NVE) – plain or with AI 00.
  sscc,

  /// Anything else (Code 128/39 text): warehouse, bin, item code, serial…
  plain,
}

@immutable
class Gs1Element {
  const Gs1Element(this.ai, this.value);
  final String ai;
  final String value;
}

@immutable
class ParsedBarcode {
  const ParsedBarcode({
    required this.raw,
    required this.normalized,
    required this.format,
    required this.symbology,
    this.elements = const [],
    this.checkDigitValid,
    this.noContainerPrefixes = const [],
  });

  /// Exactly what the scanner (or user) delivered.
  final String raw;

  /// After prefix/suffix removal, FNC1 replacement and symbology stripping.
  final String normalized;
  final BarcodeFormat format;

  /// Human-readable symbology name, e.g. `EAN-13`, `GS1-128`, `Code 128`.
  final String symbology;
  final List<Gs1Element> elements;
  final bool? checkDigitValid;

  /// Item identifiers whose AI 91 container is not part of the item code
  /// (legacy `App.IdentIgnoreList`, loaded at login).
  final List<String> noContainerPrefixes;

  /// The value of [ai], or null when it is missing or left empty: a label
  /// printed without a batch still carries AI 10 with nothing in it.
  String? _ai(String ai) {
    for (final e in elements) {
      if (e.ai == ai) return e.value.trim().isEmpty ? null : e.value;
    }
    return null;
  }

  String? get gtin => format == BarcodeFormat.gtin ? normalized.padLeft(14, '0') : (_ai('01') ?? _ai('02'));
  /// AI 240 – item identifier printed by the manufacturer.
  String? get itemIdent => _ai('240');

  /// AI 91 – container ("Gebinde"), e.g. the can size.
  String? get container => _ai('91');

  /// AI 92 – container serial number.
  String? get containerSerial => _ai('92');

  /// The [noContainerPrefixes] entry that drops the container, if any.
  String? get containerIgnoredBy {
    final ident = itemIdent;
    final c = container;
    if (ident == null || c == null || c.isEmpty) return null;
    for (final p in noContainerPrefixes) {
      if (p.isNotEmpty && ident.startsWith(p)) return p;
    }
    return null;
  }

  /// SAP item code from AI 240 + `-` + AI 91, as the legacy app's
  /// `GS1Code.CombinedItemCode`: `41UGB5000M-0132` + `L` → `41UGB5000M-0132-L`.
  /// The container is left off for identifiers in [noContainerPrefixes].
  String? get itemCode {
    final ident = itemIdent;
    if (ident == null) return null;
    final c = container;
    if (c == null || c.isEmpty || containerIgnoredBy != null) return ident;
    return '$ident-$c';
  }

  String? get batch => _ai('10');
  String? get serial => _ai('21');
  String? get sscc => format == BarcodeFormat.sscc && elements.isEmpty ? normalized : _ai('00');
  DateTime? get expiry => BarcodeParser.parseGs1Date(_ai('17') ?? _ai('15'));
  DateTime? get productionDate => BarcodeParser.parseGs1Date(_ai('11'));

  /// Count from AI 30/37, or net weight from AI 310n.
  double? get quantity {
    final count = _ai('30') ?? _ai('37');
    if (count != null) return double.tryParse(count);
    for (final e in elements) {
      if (e.ai.length == 4 && e.ai.startsWith('310')) {
        final decimals = int.parse(e.ai[3]);
        final v = int.tryParse(e.value);
        if (v != null) return v / _pow10(decimals);
      }
    }
    return null;
  }

  static double _pow10(int n) {
    var r = 1.0;
    for (var i = 0; i < n; i++) {
      r *= 10;
    }
    return r;
  }

  /// `(01)04012345000016(10)B2410-017` style rendering.
  String get humanReadable =>
      elements.isEmpty ? normalized : elements.map((e) => '(${e.ai})${e.value}').join();
}

/// Parses raw scanner input into a [ParsedBarcode].
///
/// Supports configurable prefix/suffix stripping, FNC1 replacement
/// characters, AIM symbology identifiers (`]C1`, `]d2`, `]Q3`, `]e0`),
/// bracketed human-readable GS1 strings and raw GS-separated GS1 data.
class BarcodeParser {
  const BarcodeParser({
    this.prefix = '',
    this.suffix = '',
    this.fnc1Replacement = '',
    this.noContainerPrefixes = const [],
  });

  final String prefix;
  final String suffix;
  final String fnc1Replacement;

  /// See [ParsedBarcode.noContainerPrefixes].
  final List<String> noContainerPrefixes;

  static const gs = '\u001D';

  /// Fixed-length AIs (value length).
  static const Map<String, int> _fixed = {
    '00': 18, '01': 14, '02': 14, '11': 6, '12': 6, '13': 6, '15': 6, '16': 6, '17': 6, '20': 2, //
    '410': 13, '411': 13, '412': 13, '413': 13, '414': 13,
  };

  /// Variable-length AIs (max value length), terminated by GS or end of data.
  static const Map<String, int> _variable = {
    '10': 20, '21': 20, '22': 20, '30': 8, '37': 8, '90': 30, '91': 90, '92': 90, //
    // Company-internal AIs; Hubergroup tin labels start with 93 (legacy
    // GS1Decoder: "SAP_Organization", e.g. `930003`).
    '93': 90, '94': 90, '95': 90, '96': 90, '97': 90, '98': 90, '99': 90, //
    '240': 30, '241': 30, '250': 30, '251': 30, '400': 30, '401': 30, '403': 30,
  };

  ParsedBarcode parse(String raw) {
    var s = raw.replaceAll('\r', '').replaceAll('\n', '');
    if (prefix.isNotEmpty && s.startsWith(prefix)) s = s.substring(prefix.length);
    if (suffix.isNotEmpty && s.endsWith(suffix)) s = s.substring(0, s.length - suffix.length);
    if (fnc1Replacement.isNotEmpty) s = s.replaceAll(fnc1Replacement, gs);
    // Hubergroup labels encode the separator as `ñ` (Alt+164), sometimes NUL;
    // the legacy EAN128Decoder mapped both to GS. U+FFFD is how `ñ` shows
    // up after a lossy copy (e.g. "2D Barcode Details.xlsx").
    s = s.replaceAll('ñ', gs).replaceAll('\u0000', gs).replaceAll('�', gs);
    s = s.trim();

    var gs1Hint = false;
    var symbology = 'Code 128';
    final symMatch = RegExp(r'^\][A-Za-z][0-9A-Za-z]').firstMatch(s);
    if (symMatch != null) {
      final id = symMatch.group(0)!;
      gs1Hint = const {']C1', ']d2', ']Q3', ']e0'}.contains(id);
      symbology = switch (id) {
        ']C1' => 'GS1-128',
        ']d2' => 'GS1 DataMatrix',
        ']Q3' => 'GS1 QR',
        ']e0' => 'GS1 DataBar',
        ']E0' => 'EAN-13',
        _ => symbology,
      };
      s = s.substring(3);
    }
    while (s.startsWith(gs)) {
      s = s.substring(1);
      gs1Hint = true;
    }
    if (s.endsWith(gs)) s = s.substring(0, s.length - 1);

    // Bracketed human-readable GS1, e.g. "(01)04012345000016(10)ABC".
    if (s.startsWith('(')) {
      final elements = _parseBracketed(s);
      if (elements != null) return _gs1Result(raw, s, elements, symbology == 'Code 128' ? 'GS1-128' : symbology);
    }

    final isDigits = RegExp(r'^\d+$').hasMatch(s);

    if (!gs1Hint && isDigits) {
      if (const {8, 12, 13, 14}.contains(s.length) && validCheckDigit(s)) {
        return ParsedBarcode(
          raw: raw,
          normalized: s,
          format: BarcodeFormat.gtin,
          symbology: switch (s.length) { 8 => 'EAN-8', 12 => 'UPC-A', 13 => 'EAN-13', _ => 'GTIN-14' },
          checkDigitValid: true,
        );
      }
      if (s.length == 18 && validCheckDigit(s)) {
        return ParsedBarcode(
          raw: raw,
          normalized: s,
          format: BarcodeFormat.sscc,
          symbology: 'SSCC-18',
          checkDigitValid: true,
        );
      }
    }

    final looksGs1 = gs1Hint ||
        s.contains(gs) ||
        (s.length >= 16 && (s.startsWith('01') || s.startsWith('02')) && RegExp(r'^\d{16}').hasMatch(s)) ||
        (s.length >= 20 && s.startsWith('00') && RegExp(r'^\d{20}').hasMatch(s));
    if (looksGs1) {
      final elements = _parseRaw(s);
      if (elements != null && elements.isNotEmpty) {
        return _gs1Result(raw, s, elements, symbology == 'Code 128' ? 'GS1-128' : symbology);
      }
    }

    return ParsedBarcode(raw: raw, normalized: s, format: BarcodeFormat.plain, symbology: symbology);
  }

  ParsedBarcode _gs1Result(String raw, String s, List<Gs1Element> elements, String symbology) {
    bool? check;
    for (final e in elements) {
      if (e.ai == '00' || e.ai == '01' || e.ai == '02') {
        check = (check ?? true) && validCheckDigit(e.value);
      }
    }
    final onlySscc = elements.length == 1 && elements.first.ai == '00';
    return ParsedBarcode(
      raw: raw,
      normalized: s,
      format: onlySscc ? BarcodeFormat.sscc : BarcodeFormat.gs1,
      symbology: symbology,
      elements: elements,
      checkDigitValid: check,
      noContainerPrefixes: noContainerPrefixes,
    );
  }

  List<Gs1Element>? _parseBracketed(String s) {
    final matches = RegExp(r'\((\d{2,4})\)([^(]*)').allMatches(s).toList();
    if (matches.isEmpty) return null;
    if (matches.map((m) => m.group(0)!.length).fold<int>(0, (a, b) => a + b) != s.length) return null;
    return [for (final m in matches) Gs1Element(m.group(1)!, m.group(2)!.replaceAll(gs, ''))];
  }

  List<Gs1Element>? _parseRaw(String s) {
    final out = <Gs1Element>[];
    var pos = 0;
    while (pos < s.length) {
      if (s[pos] == gs) {
        pos++;
        continue;
      }
      final ai = _aiAt(s, pos);
      if (ai == null) {
        // As the legacy GS1Decoder: data before the first separator that
        // starts with no known AI is skipped; an unknown AI later ends the
        // label, keeping what was read before it.
        final gsAt = s.indexOf(gs, pos);
        if (out.isEmpty && pos == 0 && gsAt > 0) {
          pos = gsAt + 1;
          continue;
        }
        return out.isEmpty ? null : out;
      }
      pos += ai.length;
      final fixed = _fixedLength(ai);
      if (fixed != null) {
        if (pos + fixed > s.length) return null;
        out.add(Gs1Element(ai, s.substring(pos, pos + fixed)));
        pos += fixed;
      } else {
        final max = _variable[ai]!;
        var end = s.indexOf(gs, pos);
        if (end < 0) end = s.length;
        if (end - pos > max) end = pos + max;
        out.add(Gs1Element(ai, s.substring(pos, end)));
        pos = end;
      }
    }
    return out;
  }

  String? _aiAt(String s, int pos) {
    for (final len in const [2, 3, 4]) {
      if (pos + len > s.length) break;
      final candidate = s.substring(pos, pos + len);
      if (_fixed.containsKey(candidate) || _variable.containsKey(candidate)) return candidate;
      if (len == 4 && RegExp(r'^3[13][0-6]\d$').hasMatch(candidate)) return candidate;
    }
    return null;
  }

  int? _fixedLength(String ai) => fixedLength(ai);

  /// Value length of a fixed-length AI, or null when the AI is variable
  /// length (and must be followed by GS/FNC1 unless it ends the data).
  static int? fixedLength(String ai) {
    if (_fixed.containsKey(ai)) return _fixed[ai];
    if (ai.length == 4 && ai.startsWith('3')) return 6;
    return null;
  }

  /// GS1 modulo-10 check digit validation (GTIN, SSCC, GLN).
  static bool validCheckDigit(String digits) {
    if (digits.length < 2 || !RegExp(r'^\d+$').hasMatch(digits)) return false;
    return checkDigit(digits.substring(0, digits.length - 1)) == int.parse(digits[digits.length - 1]);
  }

  /// Computes the GS1 check digit for [body] (all digits except the check digit).
  static int checkDigit(String body) {
    var sum = 0;
    for (var i = 0; i < body.length; i++) {
      final d = int.parse(body[body.length - 1 - i]);
      sum += i.isEven ? d * 3 : d;
    }
    return (10 - sum % 10) % 10;
  }

  /// GS1 dates are YYMMDD; day `00` means the last day of the month.
  static DateTime? parseGs1Date(String? v) {
    if (v == null || v.length != 6) return null;
    final yy = int.tryParse(v.substring(0, 2));
    final mm = int.tryParse(v.substring(2, 4));
    final dd = int.tryParse(v.substring(4, 6));
    if (yy == null || mm == null || dd == null || mm < 1 || mm > 12) return null;
    final year = 2000 + yy;
    if (dd == 0) return DateTime(year, mm + 1, 0);
    return DateTime(year, mm, dd);
  }
}

import 'dart:math';

/// Where a scan of [qty] goes when its item is on several [lines] of a
/// document, as in the old app (CITContentPage.AddScanRow): from the top down,
/// each line as far as it is open, so one scan may be split over lines. Empty
/// when all lines together have less open: then nothing of it is taken.
List<(L, double)> splitOverLines<L>(Iterable<L> lines, double qty, double Function(L line) openOf) {
  final parts = <(L, double)>[];
  var rest = qty;
  for (final line in lines) {
    final open = _exact(openOf(line));
    if (open <= 0) continue;
    final take = rest <= open + 1e-9 ? rest : open;
    parts.add((line, take));
    rest = _exact(rest - take);
    if (rest <= 0) return parts;
  }
  return const [];
}

/// What [lines] have open in all.
double openInAll<L>(Iterable<L> lines, double Function(L line) openOf) =>
    _exact(lines.fold(0, (s, l) => s + max(0, openOf(l))));

/// To the 6 decimals SAP keeps, so 50 - 49.9 is 0.1.
double _exact(double v) => (v * 1e6).roundToDouble() / 1e6;

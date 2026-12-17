import '../../core/scanner/scan_notice.dart';
import '../models/scan_resolution.dart';

/// A scanned pallet or box (NVE), handled as the legacy terminal did
/// (CITContentPage, `AddScanRow(NveRaw)` per NVE table row): every row is
/// read as a scan of its item, with the row's batch or serial and quantity,
/// by the page's own item handler [scanLine].
///
/// All or nothing: an item SAP does not know, or a row [scanLine] refuses
/// with an error, leaves the page as it was ([rollback], which keeps the
/// notice it is given) and says why. A warning of a row (e.g. a batch still
/// missing) is said once the rest is in; otherwise "NVE …: n lines added".
/// The caller refuses an NVE scanned before and records one taken in.
Future<ScanTone> scanPalletContents(
  ScanResolution res, {
  required Future<ScanTone> Function(ScanResolution line) scanLine,
  required ScanNotice? Function() notice,
  required void Function(ScanNotice? keep) rollback,
  required ScanTone Function(ScanTone tone, NoticeCode code, Map<String, String> args) say,
  required bool Function() mounted,
}) async {
  final pallet = res.pallet!;
  final unknown = res.contents.where((c) => c.item == null).firstOrNull;
  if (unknown != null) {
    return say(ScanTone.error, NoticeCode.palletItemUnknown, {'sscc': pallet.sscc, 'item': unknown.code});
  }
  ScanNotice? warning;
  for (final line in res.contents) {
    final tone = await scanLine(line);
    if (!mounted()) return ScanTone.error;
    if (tone == ScanTone.error) {
      rollback(notice());
      return ScanTone.error;
    }
    if (tone == ScanTone.warning) warning ??= notice();
  }
  if (warning != null) return say(warning.tone, warning.code, warning.args);
  return say(ScanTone.success, NoticeCode.palletAdded, {'sscc': pallet.sscc, 'lines': '${pallet.lines.length}'});
}

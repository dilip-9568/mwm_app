import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/scanner/scan_notice.dart';
import '../../../shared/models/scan_resolution.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/settings_controller.dart';

@immutable
class BarcodeInfoState {
  const BarcodeInfoState({this.current, this.history = const [], this.notice});
  final ScanResolution? current;

  /// Most recent first, unique by normalized code.
  final List<ScanResolution> history;
  final ScanNotice? notice;
}

class BarcodeInfoController extends Notifier<BarcodeInfoState> {
  @override
  BarcodeInfoState build() => BarcodeInfoState(notice: ScanNotice(ScanTone.info, NoticeCode.ready));

  Future<ScanTone> lookup(String raw) async {
    final res = await ref.read(inventoryRepositoryProvider).resolve(raw, ref.read(barcodeParserProvider));
    if (!ref.mounted) return ScanTone.error;
    final history = [res, ...state.history.where((h) => h.code != res.code)].take(8).toList();
    final unknown = res.target == ScanTarget.unknown;
    state = BarcodeInfoState(
      current: res,
      history: history,
      notice: unknown
          ? ScanNotice(ScanTone.error, NoticeCode.unknownBarcode, {'code': res.code})
          : ScanNotice(ScanTone.success, NoticeCode.infoResult, {'kind': res.target.name}),
    );
    return unknown ? ScanTone.error : ScanTone.success;
  }

  void show(ScanResolution r) => state = BarcodeInfoState(current: r, history: state.history, notice: state.notice);

  void clear() => state = BarcodeInfoState(history: state.history, notice: ScanNotice(ScanTone.info, NoticeCode.ready));
}

final barcodeInfoProvider = NotifierProvider.autoDispose<BarcodeInfoController, BarcodeInfoState>(BarcodeInfoController.new);

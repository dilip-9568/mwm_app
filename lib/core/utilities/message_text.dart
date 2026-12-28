import '../../l10n/app_localizations.dart';
import '../../shared/validation/validators.dart';
import '../scanner/scan_notice.dart';

/// Localized text for scan notices produced by controllers.
String noticeText(AppLocalizations l, ScanNotice n) {
  String a(String k) => n.arg(k);
  return switch (n.code) {
    NoticeCode.ready => l.noticeReady,
    NoticeCode.itemAdded => l.noticeItemAdded(a('item')),
    NoticeCode.qtyIncreased => l.noticeQtyIncreased(a('item'), a('qty')),
    NoticeCode.sourceSet => l.noticeSourceSet(a('location')),
    NoticeCode.targetSet => l.noticeTargetSet(a('location')),
    NoticeCode.palletAdded => l.noticePalletAdded(a('sscc'), a('lines')),
    NoticeCode.palletItemUnknown => l.noticePalletItemUnknown(a('sscc'), a('item')),
    NoticeCode.nveNotFound => l.noticeNveNotFound(a('code')),
    NoticeCode.itemNotInSap => l.noticeItemNotInSap(a('code')),
    NoticeCode.unknownBarcode => l.noticeUnknownBarcode(a('code')),
    NoticeCode.binInactive => l.noticeBinInactive(a('code')),
    NoticeCode.duplicateSerial => l.noticeDuplicateSerial(a('serial')),
    NoticeCode.duplicateBarcode => l.noticeDuplicateBarcode(a('code')),
    NoticeCode.scanSourceFirst => l.noticeScanSourceFirst,
    NoticeCode.scanTargetFirst => l.noticeScanTargetFirst,
    NoticeCode.scanBinFirst => l.noticeScanBinFirst(a('item')),
    NoticeCode.noItemCost => l.noticeNoItemCost(a('item'), a('warehouse')),
    NoticeCode.noUnitPrice => l.noticeNoUnitPrice(a('item'), a('order')),
    NoticeCode.saveSourceBinMissing => l.noticeSaveSourceBinMissing(int.tryParse(a('count')) ?? 0, a('items')),
    NoticeCode.saveTargetBinMissing => l.noticeSaveTargetBinMissing(int.tryParse(a('count')) ?? 0, a('items')),
    NoticeCode.saveSourceWhsMissing => l.noticeSaveSourceWhsMissing(int.tryParse(a('count')) ?? 0, a('items')),
    NoticeCode.saveTargetWhsMissing => l.noticeSaveTargetWhsMissing(int.tryParse(a('count')) ?? 0, a('items')),
    NoticeCode.saveBatchMissing => l.noticeSaveBatchMissing(int.tryParse(a('count')) ?? 0, a('items')),
    NoticeCode.serialNotInSource => l.noticeSerialNotInSource(a('serial'), a('location')),
    NoticeCode.notInStock => l.noticeNotInStock(a('item'), a('location')),
    NoticeCode.insufficientStock => l.noticeInsufficientStock(a('item'), a('available')),
    NoticeCode.batchRequired => l.noticeBatchRequired(a('item')),
    NoticeCode.serialRequired => l.noticeSerialRequired(a('item')),
    NoticeCode.serialAssigned => l.noticeSerialAssigned(a('serial')),
    NoticeCode.locationUnlocked => l.noticeLocationUnlocked(a('location')),
    NoticeCode.itemNotOnDocument => l.noticeItemNotOnDocument(a('item')),
    NoticeCode.exceedsOpen => l.noticeExceedsOpen(a('item'), a('open')),
    NoticeCode.lineComplete => l.noticeLineComplete(a('item')),
    NoticeCode.allComplete => l.noticeAllComplete,
    NoticeCode.binConfirmed => l.noticeBinConfirmed(a('bin')),
    NoticeCode.wrongBin => l.noticeWrongBin(a('expected')),
    NoticeCode.wrongBatch => l.noticeWrongBatch(a('expected')),
    NoticeCode.lineVerified => l.noticeLineVerified(a('item')),
    NoticeCode.alreadyVerified => l.noticeAlreadyVerified(a('item')),
    NoticeCode.counted => l.noticeCounted(a('item'), a('qty')),
    NoticeCode.unexpectedItem => l.noticeUnexpectedItem(a('item')),
    NoticeCode.wrongWarehouse => l.noticeWrongWarehouse(a('warehouse')),
    NoticeCode.noDefaultBin => l.noticeNoDefaultBin(a('warehouse')),
    NoticeCode.infoResult => l.noticeInfoResult(a('kind')),
    NoticeCode.lineRemoved => l.noticeLineRemoved(a('item')),
    NoticeCode.listCleared => l.noticeListCleared,
    NoticeCode.rowLocationSet => l.noticeRowLocationSet(a('location'), a('item')),
    NoticeCode.rowLocationMissing => l.noticeRowLocationMissing(a('item')),
    NoticeCode.scanRowBin => l.noticeScanRowBin(a('item'), a('location').isEmpty ? '—' : a('location')),
    NoticeCode.rowsTargetSet => l.noticeRowsTargetSet(a('location'), a('count')),
    NoticeCode.labelFilled => l.noticeLabelFilled(a('item')),
    NoticeCode.scanItemLabel => l.noticeScanItemLabel,
  };
}

/// Localized text for validation issues.
String issueText(AppLocalizations l, ValidationIssue i) {
  String a(String k) => i.args[k] ?? '';
  return switch (i.code) {
    IssueCode.noLines => l.issueNoLines,
    IssueCode.missingSource => l.issueMissingSource,
    IssueCode.missingTarget => l.issueMissingTarget,
    IssueCode.missingBin => a('side') == 'source' ? l.issueMissingSourceBin : l.issueMissingTargetBin,
    IssueCode.sameLocation => l.issueSameLocation,
    IssueCode.qtyNotPositive => l.issueQtyNotPositive(a('item')),
    IssueCode.batchRequired => l.issueBatchRequired(a('item')),
    IssueCode.serialRequired => l.issueSerialRequired(a('item')),
    IssueCode.serialQtyOne => l.issueSerialQtyOne(a('item')),
    IssueCode.duplicateSerial => l.issueDuplicateSerial(a('serial')),
    IssueCode.insufficientStock => l.issueInsufficientStock(a('item'), a('available')),
    IssueCode.exceedsOpen => l.issueExceedsOpen(a('item'), a('open')),
    IssueCode.serialCountMismatch => l.issueSerialCountMismatch(a('item'), a('count'), a('qty')),
    IssueCode.notVerified => l.issueNotVerified(a('count')),
    IssueCode.partialDelivery => l.issuePartialDelivery,
    IssueCode.incompleteLines => l.issueIncompleteLines(a('count')),
    IssueCode.binsNotCounted => l.issueBinsNotCounted(a('count')),
    IssueCode.noUnitPrice => l.issueNoUnitPrice(a('item')),
  };
}

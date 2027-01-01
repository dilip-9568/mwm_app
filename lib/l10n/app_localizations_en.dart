// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String batteryLevel(int level) {
    return 'Battery $level%';
  }

  @override
  String batteryCharging(int level) {
    return 'Charging · $level%';
  }

  @override
  String get networkWifi => 'Connected via Wi-Fi';

  @override
  String get networkMobile => 'Connected via mobile data';

  @override
  String get networkEthernet => 'Connected via Ethernet';

  @override
  String get networkOther => 'Connected';

  @override
  String get networkOffline => 'No network connection';

  @override
  String get splashTagline => 'Warehouse operations for SAP Business One';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get apply => 'Apply';

  @override
  String get remove => 'Remove';

  @override
  String get retry => 'Retry';

  @override
  String get back => 'Back';

  @override
  String get clear => 'Clear';

  @override
  String get submit => 'Submit';

  @override
  String get review => 'Review';

  @override
  String get post => 'Post';

  @override
  String get max => 'Max';

  @override
  String get menu => 'Menu';

  @override
  String get moreActions => 'More actions';

  @override
  String get increase => 'Increase';

  @override
  String get decrease => 'Decrease';

  @override
  String get sortBy => 'Sort by';

  @override
  String get viewAll => 'View all';

  @override
  String get fieldRequired => 'Required';

  @override
  String get invalidUrl => 'Enter a valid http(s) URL';

  @override
  String get errorTitle => 'Something went wrong';

  @override
  String get errorMessage => 'The data could not be loaded. Please try again.';

  @override
  String get noPermissionTitle => 'No permission in SAP';

  @override
  String get noPermissionMessage =>
      'Your SAP user is not authorised for this. Ask your SAP administrator to grant it in General Authorisations.';

  @override
  String get noStockRight =>
      'Stock can\'t be checked. Ask your SAP administrator for Full Authorisation on \"Service Layer SQL Query\" in General Authorisations, then sign in again.';

  @override
  String noPermissionForDocumentData(String document) {
    return 'SAP refused this $document for your SAP user (SAP -1: Failed to initialize object data). Your user may post it, so SAP is missing something else for this user, such as another authorisation or a licence. Ask your SAP administrator to check this user in General Authorisations and License Administration.';
  }

  @override
  String noPermissionToPost(String document) {
    return 'Your SAP user may not post a $document. Ask your SAP administrator for Full Authorisation on $document in General Authorisations.';
  }

  @override
  String get noResultsHint => 'Try another search term or filter.';

  @override
  String get justNow => 'just now';

  @override
  String minutesAgo(int minutes) {
    return '$minutes min ago';
  }

  @override
  String hoursAgo(int hours) {
    return '$hours h ago';
  }

  @override
  String get dueToday => 'due today';

  @override
  String get dueTomorrow => 'due tomorrow';

  @override
  String dueInDays(int days) {
    return 'due in $days days';
  }

  @override
  String overdueDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days overdue',
      one: '1 day overdue',
    );
    return '$_temp0';
  }

  @override
  String daysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get sectionGoodsIn => 'Goods In';

  @override
  String get sectionPicking => 'Picking';

  @override
  String get sectionGoodsOut => 'Goods Out';

  @override
  String get sectionStockMovement => 'Stock Movement';

  @override
  String get sectionInformation => 'Information';

  @override
  String get mainMenu => 'Main Menu';

  @override
  String get sectionSettings => 'Settings';

  @override
  String get dashboard => 'Dashboard';

  @override
  String get moduleGoodsReceipt => 'Goods Receipt';

  @override
  String get moduleGoodsReceiptSub => 'Receive items into a bin';

  @override
  String get moduleGoodsReceiptPo => 'GR from Order';

  @override
  String get moduleGoodsReceiptPoSub => 'Receive against purchase orders';

  @override
  String get modulePicking => 'Picking';

  @override
  String get modulePickingSub => 'Pick released pick lists';

  @override
  String get moduleDelivery => 'Delivery Note from Picklist';

  @override
  String get moduleDeliverySub => 'Deliver from picked pick lists';

  @override
  String get moduleGoodsIssue => 'Goods Issue';

  @override
  String get moduleGoodsIssueSub => 'Issue stock from a bin';

  @override
  String get moduleStockTransfer => 'Stock Transfer';

  @override
  String get moduleStockTransferSub => 'Move stock bin to bin';

  @override
  String get moduleTransferRequest => 'Stock Transfer Request';

  @override
  String get moduleTransferRequestSub => 'Request stock between warehouses';

  @override
  String get moduleTransferFromRequest => 'Stock Transfer from Picklist';

  @override
  String get moduleTransferFromRequestSub =>
      'Transfer goods picked for requests';

  @override
  String get moduleStockTake => 'Stock Take';

  @override
  String get moduleStockTakeSub => 'Count bins of inventory counts';

  @override
  String get moduleBarcodeInfo => 'Barcode Info';

  @override
  String get moduleBarcodeInfoSub => 'Identify and decode any barcode';

  @override
  String get moduleStockInfo => 'Stock Info';

  @override
  String get moduleStockInfoSub => 'Stock by warehouse, bin and batch';

  @override
  String get docPurchaseOrder => 'Purchase Order';

  @override
  String get docGoodsReceiptPo => 'Goods Receipt PO';

  @override
  String get docGoodsReceipt => 'Goods Receipt';

  @override
  String get docGoodsIssue => 'Goods Issue';

  @override
  String get docSalesOrder => 'Sales Order';

  @override
  String get docReserveInvoice => 'Reserve Invoice';

  @override
  String get docPickList => 'Pick List';

  @override
  String get docDelivery => 'Delivery';

  @override
  String get docStockTransfer => 'Inventory Transfer';

  @override
  String get docTransferRequest => 'Inventory Transfer Request';

  @override
  String get docInventoryCounting => 'Inventory Counting';

  @override
  String get objectType => 'Object';

  @override
  String get statusOpen => 'Open';

  @override
  String get statusPartiallyReceived => 'Partially received';

  @override
  String get statusReceived => 'Received';

  @override
  String get statusReleased => 'Released';

  @override
  String get statusPartiallyPicked => 'Partially picked';

  @override
  String get statusPicked => 'Picked';

  @override
  String get statusDelivered => 'Delivered';

  @override
  String get statusPartiallyTransferred => 'Partially transferred';

  @override
  String get statusClosed => 'Closed';

  @override
  String get statusInProgress => 'In progress';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get priorityHigh => 'High priority';

  @override
  String get priorityNormal => 'Normal';

  @override
  String get priorityLow => 'Low priority';

  @override
  String get mgmtNone => 'Standard';

  @override
  String get mgmtBatch => 'Batch';

  @override
  String get mgmtSerial => 'Serial';

  @override
  String get filterAll => 'All';

  @override
  String get filterOpen => 'Open';

  @override
  String get filterClosed => 'Closed';

  @override
  String get filterDue => 'Due / overdue';

  @override
  String get filterCreatedHere => 'Created here';

  @override
  String get sortDueDate => 'Due date';

  @override
  String get sortVendor => 'Vendor';

  @override
  String get sortDocNumber => 'Document number';

  @override
  String get sortItemCode => 'Item code';

  @override
  String get sortDescription => 'Description';

  @override
  String get sortQuantity => 'Quantity';

  @override
  String get sortBin => 'Bin';

  @override
  String get setupTitle => 'Server setup';

  @override
  String get setupSubtitle => 'Configure the CIT_EWS connection';

  @override
  String get welcomeTitle => 'Welcome to Hubergroup';

  @override
  String get welcomeSubtitle =>
      'Review the connection and device settings to get started.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsSubtitle => 'Server, scanner and device';

  @override
  String get settingsConnection => 'EWS connection';

  @override
  String get settingsAppearance => 'Language & appearance';

  @override
  String get settingsScanner => 'Scanner & feedback';

  @override
  String get settingsBarcode => 'Barcode processing';

  @override
  String get settingsAbout => 'About';

  @override
  String get settingsSaved => 'Settings saved';

  @override
  String get saveAndContinue => 'Save and continue';

  @override
  String get serverHost => 'Server hostname';

  @override
  String get serviceUrl => 'Service URL';

  @override
  String get sapServer => 'SAP Business One server';

  @override
  String get testConnection => 'Test connection';

  @override
  String get testingConnection => 'Testing…';

  @override
  String get latency => 'Latency';

  @override
  String get language => 'Language';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get switchToLight => 'Light theme';

  @override
  String get switchToDark => 'Dark theme';

  @override
  String get scannerWedge => 'Keyboard wedge';

  @override
  String get scannerWedgeHint =>
      'Scanner types into the focused scan field followed by Enter';

  @override
  String get scannerHoneywell => 'Honeywell';

  @override
  String get scannerHardwareHint =>
      'Built-in scanner. The side keys and F2 fire the scan engine directly – no camera.';

  @override
  String get audibleFeedback => 'Audible feedback';

  @override
  String get hapticFeedback => 'Haptic feedback';

  @override
  String get testSuccessFeedback => 'Test success';

  @override
  String get testErrorFeedback => 'Test error';

  @override
  String get barcodePrefix => 'Prefix';

  @override
  String get barcodeSuffix => 'Suffix';

  @override
  String get fnc1Replacement => 'FNC1 replacement';

  @override
  String get fnc1Hint =>
      'Character(s) your scanner sends for the GS1 FNC1 separator';

  @override
  String get parserPreview => 'Parser preview';

  @override
  String get parserPreviewHint => 'Type or paste a barcode';

  @override
  String get checkDigitOk => 'Check digit OK';

  @override
  String get checkDigitBad => 'Check digit invalid';

  @override
  String get appVersion => 'App version';

  @override
  String get serviceVersion => 'Service version';

  @override
  String get dataSource => 'Data source';

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signInSubtitle => 'Use your SAP Business One user';

  @override
  String get company => 'Company';

  @override
  String get username => 'User name';

  @override
  String get password => 'Password';

  @override
  String get rememberMe => 'Remember me';

  @override
  String get rememberMeHint =>
      'Saves user name and company. The password is never stored.';

  @override
  String get signIn => 'Sign in';

  @override
  String get signingIn => 'Signing in…';

  @override
  String get invalidCredentials => 'User name or password is incorrect.';

  @override
  String get signOut => 'Sign out';

  @override
  String get signOutTitle => 'Sign out?';

  @override
  String get signOutMessage => 'Unsaved scans in open workflows will be lost.';

  @override
  String get kpiLowStock => 'Low stock';

  @override
  String get todayActivity => 'Recent activity';

  @override
  String postingsLastHours(int hours) {
    return 'postings in the last $hours hours';
  }

  @override
  String get activityTitle => 'Activity';

  @override
  String get activitySubtitle => 'Documents posted on this device';

  @override
  String get noActivity => 'No activity yet';

  @override
  String get noActivityHint => 'Posted documents appear here.';

  @override
  String get scan => 'Scan';

  @override
  String get scanReady => 'Ready to scan';

  @override
  String get scanReadyInfo => 'Information mode – nothing is booked';

  @override
  String get scanProcessing => 'Processing…';

  @override
  String get scanHint => 'Scan or type a barcode';

  @override
  String get infoMode => 'Info';

  @override
  String get showKeyboard => 'Show keyboard';

  @override
  String get hideKeyboard => 'Hide keyboard';

  @override
  String get scannerUnavailable =>
      'Scanner not available on this device. Check the scanner type in Settings.';

  @override
  String get cameraScanTooltip => 'Scan a barcode with the camera (F2)';

  @override
  String get cameraScanHint => 'Hold 15–20 cm away · tap to focus';

  @override
  String get closeCamera => 'Close camera';

  @override
  String get torch => 'Torch';

  @override
  String get cameraPermissionDenied =>
      'Camera access is blocked. Allow the camera for this app in Android settings.';

  @override
  String get cameraUnavailable => 'The camera could not be started.';

  @override
  String get scanInformation => 'Scan information';

  @override
  String get scanOrSelect => 'Scan or select';

  @override
  String get lockLocation => 'Lock location';

  @override
  String get unlockLocation => 'Unlock location';

  @override
  String get selectSource => 'Select source';

  @override
  String get selectTarget => 'Select destination';

  @override
  String get changeSourceBin => 'Change source bin';

  @override
  String get changeBin => 'Change bin';

  @override
  String get searchBins => 'Search bins';

  @override
  String get noBinsFound => 'No bins match';

  @override
  String get binlessWarehouseHint =>
      'This warehouse has no bin locations. Stock is booked to the warehouse itself.';

  @override
  String get zoneReceiving => 'Receiving';

  @override
  String get zoneShipping => 'Shipping';

  @override
  String zoneLabel(String zone) {
    return 'Zone $zone';
  }

  @override
  String get binEmpty => 'empty';

  @override
  String binItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get fnLocation => 'Location';

  @override
  String get fnPrint => 'Print';

  @override
  String get fnScan => 'Scan';

  @override
  String get fnReview => 'Review';

  @override
  String get fnPreview => 'Preview';

  @override
  String get fnRemove => 'Remove';

  @override
  String get fnNext => 'Next';

  @override
  String get fnSave => 'Save';

  @override
  String get fnSkip => 'Skip';

  @override
  String get fnClearLine => 'Clear line';

  @override
  String get fnChangeBin => 'Bin';

  @override
  String get fnVerifyAll => 'Verify all';

  @override
  String get noticeReady => 'Ready. Scan a location or item.';

  @override
  String noticeItemAdded(String item) {
    return '$item added';
  }

  @override
  String noticeQtyIncreased(String item, String qty) {
    return '$item quantity is now $qty';
  }

  @override
  String noticeSourceSet(String location) {
    return 'Source locked: $location';
  }

  @override
  String noticeTargetSet(String location) {
    return 'Destination locked: $location';
  }

  @override
  String noticePalletAdded(String sscc, String lines) {
    return 'NVE $sscc: $lines lines added';
  }

  @override
  String noticePalletItemUnknown(String sscc, String item) {
    return 'NVE $sscc not added – item $item is not in SAP';
  }

  @override
  String noticeNveNotFound(String code) {
    return 'NVE $code is not in the SAP NVE table';
  }

  @override
  String noticeItemNotInSap(String code) {
    return 'Item $code not found in SAP';
  }

  @override
  String noticeUnknownBarcode(String code) {
    return 'Unknown barcode: $code';
  }

  @override
  String noticeBinInactive(String code) {
    return 'Bin $code is inactive in SAP – activate it in SAP Business One first';
  }

  @override
  String noticeDuplicateSerial(String serial) {
    return 'Serial $serial was already scanned or exists in stock';
  }

  @override
  String noticeDuplicateBarcode(String code) {
    return '$code was already scanned';
  }

  @override
  String get noticeScanSourceFirst =>
      'Scan or select the source location first';

  @override
  String get noticeScanTargetFirst => 'Scan or select the destination first';

  @override
  String get lineScanBin => 'Scan bin';

  @override
  String get lineScanWarehouse => 'Scan warehouse';

  @override
  String noticeScanBinFirst(String item) {
    return '$item not added – scan the bin location first, then the item';
  }

  @override
  String noticeNoItemCost(String item, String warehouse) {
    return '$item not added – it has no item cost in warehouse $warehouse. Enter a price in SAP, then scan again.';
  }

  @override
  String noticeNoUnitPrice(String item, String order) {
    return '$item not added – it has no unit price in purchase order $order. Enter the price in SAP, then scan again.';
  }

  @override
  String noticeSaveSourceBinMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: 'item $items',
    );
    return 'Source bin missing for $_temp0. Scan the source bin, then save.';
  }

  @override
  String noticeSaveTargetBinMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: 'item $items',
    );
    return 'Destination bin missing for $_temp0. Scan the destination bin, then save.';
  }

  @override
  String noticeSaveSourceWhsMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: 'item $items',
    );
    return 'Source warehouse missing for $_temp0. Scan the source warehouse, then save.';
  }

  @override
  String noticeSaveTargetWhsMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: 'item $items',
    );
    return 'Destination warehouse missing for $_temp0. Scan the destination warehouse, then save.';
  }

  @override
  String noticeSaveBatchMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: 'item $items',
    );
    return 'Batch missing for $_temp0. Enter the batch on the row, then save.';
  }

  @override
  String noticeSerialNotInSource(String serial, String location) {
    return 'Serial $serial is not stored in $location';
  }

  @override
  String noticeNotInStock(String item, String location) {
    return '$item is not in stock at $location';
  }

  @override
  String noticeInsufficientStock(String item, String available) {
    return 'Not enough $item – only $available available';
  }

  @override
  String noticeBatchRequired(String item) {
    return '$item is batch-managed – scan or enter a batch';
  }

  @override
  String noticeSerialRequired(String item) {
    return '$item is serial-managed – scan the serial number';
  }

  @override
  String noticeSerialAssigned(String serial) {
    return 'Serial $serial assigned';
  }

  @override
  String noticeLocationUnlocked(String location) {
    return 'Unlocked: $location';
  }

  @override
  String get infoScanTooltip =>
      'Info scan: tap so the next scan only shows barcode info · hold to open Barcode Info';

  @override
  String get infoScanArmed =>
      'Next scan shows barcode info only – tap to cancel';

  @override
  String noticeNotPicked(String item) {
    return '$item was not picked on this pick list';
  }

  @override
  String noticeItemNotOnDocument(String item) {
    return '$item is not part of this document';
  }

  @override
  String noticeExceedsOpen(String item, String open) {
    return '$item: only $open open';
  }

  @override
  String noticeScanSplit(String item, String qty, String count) {
    return '$item: $qty split over $count lines';
  }

  @override
  String noticeLineComplete(String item) {
    return '$item complete';
  }

  @override
  String get noticeAllComplete => 'All lines complete';

  @override
  String noticeBinConfirmed(String bin) {
    return 'Bin $bin confirmed';
  }

  @override
  String noticeWrongBin(String expected) {
    return 'Wrong location – expected $expected';
  }

  @override
  String noticeBinCounted(String bin) {
    return 'Bin $bin is already counted. To count it again, set all its counted quantities to zero in SAP Business One.';
  }

  @override
  String noticeWrongBatch(String expected) {
    return 'Wrong batch – expected $expected';
  }

  @override
  String noticeLineVerified(String item) {
    return '$item verified';
  }

  @override
  String noticeAlreadyVerified(String item) {
    return '$item is already verified';
  }

  @override
  String noticeCounted(String item, String qty) {
    return '$item counted: $qty';
  }

  @override
  String noticeUnexpectedItem(String item) {
    return '$item was not expected in this bin – added';
  }

  @override
  String noticeWrongWarehouse(String warehouse) {
    return 'Location must be in warehouse $warehouse';
  }

  @override
  String noticeNoDefaultBin(String warehouse) {
    return 'You scanned warehouse $warehouse, but no default bin is set for it in SAP B1. Scan a bin location.';
  }

  @override
  String noticeInfoResult(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'item': 'Item',
      'bin': 'Bin',
      'warehouse': 'Warehouse',
      'pallet': 'Pallet / NVE',
      'serial': 'Serial number',
      'other': 'Barcode',
    });
    return '$_temp0 identified – information only';
  }

  @override
  String noticeLineRemoved(String item) {
    return '$item removed';
  }

  @override
  String get noticeListCleared => 'List cleared';

  @override
  String get issuesBlocking => 'Resolve before posting';

  @override
  String get issuesWarnings => 'Please check';

  @override
  String get issueNoLines => 'There are no lines to post.';

  @override
  String get issueMissingSource => 'Select a source location.';

  @override
  String get issueMissingTarget => 'Select a destination.';

  @override
  String get issueMissingSourceBin => 'Select a source bin.';

  @override
  String get issueMissingTargetBin => 'Select a destination bin.';

  @override
  String get issueSameLocation => 'Source and destination must differ.';

  @override
  String issueQtyNotPositive(String item) {
    return '$item: quantity must be greater than zero.';
  }

  @override
  String issueBatchRequired(String item) {
    return '$item: batch is required.';
  }

  @override
  String issueSerialRequired(String item) {
    return '$item: serial number is required.';
  }

  @override
  String issueSerialQtyOne(String item) {
    return '$item: serial lines must have quantity 1.';
  }

  @override
  String issueDuplicateSerial(String serial) {
    return 'Serial $serial appears more than once.';
  }

  @override
  String issueInsufficientStock(String item, String available) {
    return '$item: only $available available at the source.';
  }

  @override
  String issueExceedsOpen(String item, String open) {
    return '$item: quantity exceeds the open quantity ($open).';
  }

  @override
  String issueNoUnitPrice(String item) {
    return '$item: no unit price in the purchase order – the GR from Order cannot be added.';
  }

  @override
  String issueSerialCountMismatch(String item, String count, String qty) {
    return '$item: $count serials for quantity $qty.';
  }

  @override
  String issueNotVerified(String count) {
    return '$count lines are not verified yet.';
  }

  @override
  String get issuePartialDelivery =>
      'Some lines are only partially picked – a partial delivery will be created.';

  @override
  String issueIncompleteLines(String count) {
    return '$count lines are not completely picked – the pick will be saved as partial.';
  }

  @override
  String get lines => 'Lines';

  @override
  String linesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
      zero: 'No lines',
    );
    return '$_temp0';
  }

  @override
  String linesDone(int done, int total) {
    return '$done/$total lines';
  }

  @override
  String itemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String totalUnits(String qty) {
    return '$qty units in total';
  }

  @override
  String get totalQuantity => 'Total quantity';

  @override
  String get quantity => 'Quantity';

  @override
  String get batch => 'Batch';

  @override
  String get batchHint => 'e.g. B2410-017';

  @override
  String get batchMissing => 'Batch missing';

  @override
  String get serial => 'Serial number';

  @override
  String get serialHint => 'e.g. SN-HYD3010-0101';

  @override
  String get serialMissing => 'Serial missing';

  @override
  String get addSerial => 'Add serial';

  @override
  String get expiry => 'Expiry';

  @override
  String get setExpiry => 'Set expiry date';

  @override
  String expiresOn(String date) {
    return 'Expires $date';
  }

  @override
  String get from => 'From';

  @override
  String get to => 'To';

  @override
  String get destination => 'Destination';

  @override
  String get warehouse => 'Warehouse';

  @override
  String get uom => 'Unit';

  @override
  String get itemGroup => 'Item group';

  @override
  String availableAtSource(String qty) {
    return 'Available at source: $qty';
  }

  @override
  String availableShort(String qty) {
    return 'Avail. $qty';
  }

  @override
  String get noBatchesAtSource => 'No batches at the source';

  @override
  String get noSerialsAtSource => 'No serial numbers at the source';

  @override
  String get emptyLinesTitle => 'No lines yet';

  @override
  String get emptyHintScanSource =>
      'Scan the source bin first, then the items.';

  @override
  String get emptyHintScanTarget =>
      'Scan the destination bin first, then the items.';

  @override
  String get emptyHintScanItem =>
      'Scan an item barcode, GS1 label or pallet to add lines.';

  @override
  String get clearList => 'Clear list';

  @override
  String get clearListTitle => 'Clear all lines?';

  @override
  String get clearListMessage =>
      'All scanned lines of this transaction are removed.';

  @override
  String get removeAll => 'Remove all';

  @override
  String get removeSelected => 'Remove selected row';

  @override
  String get removeAllTitle => 'Remove all rows?';

  @override
  String get removeAllMessage =>
      'Are you sure you want to remove all rows and clear the screen?';

  @override
  String get removeSelectedTitle => 'Remove selected row?';

  @override
  String removeSelectedMessage(String item) {
    return 'Are you sure you want to remove the selected row ($item)?';
  }

  @override
  String noticeRowLocationSet(String location, String item) {
    return '$location set for $item';
  }

  @override
  String noticeRowLocationMissing(String item) {
    return '$item: bin missing – scan the bin for this row';
  }

  @override
  String noticeScanRowBin(String item, String location) {
    return 'Scan the right bin for $item (now $location)';
  }

  @override
  String noticeRowsTargetSet(String location, String count) {
    return 'Destination $location set for $count rows';
  }

  @override
  String get aiContainer => 'Container';

  @override
  String get aiContainerSerial => 'Container serial no.';

  @override
  String get itemIdentifier => 'Item identifier (240)';

  @override
  String containerRemovedBy(String prefix) {
    return 'Container removed by $prefix';
  }

  @override
  String get confirmQuantity => 'Confirm quantity';

  @override
  String qtyExceedsMax(String max) {
    return 'Exceeds the maximum of $max';
  }

  @override
  String qtyMaxHint(String max) {
    return 'Maximum $max';
  }

  @override
  String get newTransferRequest => 'New request';

  @override
  String get createRequest => 'Create request';

  @override
  String get documentDetails => 'Document details';

  @override
  String get referenceDeliveryNote => 'Supplier delivery note';

  @override
  String get issueReason => 'Reason';

  @override
  String get reasonProduction => 'Production consumption';

  @override
  String get reasonScrap => 'Scrap / damage';

  @override
  String get reasonSample => 'Sample';

  @override
  String get reasonInternal => 'Internal use';

  @override
  String get reasonCorrection => 'Inventory correction';

  @override
  String dueDateValue(String date) {
    return 'Due $date';
  }

  @override
  String get remarks => 'Remarks';

  @override
  String get reviewTitle => 'Review';

  @override
  String get confirmPostTitle => 'Post document?';

  @override
  String confirmPostMessage(String document) {
    return 'The $document will be posted with the lines shown.';
  }

  @override
  String get postDocument => 'Post document';

  @override
  String get resolveIssuesFirst => 'Resolve issues first';

  @override
  String get postingInProgress => 'Posting document…';

  @override
  String get postingFailed => 'Posting failed. Please try again.';

  @override
  String get postedTitle => 'Posted successfully';

  @override
  String postedDeliveryMessage(String number) {
    return 'Delivery note No $number successfully created';
  }

  @override
  String postedPickListMessage(String number) {
    return 'Pick list No $number successfully saved';
  }

  @override
  String postedPickListPartialMessage(String number) {
    return 'Pick list No $number partially saved successfully';
  }

  @override
  String postedDocMessage(String document, String number) {
    return '$document No $number successfully created';
  }

  @override
  String get postedBy => 'User';

  @override
  String get postingDate => 'Posting date';

  @override
  String get baseDocument => 'Base document';

  @override
  String get vendor => 'Vendor';

  @override
  String get vendorRef => 'Vendor ref.';

  @override
  String get customer => 'Customer';

  @override
  String get shipTo => 'Ship to';

  @override
  String get salesOrder => 'Sales order';

  @override
  String salesOrderRef(int number) {
    return 'SO $number';
  }

  @override
  String transferRequestRef(int number) {
    return 'Request $number';
  }

  @override
  String get requester => 'Requester';

  @override
  String get documentDate => 'Document date';

  @override
  String get dueDate => 'Due date';

  @override
  String get progress => 'Progress';

  @override
  String get picker => 'Picker';

  @override
  String get selectPurchaseOrder => 'Select a purchase order';

  @override
  String get searchPurchaseOrders => 'Search vendor, PO number or item';

  @override
  String get noPurchaseOrders => 'No open purchase orders';

  @override
  String get orderLines => 'Order lines';

  @override
  String receivingNow(String qty) {
    return 'Receiving $qty';
  }

  @override
  String get previewPosting => 'Preview posting';

  @override
  String openQty(String qty) {
    return 'Open $qty';
  }

  @override
  String get ordered => 'Ordered';

  @override
  String get previouslyReceived => 'Received';

  @override
  String get open => 'Open';

  @override
  String get receiveNow => 'Receive now';

  @override
  String get receiveFullOpen => 'Receive full open quantity';

  @override
  String get resetLine => 'Reset line';

  @override
  String get selectPickList => 'Select a pick list';

  @override
  String get searchPickLists => 'Search customer, order or item';

  @override
  String get noPickLists => 'No open pick lists';

  @override
  String get noPickListsHint =>
      'All pick lists are picked. New lists appear when sales orders or transfer requests are released.';

  @override
  String get scannedRows => 'Scanned';

  @override
  String get pickLines => 'Pick lines';

  @override
  String get savePick => 'Save pick';

  @override
  String get confirmSavePick => 'Picked quantities are saved to the pick list.';

  @override
  String get scanItemHint => 'Scan the item barcode';

  @override
  String get allPickedTitle => 'Everything picked';

  @override
  String get allPickedMessage =>
      'All lines are complete. Save the pick to finish.';

  @override
  String get searchDeliveries => 'Search customer, order or invoice';

  @override
  String get noDeliveries => 'Nothing ready to deliver';

  @override
  String get noDeliveriesHint =>
      'Pick lists appear here once items have been picked.';

  @override
  String get deliveryLines => 'Delivery lines';

  @override
  String get verifyAll => 'Verify all';

  @override
  String get scanToVerify => 'Scan items to verify';

  @override
  String verifiedCount(int done, int total) {
    return '$done/$total verified';
  }

  @override
  String get reviewDelivery => 'Review delivery';

  @override
  String get postDelivery => 'Post delivery';

  @override
  String get verifyBeforePosting => 'Verify all lines before posting';

  @override
  String get partialDeliveryHint =>
      'This pick list is only partially picked. Only picked quantities will be delivered.';

  @override
  String get deliveredTitle => 'Delivered';

  @override
  String deliveredMessage(String doc) {
    return 'Delivery $doc was posted to SAP.';
  }

  @override
  String get searchRequests => 'Search requests';

  @override
  String get noRequests => 'No transfer requests';

  @override
  String get noRequestsHint =>
      'Create a request to move stock between warehouses.';

  @override
  String get createdHere => 'This device';

  @override
  String get searchPickedTransfers => 'Search pick list, request or item';

  @override
  String get noPickedTransfers => 'Nothing picked to transfer';

  @override
  String get noPickedTransfersHint =>
      'A pick list for a transfer request appears here once it has been picked and saved.';

  @override
  String get pickedItems => 'Picked items';

  @override
  String get fillAvailable => 'Fill available';

  @override
  String transferringNow(String qty) {
    return 'Transferring $qty';
  }

  @override
  String get previewTransfer => 'Preview transfer';

  @override
  String get noStock => 'No stock';

  @override
  String get noStockHint => 'This item has no stock in any warehouse.';

  @override
  String get selectCounting => 'Select an inventory count';

  @override
  String get noCountings => 'No inventory counts';

  @override
  String get binsLabel => 'Bins';

  @override
  String binsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bins',
      one: '1 bin',
    );
    return '$_temp0';
  }

  @override
  String binsCounted(int counted, int total) {
    return '$counted/$total bins counted';
  }

  @override
  String get counted => 'Counted';

  @override
  String get notCounted => 'Not counted';

  @override
  String get expected => 'Expected';

  @override
  String expectedQty(String qty) {
    return 'Expected $qty';
  }

  @override
  String varianceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count variances',
      one: '1 variance',
    );
    return '$_temp0';
  }

  @override
  String get countingCompletedHint => 'This inventory count is closed.';

  @override
  String get scanBinToCount => 'Scan a bin to start counting';

  @override
  String get binContents => 'Bin content';

  @override
  String get blindCount => 'Blind count';

  @override
  String get showExpected => 'Show expected';

  @override
  String get blindCountActive => 'Blind count – expected quantities hidden';

  @override
  String get expectedVisible => 'Expected quantities visible';

  @override
  String itemsCountedOf(int counted, int total) {
    return '$counted of $total items counted';
  }

  @override
  String get unexpected => 'Unexpected';

  @override
  String unexpectedCount(int count) {
    return '$count unexpected';
  }

  @override
  String get saveCount => 'Save count';

  @override
  String get saveCountTitle => 'Save bin count?';

  @override
  String saveCountMessage(String bin) {
    return 'All items in $bin are counted.';
  }

  @override
  String get saveCountLocks =>
      'Once saved, the bin is locked. It can only be counted again after all its counted quantities are set to zero in SAP Business One.';

  @override
  String get countZeroTitle => 'None of this item here?';

  @override
  String countZeroMessage(String item, String bin) {
    return 'Count $item in $bin as 0? If it is in the bin, cancel and scan its label.';
  }

  @override
  String get countZeroConfirm => 'Count as 0';

  @override
  String saveCountUncounted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items are not counted yet and stay open.',
      one: '1 item is not counted yet and stays open.',
    );
    return '$_temp0 Only counted items are saved.';
  }

  @override
  String countedTotal(String total) {
    return 'Total counted: $total';
  }

  @override
  String scanThisBinFirst(String bin) {
    return 'Scan bin $bin first, then its items';
  }

  @override
  String get binCountedTitle => 'Bin already counted';

  @override
  String get binPartCountedTitle => 'Part of this bin is counted';

  @override
  String binPartCountedMessage(String bin) {
    return 'The saved count of $bin is shown below. New scans are added to it, so scan only what is not counted yet.';
  }

  @override
  String get countNotSavedCounted =>
      'Someone else has counted this bin meanwhile. Your count was not saved.';

  @override
  String get recountItem => 'Re-count item';

  @override
  String get recountItemTitle => 'Re-count this item?';

  @override
  String recountItemMessage(String item, String bin) {
    return 'The count of $item in $bin is removed, so you can count it again.';
  }

  @override
  String get leaveCountTitle => 'Save this bin first?';

  @override
  String leaveCountMessage(String bin) {
    return 'The count of $bin is not saved yet.';
  }

  @override
  String get leaveUnsaved => 'Don\'t save';

  @override
  String get savedEarlier => 'Saved earlier';

  @override
  String get typedCount => 'Typed';

  @override
  String binSaved(String bin) {
    return 'Bin $bin saved';
  }

  @override
  String get barcodeInfoHint => 'Scan any barcode to identify it';

  @override
  String get barcodeInfoEmptyTitle => 'Nothing scanned yet';

  @override
  String get barcodeInfoEmptyMessage =>
      'Scan an item, GS1 label, pallet (SSCC/NVE), bin or serial number to see what it contains.';

  @override
  String get identifiedAs => 'Identified as';

  @override
  String get targetItem => 'Item';

  @override
  String get targetBin => 'Bin location';

  @override
  String get targetWarehouse => 'Warehouse';

  @override
  String get targetPallet => 'Pallet (SSCC / NVE)';

  @override
  String get targetSerial => 'Serial number';

  @override
  String get targetUnknown => 'Unknown';

  @override
  String get notInMasterData => 'Not in master data';

  @override
  String get decodedGs1 => 'Decoded GS1 data';

  @override
  String aiElementCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count application identifiers',
      one: '1 application identifier',
    );
    return '$_temp0';
  }

  @override
  String get aiSscc => 'SSCC / NVE';

  @override
  String get aiGtin => 'GTIN';

  @override
  String get aiContentGtin => 'Content GTIN';

  @override
  String get aiBatch => 'Batch / lot';

  @override
  String get aiProductionDate => 'Production date';

  @override
  String get aiBestBefore => 'Best before';

  @override
  String get aiExpiry => 'Expiry date';

  @override
  String get aiSerial => 'Serial number';

  @override
  String get aiCount => 'Count';

  @override
  String get aiNetWeight => 'Net weight (kg)';

  @override
  String get aiAdditionalId => 'Additional item ID';

  @override
  String get aiCustomerPo => 'Customer PO number';

  @override
  String get currentLocation => 'Current location';

  @override
  String get viewStockDetails => 'Stock details';

  @override
  String get palletNve => 'Pallet NVE / SSCC';

  @override
  String get boxNve => 'Box NVE / SSCC';

  @override
  String palletContents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Content · $count lines',
      one: 'Content · 1 line',
    );
    return '$_temp0';
  }

  @override
  String get locationEmpty => 'This location is empty.';

  @override
  String locationContents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items stored',
      one: '1 item stored',
    );
    return '$_temp0';
  }

  @override
  String get stockOverview => 'Stock overview';

  @override
  String get onHand => 'On hand';

  @override
  String get committed => 'Committed';

  @override
  String get available => 'Available';

  @override
  String moreLocations(int count) {
    return '+$count more locations';
  }

  @override
  String get searchItems => 'Search item code, description or GTIN';

  @override
  String get allWarehouses => 'All warehouses';

  @override
  String get noItemsFound => 'No items found';

  @override
  String lowStockCount(int count) {
    return '$count low stock';
  }

  @override
  String get locations => 'Locations';

  @override
  String get byWarehouse => 'By warehouse';

  @override
  String get reorderLevel => 'Reorder level';

  @override
  String get unitPrice => 'Unit price';

  @override
  String get shelfLife => 'Shelf life';

  @override
  String belowReorder(String qty) {
    return 'Stock is below the reorder level of $qty.';
  }

  @override
  String get sectionPrinting => 'Printing';

  @override
  String get moduleLabelPrint => 'Label Printing';

  @override
  String get moduleLabelPrintSub => 'Item labels with batch and expiry';

  @override
  String get labelPrintHint => 'Scan an item or label to fill the fields';

  @override
  String get labelData => 'Label data';

  @override
  String get labelItem => 'Item';

  @override
  String get labelSelectItem => 'Select item';

  @override
  String get labelBatchMaster => 'Batch master';

  @override
  String labelBatchMasterOf(String item) {
    return 'Batches of $item';
  }

  @override
  String get labelNoBatches =>
      'No batches of this item are in stock. Type a new batch instead.';

  @override
  String get labelNotBatchManaged => 'Not batch-managed';

  @override
  String get labelExpiryField => 'Expiry (YYMMDD)';

  @override
  String get labelExpiryInvalid => 'Enter a valid date as YYMMDD';

  @override
  String get labelPickDate => 'Pick date';

  @override
  String labelReceivedOn(String date) {
    return 'Received $date';
  }

  @override
  String get labelPrinter => 'Printer';

  @override
  String get labelSelectPrinter => 'Select printer';

  @override
  String get labelNoPrinter => 'No printer set up';

  @override
  String get labelNoPrinterHint => 'Add the printer to print labels.';

  @override
  String get labelCopies => 'Copies';

  @override
  String get labelPreview => 'Label preview';

  @override
  String get labelPreviewEmpty => 'Scan or select an item to see the label.';

  @override
  String labelPrintAction(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Print $count labels',
      one: 'Print label',
    );
    return '$_temp0';
  }

  @override
  String labelPrinted(int count, String printer) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count labels',
      one: '1 label',
    );
    return '$_temp0 sent to $printer';
  }

  @override
  String labelPrintFailed(String printer) {
    return '$printer could not be reached. Check that it is switched on and connected to the network.';
  }

  @override
  String labelPrintInterrupted(String printer) {
    return 'The connection to $printer broke while sending. Check what was printed before you print again.';
  }

  @override
  String labelLastJob(String printer, String time) {
    return 'Last print · $printer · $time';
  }

  @override
  String get labelAddPrinter => 'Add printer';

  @override
  String get labelEditPrinter => 'Edit printer';

  @override
  String get labelPrinterName => 'Name';

  @override
  String get labelPrinterHost => 'IP address or hostname';

  @override
  String get labelPrinterPort => 'Port';

  @override
  String get labelPrinterResolution => 'Resolution';

  @override
  String get labelStock => 'Labels in the printer';

  @override
  String get labelWidth => 'Width';

  @override
  String get labelHeight => 'Height';

  @override
  String labelRangeError(String min, String max) {
    return '$min to $max';
  }

  @override
  String labelPrinterReached(String address) {
    return 'Connected to $address';
  }

  @override
  String get labelRemovePrinterTitle => 'Remove printer?';

  @override
  String labelRemovePrinterMessage(String printer) {
    return '$printer is removed from this device.';
  }

  @override
  String get labelIssueItemMissing => 'Select an item first.';

  @override
  String get labelIssueItemCodeTooLong =>
      'The item code is longer than 30 characters.';

  @override
  String labelIssueBatchRequired(String item) {
    return '$item is batch-managed. Enter a batch.';
  }

  @override
  String get labelIssueBatchTooLong =>
      'The batch is longer than 20 characters.';

  @override
  String get labelIssueQtyNotPositive => 'Enter a quantity greater than 0.';

  @override
  String get labelIssueQtyNotWhole => 'The quantity must be a whole number.';

  @override
  String get labelIssueQtyTooLarge =>
      'The quantity is too large for the label.';

  @override
  String noticeLabelFilled(String item) {
    return 'Label data loaded for $item';
  }

  @override
  String get noticeScanItemLabel => 'Scan an item or an item label';

  @override
  String get ok => 'OK';

  @override
  String get connectionOk => 'Service Layer is reachable';

  @override
  String get connectionOkHint =>
      'Sign in to check the company database and user.';

  @override
  String get connectionFailed => 'Connection failed';

  @override
  String get companyDatabases => 'Company databases';

  @override
  String get companyDatabasesHint =>
      'Database names offered at sign-in, separated by commas';

  @override
  String get trustCertificate => 'Trust the server\'s self-signed certificate';

  @override
  String get trustCertificateHint =>
      'Only for this server. Turn off once a CA-signed certificate is installed.';

  @override
  String sapUnreachable(String message) {
    return 'The SAP Business One server is not reachable. $message';
  }

  @override
  String sapLoginFailed(String message) {
    return 'SAP Business One refused the sign-in: $message';
  }

  @override
  String get countNotSavedTitle => 'Count not saved correctly';

  @override
  String get postingRejectedTitle => 'SAP Business One rejected the posting';

  @override
  String get notSavedTitle => 'Not saved in SAP';

  @override
  String get notSavedMessage =>
      'SAP did not answer, and the document is not in SAP. Check the connection, then post it again.';

  @override
  String get noAnswerTitle => 'No answer from SAP';

  @override
  String get noAnswerMessage =>
      'SAP may have saved this or not. Stay on this page and post it again once the connection is back: the app looks in SAP first, so that it is not saved twice.';

  @override
  String get noAnswerCheckSapMessage =>
      'SAP may have saved this document. Look in SAP before you post it again.';

  @override
  String get savedBeforeTitle => 'The last posting is in SAP';

  @override
  String savedBeforeMessage(String document, String number) {
    return 'SAP did not answer the last posting, but saved it as $document No $number. Nothing was sent now. Its rows were taken off the list, unless they were scanned again: check what is left and post only goods that are not in that document.';
  }

  @override
  String scanLookupFailed(String message) {
    return 'Could not check the scan in SAP. Scan again. $message';
  }

  @override
  String searchLimited(int count) {
    return 'Showing the first $count. Type more to narrow the search.';
  }

  @override
  String get loadingCacheData => 'Loading cache data…';

  @override
  String get cacheDataLoaded => 'Data loaded from cache';

  @override
  String noticeScansRestored(int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scans',
      one: '1 scan',
    );
    return '$_temp0 from $time restored';
  }

  @override
  String noticeScansMisfit(int count, int misfits) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scans',
      one: '1 scan',
    );
    String _temp1 = intl.Intl.pluralLogic(
      misfits,
      locale: localeName,
      other: '$misfits no longer fit SAP: check the marked rows.',
      one: '1 no longer fits SAP: check the marked row.',
    );
    return '$_temp0 restored. $_temp1';
  }

  @override
  String noticeScansPartInSap(int count, int saved) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scans',
      one: '1 scan',
    );
    String _temp1 = intl.Intl.pluralLogic(
      saved,
      locale: localeName,
      other: '$saved were already saved in SAP.',
      one: '1 was already saved in SAP.',
    );
    return '$_temp0 restored. $_temp1';
  }

  @override
  String noticeScansInSap(int saved) {
    String _temp0 = intl.Intl.pluralLogic(
      saved,
      locale: localeName,
      other: 'All $saved paused scans are',
      one: 'The paused scan is',
    );
    return '$_temp0 already saved in SAP';
  }

  @override
  String get statusPaused => 'Paused';

  @override
  String pausedScans(int count) {
    return 'Paused · $count';
  }

  @override
  String pausedToast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scans are',
      one: '1 scan is',
    );
    return 'Paused: $_temp0 kept on this device';
  }

  @override
  String get statusNotOpenInSap => 'Not open in SAP';

  @override
  String pickOverLine(String qty) {
    return '$qty too much';
  }

  @override
  String get pickBinShort => 'Not enough in bin';

  @override
  String get pickNotInBin => 'Not in this bin';

  @override
  String get scanNotPicked => 'More than picked';

  @override
  String get scansGoneTitle => 'Lines no longer on this pick list';

  @override
  String get scansGoneMessage =>
      'SAP removed or changed the lines of these scans. They can\'t be saved and are removed here.';

  @override
  String get scansUnsureTitle => 'Are these scans in SAP?';

  @override
  String get scansUnsureMessage =>
      'SAP did not answer when they were saved, and somebody changed the same lines since. Check the pick list in SAP.';

  @override
  String get scansNotInSap => 'Not in SAP: keep them';

  @override
  String get scansAreInSap => 'In SAP: remove them here';

  @override
  String inSapNow(String qty, String total) {
    return 'SAP now: $qty of $total';
  }

  @override
  String get pausedClosedMessage =>
      'SAP has nothing left to pick on this pick list: it was completed, closed or removed, or its sales order or transfer request was changed. These scans are only on this device.';

  @override
  String get openPickList => 'Open pick list';

  @override
  String get deleteScans => 'Delete scans';

  @override
  String get noPausedLists => 'No paused pick lists';

  @override
  String get noPausedListsHint =>
      'Scans you leave a pick list with are kept on this device and shown here until they are saved in SAP.';

  @override
  String get overPickedTitle => 'Too much picked';

  @override
  String get overPickedMessage =>
      'The sales order or transfer request was lowered after these items were picked. The pick has to be corrected in SAP Business One.';

  @override
  String overPickedLine(String item, String picked, String required) {
    return '$item: $picked picked, $required needed';
  }

  @override
  String issueOverPicked(String item, String picked, String required) {
    return '$item: $picked are picked in SAP, but only $required are needed now. Correct the pick in SAP Business One.';
  }

  @override
  String get docScansGoneTitle => 'Lines no longer on this document';

  @override
  String get docScansUnsureMessage =>
      'SAP did not answer when they were posted, and somebody changed the same lines since. Check the document in SAP.';

  @override
  String openInSapNow(String qty, String total) {
    return 'Open in SAP now: $qty of $total';
  }

  @override
  String get alreadyInSap =>
      'SAP had saved this already. Nothing was sent again.';

  @override
  String get pausedOrderClosedMessage =>
      'This purchase order is not open in SAP any more: it was received in full, closed or cancelled. These scans are only on this device.';

  @override
  String get openOrder => 'Open order';

  @override
  String get pausedTransferClosedMessage =>
      'SAP has nothing left to transfer on this pick list: its goods were transferred, or the pick list or its transfer request was closed or changed. These scans are only on this device.';

  @override
  String get noPausedDocs => 'Nothing paused';

  @override
  String get noPausedDocsHint =>
      'Scans you leave a document with are kept on this device and shown here until they are posted in SAP.';

  @override
  String get leaveScansTitle => 'Leave without saving?';

  @override
  String leaveScansMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scanned lines are not in SAP yet. They',
      one: '1 scanned line is not in SAP yet. It',
    );
    return '$_temp0 will be lost if you leave now.';
  }

  @override
  String get leaveScans => 'Leave';
}

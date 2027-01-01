import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_hu.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('hu'),
  ];

  /// No description provided for @batteryLevel.
  ///
  /// In en, this message translates to:
  /// **'Battery {level}%'**
  String batteryLevel(int level);

  /// No description provided for @batteryCharging.
  ///
  /// In en, this message translates to:
  /// **'Charging · {level}%'**
  String batteryCharging(int level);

  /// No description provided for @networkWifi.
  ///
  /// In en, this message translates to:
  /// **'Connected via Wi-Fi'**
  String get networkWifi;

  /// No description provided for @networkMobile.
  ///
  /// In en, this message translates to:
  /// **'Connected via mobile data'**
  String get networkMobile;

  /// No description provided for @networkEthernet.
  ///
  /// In en, this message translates to:
  /// **'Connected via Ethernet'**
  String get networkEthernet;

  /// No description provided for @networkOther.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get networkOther;

  /// No description provided for @networkOffline.
  ///
  /// In en, this message translates to:
  /// **'No network connection'**
  String get networkOffline;

  /// No description provided for @splashTagline.
  ///
  /// In en, this message translates to:
  /// **'Warehouse operations for SAP Business One'**
  String get splashTagline;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @submit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get submit;

  /// No description provided for @review.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get review;

  /// No description provided for @post.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get post;

  /// No description provided for @max.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get max;

  /// No description provided for @menu.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get menu;

  /// No description provided for @moreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get moreActions;

  /// No description provided for @increase.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get increase;

  /// No description provided for @decrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get decrease;

  /// No description provided for @sortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get sortBy;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAll;

  /// No description provided for @fieldRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get fieldRequired;

  /// No description provided for @invalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid http(s) URL'**
  String get invalidUrl;

  /// No description provided for @errorTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorTitle;

  /// No description provided for @errorMessage.
  ///
  /// In en, this message translates to:
  /// **'The data could not be loaded. Please try again.'**
  String get errorMessage;

  /// No description provided for @noPermissionTitle.
  ///
  /// In en, this message translates to:
  /// **'No permission in SAP'**
  String get noPermissionTitle;

  /// No description provided for @noPermissionMessage.
  ///
  /// In en, this message translates to:
  /// **'Your SAP user is not authorised for this. Ask your SAP administrator to grant it in General Authorisations.'**
  String get noPermissionMessage;

  /// No description provided for @noStockRight.
  ///
  /// In en, this message translates to:
  /// **'Stock can\'t be checked. Ask your SAP administrator for Full Authorisation on \"Service Layer SQL Query\" in General Authorisations, then sign in again.'**
  String get noStockRight;

  /// No description provided for @noPermissionForDocumentData.
  ///
  /// In en, this message translates to:
  /// **'SAP refused this {document} for your SAP user (SAP -1: Failed to initialize object data). Your user may post it, so SAP is missing something else for this user, such as another authorisation or a licence. Ask your SAP administrator to check this user in General Authorisations and License Administration.'**
  String noPermissionForDocumentData(String document);

  /// No description provided for @noPermissionToPost.
  ///
  /// In en, this message translates to:
  /// **'Your SAP user may not post a {document}. Ask your SAP administrator for Full Authorisation on {document} in General Authorisations.'**
  String noPermissionToPost(String document);

  /// No description provided for @noResultsHint.
  ///
  /// In en, this message translates to:
  /// **'Try another search term or filter.'**
  String get noResultsHint;

  /// No description provided for @justNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get justNow;

  /// No description provided for @minutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min ago'**
  String minutesAgo(int minutes);

  /// No description provided for @hoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{hours} h ago'**
  String hoursAgo(int hours);

  /// No description provided for @dueToday.
  ///
  /// In en, this message translates to:
  /// **'due today'**
  String get dueToday;

  /// No description provided for @dueTomorrow.
  ///
  /// In en, this message translates to:
  /// **'due tomorrow'**
  String get dueTomorrow;

  /// No description provided for @dueInDays.
  ///
  /// In en, this message translates to:
  /// **'due in {days} days'**
  String dueInDays(int days);

  /// No description provided for @overdueDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day overdue} other{{days} days overdue}}'**
  String overdueDays(int days);

  /// No description provided for @daysCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String daysCount(int count);

  /// No description provided for @sectionGoodsIn.
  ///
  /// In en, this message translates to:
  /// **'Goods In'**
  String get sectionGoodsIn;

  /// No description provided for @sectionPicking.
  ///
  /// In en, this message translates to:
  /// **'Picking'**
  String get sectionPicking;

  /// No description provided for @sectionGoodsOut.
  ///
  /// In en, this message translates to:
  /// **'Goods Out'**
  String get sectionGoodsOut;

  /// No description provided for @sectionStockMovement.
  ///
  /// In en, this message translates to:
  /// **'Stock Movement'**
  String get sectionStockMovement;

  /// No description provided for @sectionInformation.
  ///
  /// In en, this message translates to:
  /// **'Information'**
  String get sectionInformation;

  /// No description provided for @mainMenu.
  ///
  /// In en, this message translates to:
  /// **'Main Menu'**
  String get mainMenu;

  /// No description provided for @sectionSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get sectionSettings;

  /// No description provided for @dashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get dashboard;

  /// No description provided for @moduleGoodsReceipt.
  ///
  /// In en, this message translates to:
  /// **'Goods Receipt'**
  String get moduleGoodsReceipt;

  /// No description provided for @moduleGoodsReceiptSub.
  ///
  /// In en, this message translates to:
  /// **'Receive items into a bin'**
  String get moduleGoodsReceiptSub;

  /// No description provided for @moduleGoodsReceiptPo.
  ///
  /// In en, this message translates to:
  /// **'GR from Order'**
  String get moduleGoodsReceiptPo;

  /// No description provided for @moduleGoodsReceiptPoSub.
  ///
  /// In en, this message translates to:
  /// **'Receive against purchase orders'**
  String get moduleGoodsReceiptPoSub;

  /// No description provided for @modulePicking.
  ///
  /// In en, this message translates to:
  /// **'Picking'**
  String get modulePicking;

  /// No description provided for @modulePickingSub.
  ///
  /// In en, this message translates to:
  /// **'Pick released pick lists'**
  String get modulePickingSub;

  /// No description provided for @moduleDelivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery Note from Picklist'**
  String get moduleDelivery;

  /// No description provided for @moduleDeliverySub.
  ///
  /// In en, this message translates to:
  /// **'Deliver from picked pick lists'**
  String get moduleDeliverySub;

  /// No description provided for @moduleGoodsIssue.
  ///
  /// In en, this message translates to:
  /// **'Goods Issue'**
  String get moduleGoodsIssue;

  /// No description provided for @moduleGoodsIssueSub.
  ///
  /// In en, this message translates to:
  /// **'Issue stock from a bin'**
  String get moduleGoodsIssueSub;

  /// No description provided for @moduleStockTransfer.
  ///
  /// In en, this message translates to:
  /// **'Stock Transfer'**
  String get moduleStockTransfer;

  /// No description provided for @moduleStockTransferSub.
  ///
  /// In en, this message translates to:
  /// **'Move stock bin to bin'**
  String get moduleStockTransferSub;

  /// No description provided for @moduleTransferRequest.
  ///
  /// In en, this message translates to:
  /// **'Stock Transfer Request'**
  String get moduleTransferRequest;

  /// No description provided for @moduleTransferRequestSub.
  ///
  /// In en, this message translates to:
  /// **'Request stock between warehouses'**
  String get moduleTransferRequestSub;

  /// No description provided for @moduleTransferFromRequest.
  ///
  /// In en, this message translates to:
  /// **'Stock Transfer from Picklist'**
  String get moduleTransferFromRequest;

  /// No description provided for @moduleTransferFromRequestSub.
  ///
  /// In en, this message translates to:
  /// **'Transfer goods picked for requests'**
  String get moduleTransferFromRequestSub;

  /// No description provided for @moduleStockTake.
  ///
  /// In en, this message translates to:
  /// **'Stock Take'**
  String get moduleStockTake;

  /// No description provided for @moduleStockTakeSub.
  ///
  /// In en, this message translates to:
  /// **'Count bins of inventory counts'**
  String get moduleStockTakeSub;

  /// No description provided for @moduleBarcodeInfo.
  ///
  /// In en, this message translates to:
  /// **'Barcode Info'**
  String get moduleBarcodeInfo;

  /// No description provided for @moduleBarcodeInfoSub.
  ///
  /// In en, this message translates to:
  /// **'Identify and decode any barcode'**
  String get moduleBarcodeInfoSub;

  /// No description provided for @moduleStockInfo.
  ///
  /// In en, this message translates to:
  /// **'Stock Info'**
  String get moduleStockInfo;

  /// No description provided for @moduleStockInfoSub.
  ///
  /// In en, this message translates to:
  /// **'Stock by warehouse, bin and batch'**
  String get moduleStockInfoSub;

  /// No description provided for @docPurchaseOrder.
  ///
  /// In en, this message translates to:
  /// **'Purchase Order'**
  String get docPurchaseOrder;

  /// No description provided for @docGoodsReceiptPo.
  ///
  /// In en, this message translates to:
  /// **'Goods Receipt PO'**
  String get docGoodsReceiptPo;

  /// No description provided for @docGoodsReceipt.
  ///
  /// In en, this message translates to:
  /// **'Goods Receipt'**
  String get docGoodsReceipt;

  /// No description provided for @docGoodsIssue.
  ///
  /// In en, this message translates to:
  /// **'Goods Issue'**
  String get docGoodsIssue;

  /// No description provided for @docSalesOrder.
  ///
  /// In en, this message translates to:
  /// **'Sales Order'**
  String get docSalesOrder;

  /// No description provided for @docReserveInvoice.
  ///
  /// In en, this message translates to:
  /// **'Reserve Invoice'**
  String get docReserveInvoice;

  /// No description provided for @docPickList.
  ///
  /// In en, this message translates to:
  /// **'Pick List'**
  String get docPickList;

  /// No description provided for @docDelivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get docDelivery;

  /// No description provided for @docStockTransfer.
  ///
  /// In en, this message translates to:
  /// **'Inventory Transfer'**
  String get docStockTransfer;

  /// No description provided for @docTransferRequest.
  ///
  /// In en, this message translates to:
  /// **'Inventory Transfer Request'**
  String get docTransferRequest;

  /// No description provided for @docInventoryCounting.
  ///
  /// In en, this message translates to:
  /// **'Inventory Counting'**
  String get docInventoryCounting;

  /// No description provided for @objectType.
  ///
  /// In en, this message translates to:
  /// **'Object'**
  String get objectType;

  /// No description provided for @statusOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get statusOpen;

  /// No description provided for @statusPartiallyReceived.
  ///
  /// In en, this message translates to:
  /// **'Partially received'**
  String get statusPartiallyReceived;

  /// No description provided for @statusReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get statusReceived;

  /// No description provided for @statusReleased.
  ///
  /// In en, this message translates to:
  /// **'Released'**
  String get statusReleased;

  /// No description provided for @statusPartiallyPicked.
  ///
  /// In en, this message translates to:
  /// **'Partially picked'**
  String get statusPartiallyPicked;

  /// No description provided for @statusPicked.
  ///
  /// In en, this message translates to:
  /// **'Picked'**
  String get statusPicked;

  /// No description provided for @statusDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get statusDelivered;

  /// No description provided for @statusPartiallyTransferred.
  ///
  /// In en, this message translates to:
  /// **'Partially transferred'**
  String get statusPartiallyTransferred;

  /// No description provided for @statusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get statusClosed;

  /// No description provided for @statusInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get statusInProgress;

  /// No description provided for @statusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get statusCompleted;

  /// No description provided for @priorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High priority'**
  String get priorityHigh;

  /// No description provided for @priorityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get priorityNormal;

  /// No description provided for @priorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low priority'**
  String get priorityLow;

  /// No description provided for @mgmtNone.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get mgmtNone;

  /// No description provided for @mgmtBatch.
  ///
  /// In en, this message translates to:
  /// **'Batch'**
  String get mgmtBatch;

  /// No description provided for @mgmtSerial.
  ///
  /// In en, this message translates to:
  /// **'Serial'**
  String get mgmtSerial;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get filterOpen;

  /// No description provided for @filterClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get filterClosed;

  /// No description provided for @filterDue.
  ///
  /// In en, this message translates to:
  /// **'Due / overdue'**
  String get filterDue;

  /// No description provided for @filterCreatedHere.
  ///
  /// In en, this message translates to:
  /// **'Created here'**
  String get filterCreatedHere;

  /// No description provided for @sortDueDate.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get sortDueDate;

  /// No description provided for @sortVendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor'**
  String get sortVendor;

  /// No description provided for @sortDocNumber.
  ///
  /// In en, this message translates to:
  /// **'Document number'**
  String get sortDocNumber;

  /// No description provided for @sortItemCode.
  ///
  /// In en, this message translates to:
  /// **'Item code'**
  String get sortItemCode;

  /// No description provided for @sortDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get sortDescription;

  /// No description provided for @sortQuantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get sortQuantity;

  /// No description provided for @sortBin.
  ///
  /// In en, this message translates to:
  /// **'Bin'**
  String get sortBin;

  /// No description provided for @setupTitle.
  ///
  /// In en, this message translates to:
  /// **'Server setup'**
  String get setupTitle;

  /// No description provided for @setupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Configure the CIT_EWS connection'**
  String get setupSubtitle;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Hubergroup'**
  String get welcomeTitle;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Review the connection and device settings to get started.'**
  String get welcomeSubtitle;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Server, scanner and device'**
  String get settingsSubtitle;

  /// No description provided for @settingsConnection.
  ///
  /// In en, this message translates to:
  /// **'EWS connection'**
  String get settingsConnection;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Language & appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsScanner.
  ///
  /// In en, this message translates to:
  /// **'Scanner & feedback'**
  String get settingsScanner;

  /// No description provided for @settingsBarcode.
  ///
  /// In en, this message translates to:
  /// **'Barcode processing'**
  String get settingsBarcode;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @settingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Settings saved'**
  String get settingsSaved;

  /// No description provided for @saveAndContinue.
  ///
  /// In en, this message translates to:
  /// **'Save and continue'**
  String get saveAndContinue;

  /// No description provided for @serverHost.
  ///
  /// In en, this message translates to:
  /// **'Server hostname'**
  String get serverHost;

  /// No description provided for @serviceUrl.
  ///
  /// In en, this message translates to:
  /// **'Service URL'**
  String get serviceUrl;

  /// No description provided for @sapServer.
  ///
  /// In en, this message translates to:
  /// **'SAP Business One server'**
  String get sapServer;

  /// No description provided for @testConnection.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get testConnection;

  /// No description provided for @testingConnection.
  ///
  /// In en, this message translates to:
  /// **'Testing…'**
  String get testingConnection;

  /// No description provided for @latency.
  ///
  /// In en, this message translates to:
  /// **'Latency'**
  String get latency;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @switchToLight.
  ///
  /// In en, this message translates to:
  /// **'Light theme'**
  String get switchToLight;

  /// No description provided for @switchToDark.
  ///
  /// In en, this message translates to:
  /// **'Dark theme'**
  String get switchToDark;

  /// No description provided for @scannerWedge.
  ///
  /// In en, this message translates to:
  /// **'Keyboard wedge'**
  String get scannerWedge;

  /// No description provided for @scannerWedgeHint.
  ///
  /// In en, this message translates to:
  /// **'Scanner types into the focused scan field followed by Enter'**
  String get scannerWedgeHint;

  /// No description provided for @scannerHoneywell.
  ///
  /// In en, this message translates to:
  /// **'Honeywell'**
  String get scannerHoneywell;

  /// No description provided for @scannerHardwareHint.
  ///
  /// In en, this message translates to:
  /// **'Built-in scanner. The side keys and F2 fire the scan engine directly – no camera.'**
  String get scannerHardwareHint;

  /// No description provided for @audibleFeedback.
  ///
  /// In en, this message translates to:
  /// **'Audible feedback'**
  String get audibleFeedback;

  /// No description provided for @hapticFeedback.
  ///
  /// In en, this message translates to:
  /// **'Haptic feedback'**
  String get hapticFeedback;

  /// No description provided for @testSuccessFeedback.
  ///
  /// In en, this message translates to:
  /// **'Test success'**
  String get testSuccessFeedback;

  /// No description provided for @testErrorFeedback.
  ///
  /// In en, this message translates to:
  /// **'Test error'**
  String get testErrorFeedback;

  /// No description provided for @barcodePrefix.
  ///
  /// In en, this message translates to:
  /// **'Prefix'**
  String get barcodePrefix;

  /// No description provided for @barcodeSuffix.
  ///
  /// In en, this message translates to:
  /// **'Suffix'**
  String get barcodeSuffix;

  /// No description provided for @fnc1Replacement.
  ///
  /// In en, this message translates to:
  /// **'FNC1 replacement'**
  String get fnc1Replacement;

  /// No description provided for @fnc1Hint.
  ///
  /// In en, this message translates to:
  /// **'Character(s) your scanner sends for the GS1 FNC1 separator'**
  String get fnc1Hint;

  /// No description provided for @parserPreview.
  ///
  /// In en, this message translates to:
  /// **'Parser preview'**
  String get parserPreview;

  /// No description provided for @parserPreviewHint.
  ///
  /// In en, this message translates to:
  /// **'Type or paste a barcode'**
  String get parserPreviewHint;

  /// No description provided for @checkDigitOk.
  ///
  /// In en, this message translates to:
  /// **'Check digit OK'**
  String get checkDigitOk;

  /// No description provided for @checkDigitBad.
  ///
  /// In en, this message translates to:
  /// **'Check digit invalid'**
  String get checkDigitBad;

  /// No description provided for @appVersion.
  ///
  /// In en, this message translates to:
  /// **'App version'**
  String get appVersion;

  /// No description provided for @serviceVersion.
  ///
  /// In en, this message translates to:
  /// **'Service version'**
  String get serviceVersion;

  /// No description provided for @dataSource.
  ///
  /// In en, this message translates to:
  /// **'Data source'**
  String get dataSource;

  /// No description provided for @signInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInTitle;

  /// No description provided for @signInSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use your SAP Business One user'**
  String get signInSubtitle;

  /// No description provided for @company.
  ///
  /// In en, this message translates to:
  /// **'Company'**
  String get company;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'User name'**
  String get username;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @rememberMe.
  ///
  /// In en, this message translates to:
  /// **'Remember me'**
  String get rememberMe;

  /// No description provided for @rememberMeHint.
  ///
  /// In en, this message translates to:
  /// **'Saves user name and company. The password is never stored.'**
  String get rememberMeHint;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @signingIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in…'**
  String get signingIn;

  /// No description provided for @invalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'User name or password is incorrect.'**
  String get invalidCredentials;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @signOutTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get signOutTitle;

  /// No description provided for @signOutMessage.
  ///
  /// In en, this message translates to:
  /// **'Unsaved scans in open workflows will be lost.'**
  String get signOutMessage;

  /// No description provided for @kpiLowStock.
  ///
  /// In en, this message translates to:
  /// **'Low stock'**
  String get kpiLowStock;

  /// No description provided for @todayActivity.
  ///
  /// In en, this message translates to:
  /// **'Recent activity'**
  String get todayActivity;

  /// No description provided for @postingsLastHours.
  ///
  /// In en, this message translates to:
  /// **'postings in the last {hours} hours'**
  String postingsLastHours(int hours);

  /// No description provided for @activityTitle.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activityTitle;

  /// No description provided for @activitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Documents posted on this device'**
  String get activitySubtitle;

  /// No description provided for @noActivity.
  ///
  /// In en, this message translates to:
  /// **'No activity yet'**
  String get noActivity;

  /// No description provided for @noActivityHint.
  ///
  /// In en, this message translates to:
  /// **'Posted documents appear here.'**
  String get noActivityHint;

  /// No description provided for @scan.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get scan;

  /// No description provided for @scanReady.
  ///
  /// In en, this message translates to:
  /// **'Ready to scan'**
  String get scanReady;

  /// No description provided for @scanReadyInfo.
  ///
  /// In en, this message translates to:
  /// **'Information mode – nothing is booked'**
  String get scanReadyInfo;

  /// No description provided for @scanProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get scanProcessing;

  /// No description provided for @scanHint.
  ///
  /// In en, this message translates to:
  /// **'Scan or type a barcode'**
  String get scanHint;

  /// No description provided for @infoMode.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get infoMode;

  /// No description provided for @showKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Show keyboard'**
  String get showKeyboard;

  /// No description provided for @hideKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Hide keyboard'**
  String get hideKeyboard;

  /// No description provided for @scannerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Scanner not available on this device. Check the scanner type in Settings.'**
  String get scannerUnavailable;

  /// No description provided for @cameraScanTooltip.
  ///
  /// In en, this message translates to:
  /// **'Scan a barcode with the camera (F2)'**
  String get cameraScanTooltip;

  /// No description provided for @cameraScanHint.
  ///
  /// In en, this message translates to:
  /// **'Hold 15–20 cm away · tap to focus'**
  String get cameraScanHint;

  /// No description provided for @closeCamera.
  ///
  /// In en, this message translates to:
  /// **'Close camera'**
  String get closeCamera;

  /// No description provided for @torch.
  ///
  /// In en, this message translates to:
  /// **'Torch'**
  String get torch;

  /// No description provided for @cameraPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is blocked. Allow the camera for this app in Android settings.'**
  String get cameraPermissionDenied;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The camera could not be started.'**
  String get cameraUnavailable;

  /// No description provided for @scanInformation.
  ///
  /// In en, this message translates to:
  /// **'Scan information'**
  String get scanInformation;

  /// No description provided for @scanOrSelect.
  ///
  /// In en, this message translates to:
  /// **'Scan or select'**
  String get scanOrSelect;

  /// No description provided for @lockLocation.
  ///
  /// In en, this message translates to:
  /// **'Lock location'**
  String get lockLocation;

  /// No description provided for @unlockLocation.
  ///
  /// In en, this message translates to:
  /// **'Unlock location'**
  String get unlockLocation;

  /// No description provided for @selectSource.
  ///
  /// In en, this message translates to:
  /// **'Select source'**
  String get selectSource;

  /// No description provided for @selectTarget.
  ///
  /// In en, this message translates to:
  /// **'Select destination'**
  String get selectTarget;

  /// No description provided for @changeSourceBin.
  ///
  /// In en, this message translates to:
  /// **'Change source bin'**
  String get changeSourceBin;

  /// No description provided for @changeBin.
  ///
  /// In en, this message translates to:
  /// **'Change bin'**
  String get changeBin;

  /// No description provided for @searchBins.
  ///
  /// In en, this message translates to:
  /// **'Search bins'**
  String get searchBins;

  /// No description provided for @noBinsFound.
  ///
  /// In en, this message translates to:
  /// **'No bins match'**
  String get noBinsFound;

  /// No description provided for @binlessWarehouseHint.
  ///
  /// In en, this message translates to:
  /// **'This warehouse has no bin locations. Stock is booked to the warehouse itself.'**
  String get binlessWarehouseHint;

  /// No description provided for @zoneReceiving.
  ///
  /// In en, this message translates to:
  /// **'Receiving'**
  String get zoneReceiving;

  /// No description provided for @zoneShipping.
  ///
  /// In en, this message translates to:
  /// **'Shipping'**
  String get zoneShipping;

  /// No description provided for @zoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Zone {zone}'**
  String zoneLabel(String zone);

  /// No description provided for @binEmpty.
  ///
  /// In en, this message translates to:
  /// **'empty'**
  String get binEmpty;

  /// No description provided for @binItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String binItems(int count);

  /// No description provided for @fnLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get fnLocation;

  /// No description provided for @fnPrint.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get fnPrint;

  /// No description provided for @fnScan.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get fnScan;

  /// No description provided for @fnReview.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get fnReview;

  /// No description provided for @fnPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get fnPreview;

  /// No description provided for @fnRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get fnRemove;

  /// No description provided for @fnNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get fnNext;

  /// No description provided for @fnSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get fnSave;

  /// No description provided for @fnSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get fnSkip;

  /// No description provided for @fnClearLine.
  ///
  /// In en, this message translates to:
  /// **'Clear line'**
  String get fnClearLine;

  /// No description provided for @fnChangeBin.
  ///
  /// In en, this message translates to:
  /// **'Bin'**
  String get fnChangeBin;

  /// No description provided for @fnVerifyAll.
  ///
  /// In en, this message translates to:
  /// **'Verify all'**
  String get fnVerifyAll;

  /// No description provided for @noticeReady.
  ///
  /// In en, this message translates to:
  /// **'Ready. Scan a location or item.'**
  String get noticeReady;

  /// No description provided for @noticeItemAdded.
  ///
  /// In en, this message translates to:
  /// **'{item} added'**
  String noticeItemAdded(String item);

  /// No description provided for @noticeQtyIncreased.
  ///
  /// In en, this message translates to:
  /// **'{item} quantity is now {qty}'**
  String noticeQtyIncreased(String item, String qty);

  /// No description provided for @noticeSourceSet.
  ///
  /// In en, this message translates to:
  /// **'Source locked: {location}'**
  String noticeSourceSet(String location);

  /// No description provided for @noticeTargetSet.
  ///
  /// In en, this message translates to:
  /// **'Destination locked: {location}'**
  String noticeTargetSet(String location);

  /// No description provided for @noticePalletAdded.
  ///
  /// In en, this message translates to:
  /// **'NVE {sscc}: {lines} lines added'**
  String noticePalletAdded(String sscc, String lines);

  /// No description provided for @noticePalletItemUnknown.
  ///
  /// In en, this message translates to:
  /// **'NVE {sscc} not added – item {item} is not in SAP'**
  String noticePalletItemUnknown(String sscc, String item);

  /// No description provided for @noticeNveNotFound.
  ///
  /// In en, this message translates to:
  /// **'NVE {code} is not in the SAP NVE table'**
  String noticeNveNotFound(String code);

  /// No description provided for @noticeItemNotInSap.
  ///
  /// In en, this message translates to:
  /// **'Item {code} not found in SAP'**
  String noticeItemNotInSap(String code);

  /// No description provided for @noticeUnknownBarcode.
  ///
  /// In en, this message translates to:
  /// **'Unknown barcode: {code}'**
  String noticeUnknownBarcode(String code);

  /// No description provided for @noticeBinInactive.
  ///
  /// In en, this message translates to:
  /// **'Bin {code} is inactive in SAP – activate it in SAP Business One first'**
  String noticeBinInactive(String code);

  /// No description provided for @noticeDuplicateSerial.
  ///
  /// In en, this message translates to:
  /// **'Serial {serial} was already scanned or exists in stock'**
  String noticeDuplicateSerial(String serial);

  /// No description provided for @noticeDuplicateBarcode.
  ///
  /// In en, this message translates to:
  /// **'{code} was already scanned'**
  String noticeDuplicateBarcode(String code);

  /// No description provided for @noticeScanSourceFirst.
  ///
  /// In en, this message translates to:
  /// **'Scan or select the source location first'**
  String get noticeScanSourceFirst;

  /// No description provided for @noticeScanTargetFirst.
  ///
  /// In en, this message translates to:
  /// **'Scan or select the destination first'**
  String get noticeScanTargetFirst;

  /// No description provided for @lineScanBin.
  ///
  /// In en, this message translates to:
  /// **'Scan bin'**
  String get lineScanBin;

  /// No description provided for @lineScanWarehouse.
  ///
  /// In en, this message translates to:
  /// **'Scan warehouse'**
  String get lineScanWarehouse;

  /// No description provided for @noticeScanBinFirst.
  ///
  /// In en, this message translates to:
  /// **'{item} not added – scan the bin location first, then the item'**
  String noticeScanBinFirst(String item);

  /// No description provided for @noticeNoItemCost.
  ///
  /// In en, this message translates to:
  /// **'{item} not added – it has no item cost in warehouse {warehouse}. Enter a price in SAP, then scan again.'**
  String noticeNoItemCost(String item, String warehouse);

  /// No description provided for @noticeNoUnitPrice.
  ///
  /// In en, this message translates to:
  /// **'{item} not added – it has no unit price in purchase order {order}. Enter the price in SAP, then scan again.'**
  String noticeNoUnitPrice(String item, String order);

  /// No description provided for @noticeSaveSourceBinMissing.
  ///
  /// In en, this message translates to:
  /// **'Source bin missing for {count, plural, =1{item {items}} other{{count} items}}. Scan the source bin, then save.'**
  String noticeSaveSourceBinMissing(int count, String items);

  /// No description provided for @noticeSaveTargetBinMissing.
  ///
  /// In en, this message translates to:
  /// **'Destination bin missing for {count, plural, =1{item {items}} other{{count} items}}. Scan the destination bin, then save.'**
  String noticeSaveTargetBinMissing(int count, String items);

  /// No description provided for @noticeSaveSourceWhsMissing.
  ///
  /// In en, this message translates to:
  /// **'Source warehouse missing for {count, plural, =1{item {items}} other{{count} items}}. Scan the source warehouse, then save.'**
  String noticeSaveSourceWhsMissing(int count, String items);

  /// No description provided for @noticeSaveTargetWhsMissing.
  ///
  /// In en, this message translates to:
  /// **'Destination warehouse missing for {count, plural, =1{item {items}} other{{count} items}}. Scan the destination warehouse, then save.'**
  String noticeSaveTargetWhsMissing(int count, String items);

  /// No description provided for @noticeSaveBatchMissing.
  ///
  /// In en, this message translates to:
  /// **'Batch missing for {count, plural, =1{item {items}} other{{count} items}}. Enter the batch on the row, then save.'**
  String noticeSaveBatchMissing(int count, String items);

  /// No description provided for @noticeSerialNotInSource.
  ///
  /// In en, this message translates to:
  /// **'Serial {serial} is not stored in {location}'**
  String noticeSerialNotInSource(String serial, String location);

  /// No description provided for @noticeNotInStock.
  ///
  /// In en, this message translates to:
  /// **'{item} is not in stock at {location}'**
  String noticeNotInStock(String item, String location);

  /// No description provided for @noticeInsufficientStock.
  ///
  /// In en, this message translates to:
  /// **'Not enough {item} – only {available} available'**
  String noticeInsufficientStock(String item, String available);

  /// No description provided for @noticeBatchRequired.
  ///
  /// In en, this message translates to:
  /// **'{item} is batch-managed – scan or enter a batch'**
  String noticeBatchRequired(String item);

  /// No description provided for @noticeSerialRequired.
  ///
  /// In en, this message translates to:
  /// **'{item} is serial-managed – scan the serial number'**
  String noticeSerialRequired(String item);

  /// No description provided for @noticeSerialAssigned.
  ///
  /// In en, this message translates to:
  /// **'Serial {serial} assigned'**
  String noticeSerialAssigned(String serial);

  /// No description provided for @noticeLocationUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Unlocked: {location}'**
  String noticeLocationUnlocked(String location);

  /// No description provided for @infoScanTooltip.
  ///
  /// In en, this message translates to:
  /// **'Info scan: tap so the next scan only shows barcode info · hold to open Barcode Info'**
  String get infoScanTooltip;

  /// No description provided for @infoScanArmed.
  ///
  /// In en, this message translates to:
  /// **'Next scan shows barcode info only – tap to cancel'**
  String get infoScanArmed;

  /// No description provided for @noticeNotPicked.
  ///
  /// In en, this message translates to:
  /// **'{item} was not picked on this pick list'**
  String noticeNotPicked(String item);

  /// No description provided for @noticeItemNotOnDocument.
  ///
  /// In en, this message translates to:
  /// **'{item} is not part of this document'**
  String noticeItemNotOnDocument(String item);

  /// No description provided for @noticeExceedsOpen.
  ///
  /// In en, this message translates to:
  /// **'{item}: only {open} open'**
  String noticeExceedsOpen(String item, String open);

  /// No description provided for @noticeScanSplit.
  ///
  /// In en, this message translates to:
  /// **'{item}: {qty} split over {count} lines'**
  String noticeScanSplit(String item, String qty, String count);

  /// No description provided for @noticeLineComplete.
  ///
  /// In en, this message translates to:
  /// **'{item} complete'**
  String noticeLineComplete(String item);

  /// No description provided for @noticeAllComplete.
  ///
  /// In en, this message translates to:
  /// **'All lines complete'**
  String get noticeAllComplete;

  /// No description provided for @noticeBinConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Bin {bin} confirmed'**
  String noticeBinConfirmed(String bin);

  /// No description provided for @noticeWrongBin.
  ///
  /// In en, this message translates to:
  /// **'Wrong location – expected {expected}'**
  String noticeWrongBin(String expected);

  /// No description provided for @noticeBinCounted.
  ///
  /// In en, this message translates to:
  /// **'Bin {bin} is already counted. To count it again, set all its counted quantities to zero in SAP Business One.'**
  String noticeBinCounted(String bin);

  /// No description provided for @noticeWrongBatch.
  ///
  /// In en, this message translates to:
  /// **'Wrong batch – expected {expected}'**
  String noticeWrongBatch(String expected);

  /// No description provided for @noticeLineVerified.
  ///
  /// In en, this message translates to:
  /// **'{item} verified'**
  String noticeLineVerified(String item);

  /// No description provided for @noticeAlreadyVerified.
  ///
  /// In en, this message translates to:
  /// **'{item} is already verified'**
  String noticeAlreadyVerified(String item);

  /// No description provided for @noticeCounted.
  ///
  /// In en, this message translates to:
  /// **'{item} counted: {qty}'**
  String noticeCounted(String item, String qty);

  /// No description provided for @noticeUnexpectedItem.
  ///
  /// In en, this message translates to:
  /// **'{item} was not expected in this bin – added'**
  String noticeUnexpectedItem(String item);

  /// No description provided for @noticeWrongWarehouse.
  ///
  /// In en, this message translates to:
  /// **'Location must be in warehouse {warehouse}'**
  String noticeWrongWarehouse(String warehouse);

  /// No description provided for @noticeNoDefaultBin.
  ///
  /// In en, this message translates to:
  /// **'You scanned warehouse {warehouse}, but no default bin is set for it in SAP B1. Scan a bin location.'**
  String noticeNoDefaultBin(String warehouse);

  /// No description provided for @noticeInfoResult.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, item{Item} bin{Bin} warehouse{Warehouse} pallet{Pallet / NVE} serial{Serial number} other{Barcode}} identified – information only'**
  String noticeInfoResult(String kind);

  /// No description provided for @noticeLineRemoved.
  ///
  /// In en, this message translates to:
  /// **'{item} removed'**
  String noticeLineRemoved(String item);

  /// No description provided for @noticeListCleared.
  ///
  /// In en, this message translates to:
  /// **'List cleared'**
  String get noticeListCleared;

  /// No description provided for @issuesBlocking.
  ///
  /// In en, this message translates to:
  /// **'Resolve before posting'**
  String get issuesBlocking;

  /// No description provided for @issuesWarnings.
  ///
  /// In en, this message translates to:
  /// **'Please check'**
  String get issuesWarnings;

  /// No description provided for @issueNoLines.
  ///
  /// In en, this message translates to:
  /// **'There are no lines to post.'**
  String get issueNoLines;

  /// No description provided for @issueMissingSource.
  ///
  /// In en, this message translates to:
  /// **'Select a source location.'**
  String get issueMissingSource;

  /// No description provided for @issueMissingTarget.
  ///
  /// In en, this message translates to:
  /// **'Select a destination.'**
  String get issueMissingTarget;

  /// No description provided for @issueMissingSourceBin.
  ///
  /// In en, this message translates to:
  /// **'Select a source bin.'**
  String get issueMissingSourceBin;

  /// No description provided for @issueMissingTargetBin.
  ///
  /// In en, this message translates to:
  /// **'Select a destination bin.'**
  String get issueMissingTargetBin;

  /// No description provided for @issueSameLocation.
  ///
  /// In en, this message translates to:
  /// **'Source and destination must differ.'**
  String get issueSameLocation;

  /// No description provided for @issueQtyNotPositive.
  ///
  /// In en, this message translates to:
  /// **'{item}: quantity must be greater than zero.'**
  String issueQtyNotPositive(String item);

  /// No description provided for @issueBatchRequired.
  ///
  /// In en, this message translates to:
  /// **'{item}: batch is required.'**
  String issueBatchRequired(String item);

  /// No description provided for @issueSerialRequired.
  ///
  /// In en, this message translates to:
  /// **'{item}: serial number is required.'**
  String issueSerialRequired(String item);

  /// No description provided for @issueSerialQtyOne.
  ///
  /// In en, this message translates to:
  /// **'{item}: serial lines must have quantity 1.'**
  String issueSerialQtyOne(String item);

  /// No description provided for @issueDuplicateSerial.
  ///
  /// In en, this message translates to:
  /// **'Serial {serial} appears more than once.'**
  String issueDuplicateSerial(String serial);

  /// No description provided for @issueInsufficientStock.
  ///
  /// In en, this message translates to:
  /// **'{item}: only {available} available at the source.'**
  String issueInsufficientStock(String item, String available);

  /// No description provided for @issueExceedsOpen.
  ///
  /// In en, this message translates to:
  /// **'{item}: quantity exceeds the open quantity ({open}).'**
  String issueExceedsOpen(String item, String open);

  /// No description provided for @issueNoUnitPrice.
  ///
  /// In en, this message translates to:
  /// **'{item}: no unit price in the purchase order – the GR from Order cannot be added.'**
  String issueNoUnitPrice(String item);

  /// No description provided for @issueSerialCountMismatch.
  ///
  /// In en, this message translates to:
  /// **'{item}: {count} serials for quantity {qty}.'**
  String issueSerialCountMismatch(String item, String count, String qty);

  /// No description provided for @issueNotVerified.
  ///
  /// In en, this message translates to:
  /// **'{count} lines are not verified yet.'**
  String issueNotVerified(String count);

  /// No description provided for @issuePartialDelivery.
  ///
  /// In en, this message translates to:
  /// **'Some lines are only partially picked – a partial delivery will be created.'**
  String get issuePartialDelivery;

  /// No description provided for @issueIncompleteLines.
  ///
  /// In en, this message translates to:
  /// **'{count} lines are not completely picked – the pick will be saved as partial.'**
  String issueIncompleteLines(String count);

  /// No description provided for @lines.
  ///
  /// In en, this message translates to:
  /// **'Lines'**
  String get lines;

  /// No description provided for @linesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No lines} =1{1 line} other{{count} lines}}'**
  String linesCount(int count);

  /// No description provided for @linesDone.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total} lines'**
  String linesDone(int done, int total);

  /// No description provided for @itemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String itemsCount(int count);

  /// No description provided for @totalUnits.
  ///
  /// In en, this message translates to:
  /// **'{qty} units in total'**
  String totalUnits(String qty);

  /// No description provided for @totalQuantity.
  ///
  /// In en, this message translates to:
  /// **'Total quantity'**
  String get totalQuantity;

  /// No description provided for @quantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get quantity;

  /// No description provided for @batch.
  ///
  /// In en, this message translates to:
  /// **'Batch'**
  String get batch;

  /// No description provided for @batchHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. B2410-017'**
  String get batchHint;

  /// No description provided for @batchMissing.
  ///
  /// In en, this message translates to:
  /// **'Batch missing'**
  String get batchMissing;

  /// No description provided for @serial.
  ///
  /// In en, this message translates to:
  /// **'Serial number'**
  String get serial;

  /// No description provided for @serialHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. SN-HYD3010-0101'**
  String get serialHint;

  /// No description provided for @serialMissing.
  ///
  /// In en, this message translates to:
  /// **'Serial missing'**
  String get serialMissing;

  /// No description provided for @addSerial.
  ///
  /// In en, this message translates to:
  /// **'Add serial'**
  String get addSerial;

  /// No description provided for @expiry.
  ///
  /// In en, this message translates to:
  /// **'Expiry'**
  String get expiry;

  /// No description provided for @setExpiry.
  ///
  /// In en, this message translates to:
  /// **'Set expiry date'**
  String get setExpiry;

  /// No description provided for @expiresOn.
  ///
  /// In en, this message translates to:
  /// **'Expires {date}'**
  String expiresOn(String date);

  /// No description provided for @from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get from;

  /// No description provided for @to.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get to;

  /// No description provided for @destination.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get destination;

  /// No description provided for @warehouse.
  ///
  /// In en, this message translates to:
  /// **'Warehouse'**
  String get warehouse;

  /// No description provided for @uom.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get uom;

  /// No description provided for @itemGroup.
  ///
  /// In en, this message translates to:
  /// **'Item group'**
  String get itemGroup;

  /// No description provided for @availableAtSource.
  ///
  /// In en, this message translates to:
  /// **'Available at source: {qty}'**
  String availableAtSource(String qty);

  /// No description provided for @availableShort.
  ///
  /// In en, this message translates to:
  /// **'Avail. {qty}'**
  String availableShort(String qty);

  /// No description provided for @noBatchesAtSource.
  ///
  /// In en, this message translates to:
  /// **'No batches at the source'**
  String get noBatchesAtSource;

  /// No description provided for @noSerialsAtSource.
  ///
  /// In en, this message translates to:
  /// **'No serial numbers at the source'**
  String get noSerialsAtSource;

  /// No description provided for @emptyLinesTitle.
  ///
  /// In en, this message translates to:
  /// **'No lines yet'**
  String get emptyLinesTitle;

  /// No description provided for @emptyHintScanSource.
  ///
  /// In en, this message translates to:
  /// **'Scan the source bin first, then the items.'**
  String get emptyHintScanSource;

  /// No description provided for @emptyHintScanTarget.
  ///
  /// In en, this message translates to:
  /// **'Scan the destination bin first, then the items.'**
  String get emptyHintScanTarget;

  /// No description provided for @emptyHintScanItem.
  ///
  /// In en, this message translates to:
  /// **'Scan an item barcode, GS1 label or pallet to add lines.'**
  String get emptyHintScanItem;

  /// No description provided for @clearList.
  ///
  /// In en, this message translates to:
  /// **'Clear list'**
  String get clearList;

  /// No description provided for @clearListTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear all lines?'**
  String get clearListTitle;

  /// No description provided for @clearListMessage.
  ///
  /// In en, this message translates to:
  /// **'All scanned lines of this transaction are removed.'**
  String get clearListMessage;

  /// No description provided for @removeAll.
  ///
  /// In en, this message translates to:
  /// **'Remove all'**
  String get removeAll;

  /// No description provided for @removeSelected.
  ///
  /// In en, this message translates to:
  /// **'Remove selected row'**
  String get removeSelected;

  /// No description provided for @removeAllTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove all rows?'**
  String get removeAllTitle;

  /// No description provided for @removeAllMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove all rows and clear the screen?'**
  String get removeAllMessage;

  /// No description provided for @removeSelectedTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove selected row?'**
  String get removeSelectedTitle;

  /// No description provided for @removeSelectedMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove the selected row ({item})?'**
  String removeSelectedMessage(String item);

  /// No description provided for @noticeRowLocationSet.
  ///
  /// In en, this message translates to:
  /// **'{location} set for {item}'**
  String noticeRowLocationSet(String location, String item);

  /// No description provided for @noticeRowLocationMissing.
  ///
  /// In en, this message translates to:
  /// **'{item}: bin missing – scan the bin for this row'**
  String noticeRowLocationMissing(String item);

  /// No description provided for @noticeScanRowBin.
  ///
  /// In en, this message translates to:
  /// **'Scan the right bin for {item} (now {location})'**
  String noticeScanRowBin(String item, String location);

  /// No description provided for @noticeRowsTargetSet.
  ///
  /// In en, this message translates to:
  /// **'Destination {location} set for {count} rows'**
  String noticeRowsTargetSet(String location, String count);

  /// No description provided for @aiContainer.
  ///
  /// In en, this message translates to:
  /// **'Container'**
  String get aiContainer;

  /// No description provided for @aiContainerSerial.
  ///
  /// In en, this message translates to:
  /// **'Container serial no.'**
  String get aiContainerSerial;

  /// No description provided for @itemIdentifier.
  ///
  /// In en, this message translates to:
  /// **'Item identifier (240)'**
  String get itemIdentifier;

  /// No description provided for @containerRemovedBy.
  ///
  /// In en, this message translates to:
  /// **'Container removed by {prefix}'**
  String containerRemovedBy(String prefix);

  /// No description provided for @confirmQuantity.
  ///
  /// In en, this message translates to:
  /// **'Confirm quantity'**
  String get confirmQuantity;

  /// No description provided for @qtyExceedsMax.
  ///
  /// In en, this message translates to:
  /// **'Exceeds the maximum of {max}'**
  String qtyExceedsMax(String max);

  /// No description provided for @qtyMaxHint.
  ///
  /// In en, this message translates to:
  /// **'Maximum {max}'**
  String qtyMaxHint(String max);

  /// No description provided for @newTransferRequest.
  ///
  /// In en, this message translates to:
  /// **'New request'**
  String get newTransferRequest;

  /// No description provided for @createRequest.
  ///
  /// In en, this message translates to:
  /// **'Create request'**
  String get createRequest;

  /// No description provided for @documentDetails.
  ///
  /// In en, this message translates to:
  /// **'Document details'**
  String get documentDetails;

  /// No description provided for @referenceDeliveryNote.
  ///
  /// In en, this message translates to:
  /// **'Supplier delivery note'**
  String get referenceDeliveryNote;

  /// No description provided for @issueReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get issueReason;

  /// No description provided for @reasonProduction.
  ///
  /// In en, this message translates to:
  /// **'Production consumption'**
  String get reasonProduction;

  /// No description provided for @reasonScrap.
  ///
  /// In en, this message translates to:
  /// **'Scrap / damage'**
  String get reasonScrap;

  /// No description provided for @reasonSample.
  ///
  /// In en, this message translates to:
  /// **'Sample'**
  String get reasonSample;

  /// No description provided for @reasonInternal.
  ///
  /// In en, this message translates to:
  /// **'Internal use'**
  String get reasonInternal;

  /// No description provided for @reasonCorrection.
  ///
  /// In en, this message translates to:
  /// **'Inventory correction'**
  String get reasonCorrection;

  /// No description provided for @dueDateValue.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String dueDateValue(String date);

  /// No description provided for @remarks.
  ///
  /// In en, this message translates to:
  /// **'Remarks'**
  String get remarks;

  /// No description provided for @reviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get reviewTitle;

  /// No description provided for @confirmPostTitle.
  ///
  /// In en, this message translates to:
  /// **'Post document?'**
  String get confirmPostTitle;

  /// No description provided for @confirmPostMessage.
  ///
  /// In en, this message translates to:
  /// **'The {document} will be posted with the lines shown.'**
  String confirmPostMessage(String document);

  /// No description provided for @postDocument.
  ///
  /// In en, this message translates to:
  /// **'Post document'**
  String get postDocument;

  /// No description provided for @resolveIssuesFirst.
  ///
  /// In en, this message translates to:
  /// **'Resolve issues first'**
  String get resolveIssuesFirst;

  /// No description provided for @postingInProgress.
  ///
  /// In en, this message translates to:
  /// **'Posting document…'**
  String get postingInProgress;

  /// No description provided for @postingFailed.
  ///
  /// In en, this message translates to:
  /// **'Posting failed. Please try again.'**
  String get postingFailed;

  /// No description provided for @postedTitle.
  ///
  /// In en, this message translates to:
  /// **'Posted successfully'**
  String get postedTitle;

  /// No description provided for @postedDeliveryMessage.
  ///
  /// In en, this message translates to:
  /// **'Delivery note No {number} successfully created'**
  String postedDeliveryMessage(String number);

  /// No description provided for @postedPickListMessage.
  ///
  /// In en, this message translates to:
  /// **'Pick list No {number} successfully saved'**
  String postedPickListMessage(String number);

  /// No description provided for @postedPickListPartialMessage.
  ///
  /// In en, this message translates to:
  /// **'Pick list No {number} partially saved successfully'**
  String postedPickListPartialMessage(String number);

  /// No description provided for @postedDocMessage.
  ///
  /// In en, this message translates to:
  /// **'{document} No {number} successfully created'**
  String postedDocMessage(String document, String number);

  /// No description provided for @postedBy.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get postedBy;

  /// No description provided for @postingDate.
  ///
  /// In en, this message translates to:
  /// **'Posting date'**
  String get postingDate;

  /// No description provided for @baseDocument.
  ///
  /// In en, this message translates to:
  /// **'Base document'**
  String get baseDocument;

  /// No description provided for @vendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor'**
  String get vendor;

  /// No description provided for @vendorRef.
  ///
  /// In en, this message translates to:
  /// **'Vendor ref.'**
  String get vendorRef;

  /// No description provided for @customer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get customer;

  /// No description provided for @shipTo.
  ///
  /// In en, this message translates to:
  /// **'Ship to'**
  String get shipTo;

  /// No description provided for @salesOrder.
  ///
  /// In en, this message translates to:
  /// **'Sales order'**
  String get salesOrder;

  /// No description provided for @salesOrderRef.
  ///
  /// In en, this message translates to:
  /// **'SO {number}'**
  String salesOrderRef(int number);

  /// No description provided for @transferRequestRef.
  ///
  /// In en, this message translates to:
  /// **'Request {number}'**
  String transferRequestRef(int number);

  /// No description provided for @requester.
  ///
  /// In en, this message translates to:
  /// **'Requester'**
  String get requester;

  /// No description provided for @documentDate.
  ///
  /// In en, this message translates to:
  /// **'Document date'**
  String get documentDate;

  /// No description provided for @dueDate.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get dueDate;

  /// No description provided for @progress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get progress;

  /// No description provided for @picker.
  ///
  /// In en, this message translates to:
  /// **'Picker'**
  String get picker;

  /// No description provided for @selectPurchaseOrder.
  ///
  /// In en, this message translates to:
  /// **'Select a purchase order'**
  String get selectPurchaseOrder;

  /// No description provided for @searchPurchaseOrders.
  ///
  /// In en, this message translates to:
  /// **'Search vendor, PO number or item'**
  String get searchPurchaseOrders;

  /// No description provided for @noPurchaseOrders.
  ///
  /// In en, this message translates to:
  /// **'No open purchase orders'**
  String get noPurchaseOrders;

  /// No description provided for @orderLines.
  ///
  /// In en, this message translates to:
  /// **'Order lines'**
  String get orderLines;

  /// No description provided for @receivingNow.
  ///
  /// In en, this message translates to:
  /// **'Receiving {qty}'**
  String receivingNow(String qty);

  /// No description provided for @previewPosting.
  ///
  /// In en, this message translates to:
  /// **'Preview posting'**
  String get previewPosting;

  /// No description provided for @openQty.
  ///
  /// In en, this message translates to:
  /// **'Open {qty}'**
  String openQty(String qty);

  /// No description provided for @ordered.
  ///
  /// In en, this message translates to:
  /// **'Ordered'**
  String get ordered;

  /// No description provided for @previouslyReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get previouslyReceived;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @receiveNow.
  ///
  /// In en, this message translates to:
  /// **'Receive now'**
  String get receiveNow;

  /// No description provided for @receiveFullOpen.
  ///
  /// In en, this message translates to:
  /// **'Receive full open quantity'**
  String get receiveFullOpen;

  /// No description provided for @resetLine.
  ///
  /// In en, this message translates to:
  /// **'Reset line'**
  String get resetLine;

  /// No description provided for @selectPickList.
  ///
  /// In en, this message translates to:
  /// **'Select a pick list'**
  String get selectPickList;

  /// No description provided for @searchPickLists.
  ///
  /// In en, this message translates to:
  /// **'Search customer, order or item'**
  String get searchPickLists;

  /// No description provided for @noPickLists.
  ///
  /// In en, this message translates to:
  /// **'No open pick lists'**
  String get noPickLists;

  /// No description provided for @noPickListsHint.
  ///
  /// In en, this message translates to:
  /// **'All pick lists are picked. New lists appear when sales orders or transfer requests are released.'**
  String get noPickListsHint;

  /// No description provided for @scannedRows.
  ///
  /// In en, this message translates to:
  /// **'Scanned'**
  String get scannedRows;

  /// No description provided for @pickLines.
  ///
  /// In en, this message translates to:
  /// **'Pick lines'**
  String get pickLines;

  /// No description provided for @savePick.
  ///
  /// In en, this message translates to:
  /// **'Save pick'**
  String get savePick;

  /// No description provided for @confirmSavePick.
  ///
  /// In en, this message translates to:
  /// **'Picked quantities are saved to the pick list.'**
  String get confirmSavePick;

  /// No description provided for @scanItemHint.
  ///
  /// In en, this message translates to:
  /// **'Scan the item barcode'**
  String get scanItemHint;

  /// No description provided for @allPickedTitle.
  ///
  /// In en, this message translates to:
  /// **'Everything picked'**
  String get allPickedTitle;

  /// No description provided for @allPickedMessage.
  ///
  /// In en, this message translates to:
  /// **'All lines are complete. Save the pick to finish.'**
  String get allPickedMessage;

  /// No description provided for @searchDeliveries.
  ///
  /// In en, this message translates to:
  /// **'Search customer, order or invoice'**
  String get searchDeliveries;

  /// No description provided for @noDeliveries.
  ///
  /// In en, this message translates to:
  /// **'Nothing ready to deliver'**
  String get noDeliveries;

  /// No description provided for @noDeliveriesHint.
  ///
  /// In en, this message translates to:
  /// **'Pick lists appear here once items have been picked.'**
  String get noDeliveriesHint;

  /// No description provided for @deliveryLines.
  ///
  /// In en, this message translates to:
  /// **'Delivery lines'**
  String get deliveryLines;

  /// No description provided for @verifyAll.
  ///
  /// In en, this message translates to:
  /// **'Verify all'**
  String get verifyAll;

  /// No description provided for @scanToVerify.
  ///
  /// In en, this message translates to:
  /// **'Scan items to verify'**
  String get scanToVerify;

  /// No description provided for @verifiedCount.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total} verified'**
  String verifiedCount(int done, int total);

  /// No description provided for @reviewDelivery.
  ///
  /// In en, this message translates to:
  /// **'Review delivery'**
  String get reviewDelivery;

  /// No description provided for @postDelivery.
  ///
  /// In en, this message translates to:
  /// **'Post delivery'**
  String get postDelivery;

  /// No description provided for @verifyBeforePosting.
  ///
  /// In en, this message translates to:
  /// **'Verify all lines before posting'**
  String get verifyBeforePosting;

  /// No description provided for @partialDeliveryHint.
  ///
  /// In en, this message translates to:
  /// **'This pick list is only partially picked. Only picked quantities will be delivered.'**
  String get partialDeliveryHint;

  /// No description provided for @deliveredTitle.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get deliveredTitle;

  /// No description provided for @deliveredMessage.
  ///
  /// In en, this message translates to:
  /// **'Delivery {doc} was posted to SAP.'**
  String deliveredMessage(String doc);

  /// No description provided for @searchRequests.
  ///
  /// In en, this message translates to:
  /// **'Search requests'**
  String get searchRequests;

  /// No description provided for @noRequests.
  ///
  /// In en, this message translates to:
  /// **'No transfer requests'**
  String get noRequests;

  /// No description provided for @noRequestsHint.
  ///
  /// In en, this message translates to:
  /// **'Create a request to move stock between warehouses.'**
  String get noRequestsHint;

  /// No description provided for @createdHere.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get createdHere;

  /// No description provided for @searchPickedTransfers.
  ///
  /// In en, this message translates to:
  /// **'Search pick list, request or item'**
  String get searchPickedTransfers;

  /// No description provided for @noPickedTransfers.
  ///
  /// In en, this message translates to:
  /// **'Nothing picked to transfer'**
  String get noPickedTransfers;

  /// No description provided for @noPickedTransfersHint.
  ///
  /// In en, this message translates to:
  /// **'A pick list for a transfer request appears here once it has been picked and saved.'**
  String get noPickedTransfersHint;

  /// No description provided for @pickedItems.
  ///
  /// In en, this message translates to:
  /// **'Picked items'**
  String get pickedItems;

  /// No description provided for @fillAvailable.
  ///
  /// In en, this message translates to:
  /// **'Fill available'**
  String get fillAvailable;

  /// No description provided for @transferringNow.
  ///
  /// In en, this message translates to:
  /// **'Transferring {qty}'**
  String transferringNow(String qty);

  /// No description provided for @previewTransfer.
  ///
  /// In en, this message translates to:
  /// **'Preview transfer'**
  String get previewTransfer;

  /// No description provided for @noStock.
  ///
  /// In en, this message translates to:
  /// **'No stock'**
  String get noStock;

  /// No description provided for @noStockHint.
  ///
  /// In en, this message translates to:
  /// **'This item has no stock in any warehouse.'**
  String get noStockHint;

  /// No description provided for @selectCounting.
  ///
  /// In en, this message translates to:
  /// **'Select an inventory count'**
  String get selectCounting;

  /// No description provided for @noCountings.
  ///
  /// In en, this message translates to:
  /// **'No inventory counts'**
  String get noCountings;

  /// No description provided for @binsLabel.
  ///
  /// In en, this message translates to:
  /// **'Bins'**
  String get binsLabel;

  /// No description provided for @binsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 bin} other{{count} bins}}'**
  String binsCount(int count);

  /// No description provided for @binsCounted.
  ///
  /// In en, this message translates to:
  /// **'{counted}/{total} bins counted'**
  String binsCounted(int counted, int total);

  /// No description provided for @counted.
  ///
  /// In en, this message translates to:
  /// **'Counted'**
  String get counted;

  /// No description provided for @notCounted.
  ///
  /// In en, this message translates to:
  /// **'Not counted'**
  String get notCounted;

  /// No description provided for @expected.
  ///
  /// In en, this message translates to:
  /// **'Expected'**
  String get expected;

  /// No description provided for @expectedQty.
  ///
  /// In en, this message translates to:
  /// **'Expected {qty}'**
  String expectedQty(String qty);

  /// No description provided for @varianceCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 variance} other{{count} variances}}'**
  String varianceCount(int count);

  /// No description provided for @countingCompletedHint.
  ///
  /// In en, this message translates to:
  /// **'This inventory count is closed.'**
  String get countingCompletedHint;

  /// No description provided for @scanBinToCount.
  ///
  /// In en, this message translates to:
  /// **'Scan a bin to start counting'**
  String get scanBinToCount;

  /// No description provided for @binContents.
  ///
  /// In en, this message translates to:
  /// **'Bin content'**
  String get binContents;

  /// No description provided for @blindCount.
  ///
  /// In en, this message translates to:
  /// **'Blind count'**
  String get blindCount;

  /// No description provided for @showExpected.
  ///
  /// In en, this message translates to:
  /// **'Show expected'**
  String get showExpected;

  /// No description provided for @blindCountActive.
  ///
  /// In en, this message translates to:
  /// **'Blind count – expected quantities hidden'**
  String get blindCountActive;

  /// No description provided for @expectedVisible.
  ///
  /// In en, this message translates to:
  /// **'Expected quantities visible'**
  String get expectedVisible;

  /// No description provided for @itemsCountedOf.
  ///
  /// In en, this message translates to:
  /// **'{counted} of {total} items counted'**
  String itemsCountedOf(int counted, int total);

  /// No description provided for @unexpected.
  ///
  /// In en, this message translates to:
  /// **'Unexpected'**
  String get unexpected;

  /// No description provided for @unexpectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} unexpected'**
  String unexpectedCount(int count);

  /// No description provided for @saveCount.
  ///
  /// In en, this message translates to:
  /// **'Save count'**
  String get saveCount;

  /// No description provided for @saveCountTitle.
  ///
  /// In en, this message translates to:
  /// **'Save bin count?'**
  String get saveCountTitle;

  /// No description provided for @saveCountMessage.
  ///
  /// In en, this message translates to:
  /// **'All items in {bin} are counted.'**
  String saveCountMessage(String bin);

  /// No description provided for @saveCountLocks.
  ///
  /// In en, this message translates to:
  /// **'Once saved, the bin is locked. It can only be counted again after all its counted quantities are set to zero in SAP Business One.'**
  String get saveCountLocks;

  /// No description provided for @countZeroTitle.
  ///
  /// In en, this message translates to:
  /// **'None of this item here?'**
  String get countZeroTitle;

  /// No description provided for @countZeroMessage.
  ///
  /// In en, this message translates to:
  /// **'Count {item} in {bin} as 0? If it is in the bin, cancel and scan its label.'**
  String countZeroMessage(String item, String bin);

  /// No description provided for @countZeroConfirm.
  ///
  /// In en, this message translates to:
  /// **'Count as 0'**
  String get countZeroConfirm;

  /// No description provided for @saveCountUncounted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item is not counted yet and stays open.} other{{count} items are not counted yet and stay open.}} Only counted items are saved.'**
  String saveCountUncounted(int count);

  /// No description provided for @countedTotal.
  ///
  /// In en, this message translates to:
  /// **'Total counted: {total}'**
  String countedTotal(String total);

  /// No description provided for @scanThisBinFirst.
  ///
  /// In en, this message translates to:
  /// **'Scan bin {bin} first, then its items'**
  String scanThisBinFirst(String bin);

  /// No description provided for @binCountedTitle.
  ///
  /// In en, this message translates to:
  /// **'Bin already counted'**
  String get binCountedTitle;

  /// No description provided for @binPartCountedTitle.
  ///
  /// In en, this message translates to:
  /// **'Part of this bin is counted'**
  String get binPartCountedTitle;

  /// No description provided for @binPartCountedMessage.
  ///
  /// In en, this message translates to:
  /// **'The saved count of {bin} is shown below. New scans are added to it, so scan only what is not counted yet.'**
  String binPartCountedMessage(String bin);

  /// No description provided for @countNotSavedCounted.
  ///
  /// In en, this message translates to:
  /// **'Someone else has counted this bin meanwhile. Your count was not saved.'**
  String get countNotSavedCounted;

  /// No description provided for @recountItem.
  ///
  /// In en, this message translates to:
  /// **'Re-count item'**
  String get recountItem;

  /// No description provided for @recountItemTitle.
  ///
  /// In en, this message translates to:
  /// **'Re-count this item?'**
  String get recountItemTitle;

  /// No description provided for @recountItemMessage.
  ///
  /// In en, this message translates to:
  /// **'The count of {item} in {bin} is removed, so you can count it again.'**
  String recountItemMessage(String item, String bin);

  /// No description provided for @leaveCountTitle.
  ///
  /// In en, this message translates to:
  /// **'Save this bin first?'**
  String get leaveCountTitle;

  /// No description provided for @leaveCountMessage.
  ///
  /// In en, this message translates to:
  /// **'The count of {bin} is not saved yet.'**
  String leaveCountMessage(String bin);

  /// No description provided for @leaveUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Don\'t save'**
  String get leaveUnsaved;

  /// No description provided for @savedEarlier.
  ///
  /// In en, this message translates to:
  /// **'Saved earlier'**
  String get savedEarlier;

  /// No description provided for @typedCount.
  ///
  /// In en, this message translates to:
  /// **'Typed'**
  String get typedCount;

  /// No description provided for @binSaved.
  ///
  /// In en, this message translates to:
  /// **'Bin {bin} saved'**
  String binSaved(String bin);

  /// No description provided for @barcodeInfoHint.
  ///
  /// In en, this message translates to:
  /// **'Scan any barcode to identify it'**
  String get barcodeInfoHint;

  /// No description provided for @barcodeInfoEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing scanned yet'**
  String get barcodeInfoEmptyTitle;

  /// No description provided for @barcodeInfoEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Scan an item, GS1 label, pallet (SSCC/NVE), bin or serial number to see what it contains.'**
  String get barcodeInfoEmptyMessage;

  /// No description provided for @identifiedAs.
  ///
  /// In en, this message translates to:
  /// **'Identified as'**
  String get identifiedAs;

  /// No description provided for @targetItem.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get targetItem;

  /// No description provided for @targetBin.
  ///
  /// In en, this message translates to:
  /// **'Bin location'**
  String get targetBin;

  /// No description provided for @targetWarehouse.
  ///
  /// In en, this message translates to:
  /// **'Warehouse'**
  String get targetWarehouse;

  /// No description provided for @targetPallet.
  ///
  /// In en, this message translates to:
  /// **'Pallet (SSCC / NVE)'**
  String get targetPallet;

  /// No description provided for @targetSerial.
  ///
  /// In en, this message translates to:
  /// **'Serial number'**
  String get targetSerial;

  /// No description provided for @targetUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get targetUnknown;

  /// No description provided for @notInMasterData.
  ///
  /// In en, this message translates to:
  /// **'Not in master data'**
  String get notInMasterData;

  /// No description provided for @decodedGs1.
  ///
  /// In en, this message translates to:
  /// **'Decoded GS1 data'**
  String get decodedGs1;

  /// No description provided for @aiElementCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 application identifier} other{{count} application identifiers}}'**
  String aiElementCount(int count);

  /// No description provided for @aiSscc.
  ///
  /// In en, this message translates to:
  /// **'SSCC / NVE'**
  String get aiSscc;

  /// No description provided for @aiGtin.
  ///
  /// In en, this message translates to:
  /// **'GTIN'**
  String get aiGtin;

  /// No description provided for @aiContentGtin.
  ///
  /// In en, this message translates to:
  /// **'Content GTIN'**
  String get aiContentGtin;

  /// No description provided for @aiBatch.
  ///
  /// In en, this message translates to:
  /// **'Batch / lot'**
  String get aiBatch;

  /// No description provided for @aiProductionDate.
  ///
  /// In en, this message translates to:
  /// **'Production date'**
  String get aiProductionDate;

  /// No description provided for @aiBestBefore.
  ///
  /// In en, this message translates to:
  /// **'Best before'**
  String get aiBestBefore;

  /// No description provided for @aiExpiry.
  ///
  /// In en, this message translates to:
  /// **'Expiry date'**
  String get aiExpiry;

  /// No description provided for @aiSerial.
  ///
  /// In en, this message translates to:
  /// **'Serial number'**
  String get aiSerial;

  /// No description provided for @aiCount.
  ///
  /// In en, this message translates to:
  /// **'Count'**
  String get aiCount;

  /// No description provided for @aiNetWeight.
  ///
  /// In en, this message translates to:
  /// **'Net weight (kg)'**
  String get aiNetWeight;

  /// No description provided for @aiAdditionalId.
  ///
  /// In en, this message translates to:
  /// **'Additional item ID'**
  String get aiAdditionalId;

  /// No description provided for @aiCustomerPo.
  ///
  /// In en, this message translates to:
  /// **'Customer PO number'**
  String get aiCustomerPo;

  /// No description provided for @currentLocation.
  ///
  /// In en, this message translates to:
  /// **'Current location'**
  String get currentLocation;

  /// No description provided for @viewStockDetails.
  ///
  /// In en, this message translates to:
  /// **'Stock details'**
  String get viewStockDetails;

  /// No description provided for @palletNve.
  ///
  /// In en, this message translates to:
  /// **'Pallet NVE / SSCC'**
  String get palletNve;

  /// No description provided for @boxNve.
  ///
  /// In en, this message translates to:
  /// **'Box NVE / SSCC'**
  String get boxNve;

  /// No description provided for @palletContents.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Content · 1 line} other{Content · {count} lines}}'**
  String palletContents(int count);

  /// No description provided for @locationEmpty.
  ///
  /// In en, this message translates to:
  /// **'This location is empty.'**
  String get locationEmpty;

  /// No description provided for @locationContents.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item stored} other{{count} items stored}}'**
  String locationContents(int count);

  /// No description provided for @stockOverview.
  ///
  /// In en, this message translates to:
  /// **'Stock overview'**
  String get stockOverview;

  /// No description provided for @onHand.
  ///
  /// In en, this message translates to:
  /// **'On hand'**
  String get onHand;

  /// No description provided for @committed.
  ///
  /// In en, this message translates to:
  /// **'Committed'**
  String get committed;

  /// No description provided for @available.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get available;

  /// No description provided for @moreLocations.
  ///
  /// In en, this message translates to:
  /// **'+{count} more locations'**
  String moreLocations(int count);

  /// No description provided for @searchItems.
  ///
  /// In en, this message translates to:
  /// **'Search item code, description or GTIN'**
  String get searchItems;

  /// No description provided for @allWarehouses.
  ///
  /// In en, this message translates to:
  /// **'All warehouses'**
  String get allWarehouses;

  /// No description provided for @noItemsFound.
  ///
  /// In en, this message translates to:
  /// **'No items found'**
  String get noItemsFound;

  /// No description provided for @lowStockCount.
  ///
  /// In en, this message translates to:
  /// **'{count} low stock'**
  String lowStockCount(int count);

  /// No description provided for @locations.
  ///
  /// In en, this message translates to:
  /// **'Locations'**
  String get locations;

  /// No description provided for @byWarehouse.
  ///
  /// In en, this message translates to:
  /// **'By warehouse'**
  String get byWarehouse;

  /// No description provided for @reorderLevel.
  ///
  /// In en, this message translates to:
  /// **'Reorder level'**
  String get reorderLevel;

  /// No description provided for @unitPrice.
  ///
  /// In en, this message translates to:
  /// **'Unit price'**
  String get unitPrice;

  /// No description provided for @shelfLife.
  ///
  /// In en, this message translates to:
  /// **'Shelf life'**
  String get shelfLife;

  /// No description provided for @belowReorder.
  ///
  /// In en, this message translates to:
  /// **'Stock is below the reorder level of {qty}.'**
  String belowReorder(String qty);

  /// No description provided for @sectionPrinting.
  ///
  /// In en, this message translates to:
  /// **'Printing'**
  String get sectionPrinting;

  /// No description provided for @moduleLabelPrint.
  ///
  /// In en, this message translates to:
  /// **'Label Printing'**
  String get moduleLabelPrint;

  /// No description provided for @moduleLabelPrintSub.
  ///
  /// In en, this message translates to:
  /// **'Item labels with batch and expiry'**
  String get moduleLabelPrintSub;

  /// No description provided for @labelPrintHint.
  ///
  /// In en, this message translates to:
  /// **'Scan an item or label to fill the fields'**
  String get labelPrintHint;

  /// No description provided for @labelData.
  ///
  /// In en, this message translates to:
  /// **'Label data'**
  String get labelData;

  /// No description provided for @labelItem.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get labelItem;

  /// No description provided for @labelSelectItem.
  ///
  /// In en, this message translates to:
  /// **'Select item'**
  String get labelSelectItem;

  /// No description provided for @labelBatchMaster.
  ///
  /// In en, this message translates to:
  /// **'Batch master'**
  String get labelBatchMaster;

  /// No description provided for @labelBatchMasterOf.
  ///
  /// In en, this message translates to:
  /// **'Batches of {item}'**
  String labelBatchMasterOf(String item);

  /// No description provided for @labelNoBatches.
  ///
  /// In en, this message translates to:
  /// **'No batches of this item are in stock. Type a new batch instead.'**
  String get labelNoBatches;

  /// No description provided for @labelNotBatchManaged.
  ///
  /// In en, this message translates to:
  /// **'Not batch-managed'**
  String get labelNotBatchManaged;

  /// No description provided for @labelExpiryField.
  ///
  /// In en, this message translates to:
  /// **'Expiry (YYMMDD)'**
  String get labelExpiryField;

  /// No description provided for @labelExpiryInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid date as YYMMDD'**
  String get labelExpiryInvalid;

  /// No description provided for @labelPickDate.
  ///
  /// In en, this message translates to:
  /// **'Pick date'**
  String get labelPickDate;

  /// No description provided for @labelReceivedOn.
  ///
  /// In en, this message translates to:
  /// **'Received {date}'**
  String labelReceivedOn(String date);

  /// No description provided for @labelPrinter.
  ///
  /// In en, this message translates to:
  /// **'Printer'**
  String get labelPrinter;

  /// No description provided for @labelSelectPrinter.
  ///
  /// In en, this message translates to:
  /// **'Select printer'**
  String get labelSelectPrinter;

  /// No description provided for @labelNoPrinter.
  ///
  /// In en, this message translates to:
  /// **'No printer set up'**
  String get labelNoPrinter;

  /// No description provided for @labelNoPrinterHint.
  ///
  /// In en, this message translates to:
  /// **'Add the printer to print labels.'**
  String get labelNoPrinterHint;

  /// No description provided for @labelCopies.
  ///
  /// In en, this message translates to:
  /// **'Copies'**
  String get labelCopies;

  /// No description provided for @labelPreview.
  ///
  /// In en, this message translates to:
  /// **'Label preview'**
  String get labelPreview;

  /// No description provided for @labelPreviewEmpty.
  ///
  /// In en, this message translates to:
  /// **'Scan or select an item to see the label.'**
  String get labelPreviewEmpty;

  /// No description provided for @labelPrintAction.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Print label} other{Print {count} labels}}'**
  String labelPrintAction(int count);

  /// No description provided for @labelPrinted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 label} other{{count} labels}} sent to {printer}'**
  String labelPrinted(int count, String printer);

  /// No description provided for @labelPrintFailed.
  ///
  /// In en, this message translates to:
  /// **'{printer} could not be reached. Check that it is switched on and connected to the network.'**
  String labelPrintFailed(String printer);

  /// No description provided for @labelPrintInterrupted.
  ///
  /// In en, this message translates to:
  /// **'The connection to {printer} broke while sending. Check what was printed before you print again.'**
  String labelPrintInterrupted(String printer);

  /// No description provided for @labelLastJob.
  ///
  /// In en, this message translates to:
  /// **'Last print · {printer} · {time}'**
  String labelLastJob(String printer, String time);

  /// No description provided for @labelAddPrinter.
  ///
  /// In en, this message translates to:
  /// **'Add printer'**
  String get labelAddPrinter;

  /// No description provided for @labelEditPrinter.
  ///
  /// In en, this message translates to:
  /// **'Edit printer'**
  String get labelEditPrinter;

  /// No description provided for @labelPrinterName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get labelPrinterName;

  /// No description provided for @labelPrinterHost.
  ///
  /// In en, this message translates to:
  /// **'IP address or hostname'**
  String get labelPrinterHost;

  /// No description provided for @labelPrinterPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get labelPrinterPort;

  /// No description provided for @labelPrinterResolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get labelPrinterResolution;

  /// No description provided for @labelStock.
  ///
  /// In en, this message translates to:
  /// **'Labels in the printer'**
  String get labelStock;

  /// No description provided for @labelWidth.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get labelWidth;

  /// No description provided for @labelHeight.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get labelHeight;

  /// No description provided for @labelRangeError.
  ///
  /// In en, this message translates to:
  /// **'{min} to {max}'**
  String labelRangeError(String min, String max);

  /// No description provided for @labelPrinterReached.
  ///
  /// In en, this message translates to:
  /// **'Connected to {address}'**
  String labelPrinterReached(String address);

  /// No description provided for @labelRemovePrinterTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove printer?'**
  String get labelRemovePrinterTitle;

  /// No description provided for @labelRemovePrinterMessage.
  ///
  /// In en, this message translates to:
  /// **'{printer} is removed from this device.'**
  String labelRemovePrinterMessage(String printer);

  /// No description provided for @labelIssueItemMissing.
  ///
  /// In en, this message translates to:
  /// **'Select an item first.'**
  String get labelIssueItemMissing;

  /// No description provided for @labelIssueItemCodeTooLong.
  ///
  /// In en, this message translates to:
  /// **'The item code is longer than 30 characters.'**
  String get labelIssueItemCodeTooLong;

  /// No description provided for @labelIssueBatchRequired.
  ///
  /// In en, this message translates to:
  /// **'{item} is batch-managed. Enter a batch.'**
  String labelIssueBatchRequired(String item);

  /// No description provided for @labelIssueBatchTooLong.
  ///
  /// In en, this message translates to:
  /// **'The batch is longer than 20 characters.'**
  String get labelIssueBatchTooLong;

  /// No description provided for @labelIssueQtyNotPositive.
  ///
  /// In en, this message translates to:
  /// **'Enter a quantity greater than 0.'**
  String get labelIssueQtyNotPositive;

  /// No description provided for @labelIssueQtyNotWhole.
  ///
  /// In en, this message translates to:
  /// **'The quantity must be a whole number.'**
  String get labelIssueQtyNotWhole;

  /// No description provided for @labelIssueQtyTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The quantity is too large for the label.'**
  String get labelIssueQtyTooLarge;

  /// No description provided for @noticeLabelFilled.
  ///
  /// In en, this message translates to:
  /// **'Label data loaded for {item}'**
  String noticeLabelFilled(String item);

  /// No description provided for @noticeScanItemLabel.
  ///
  /// In en, this message translates to:
  /// **'Scan an item or an item label'**
  String get noticeScanItemLabel;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @connectionOk.
  ///
  /// In en, this message translates to:
  /// **'Service Layer is reachable'**
  String get connectionOk;

  /// No description provided for @connectionOkHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in to check the company database and user.'**
  String get connectionOkHint;

  /// No description provided for @connectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get connectionFailed;

  /// No description provided for @companyDatabases.
  ///
  /// In en, this message translates to:
  /// **'Company databases'**
  String get companyDatabases;

  /// No description provided for @companyDatabasesHint.
  ///
  /// In en, this message translates to:
  /// **'Database names offered at sign-in, separated by commas'**
  String get companyDatabasesHint;

  /// No description provided for @trustCertificate.
  ///
  /// In en, this message translates to:
  /// **'Trust the server\'s self-signed certificate'**
  String get trustCertificate;

  /// No description provided for @trustCertificateHint.
  ///
  /// In en, this message translates to:
  /// **'Only for this server. Turn off once a CA-signed certificate is installed.'**
  String get trustCertificateHint;

  /// No description provided for @sapUnreachable.
  ///
  /// In en, this message translates to:
  /// **'The SAP Business One server is not reachable. {message}'**
  String sapUnreachable(String message);

  /// No description provided for @sapLoginFailed.
  ///
  /// In en, this message translates to:
  /// **'SAP Business One refused the sign-in: {message}'**
  String sapLoginFailed(String message);

  /// No description provided for @countNotSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Count not saved correctly'**
  String get countNotSavedTitle;

  /// No description provided for @postingRejectedTitle.
  ///
  /// In en, this message translates to:
  /// **'SAP Business One rejected the posting'**
  String get postingRejectedTitle;

  /// No description provided for @notSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Not saved in SAP'**
  String get notSavedTitle;

  /// No description provided for @notSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'SAP did not answer, and the document is not in SAP. Check the connection, then post it again.'**
  String get notSavedMessage;

  /// No description provided for @noAnswerTitle.
  ///
  /// In en, this message translates to:
  /// **'No answer from SAP'**
  String get noAnswerTitle;

  /// No description provided for @noAnswerMessage.
  ///
  /// In en, this message translates to:
  /// **'SAP may have saved this or not. Stay on this page and post it again once the connection is back: the app looks in SAP first, so that it is not saved twice.'**
  String get noAnswerMessage;

  /// No description provided for @noAnswerCheckSapMessage.
  ///
  /// In en, this message translates to:
  /// **'SAP may have saved this document. Look in SAP before you post it again.'**
  String get noAnswerCheckSapMessage;

  /// No description provided for @savedBeforeTitle.
  ///
  /// In en, this message translates to:
  /// **'The last posting is in SAP'**
  String get savedBeforeTitle;

  /// No description provided for @savedBeforeMessage.
  ///
  /// In en, this message translates to:
  /// **'SAP did not answer the last posting, but saved it as {document} No {number}. Nothing was sent now. Its rows were taken off the list, unless they were scanned again: check what is left and post only goods that are not in that document.'**
  String savedBeforeMessage(String document, String number);

  /// No description provided for @scanLookupFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check the scan in SAP. Scan again. {message}'**
  String scanLookupFailed(String message);

  /// No description provided for @searchLimited.
  ///
  /// In en, this message translates to:
  /// **'Showing the first {count}. Type more to narrow the search.'**
  String searchLimited(int count);

  /// No description provided for @loadingCacheData.
  ///
  /// In en, this message translates to:
  /// **'Loading cache data…'**
  String get loadingCacheData;

  /// No description provided for @cacheDataLoaded.
  ///
  /// In en, this message translates to:
  /// **'Data loaded from cache'**
  String get cacheDataLoaded;

  /// No description provided for @noticeScansRestored.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 scan} other{{count} scans}} from {time} restored'**
  String noticeScansRestored(int count, String time);

  /// No description provided for @noticeScansMisfit.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 scan} other{{count} scans}} restored. {misfits, plural, =1{1 no longer fits SAP: check the marked row.} other{{misfits} no longer fit SAP: check the marked rows.}}'**
  String noticeScansMisfit(int count, int misfits);

  /// No description provided for @noticeScansPartInSap.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 scan} other{{count} scans}} restored. {saved, plural, =1{1 was already saved in SAP.} other{{saved} were already saved in SAP.}}'**
  String noticeScansPartInSap(int count, int saved);

  /// No description provided for @noticeScansInSap.
  ///
  /// In en, this message translates to:
  /// **'{saved, plural, =1{The paused scan is} other{All {saved} paused scans are}} already saved in SAP'**
  String noticeScansInSap(int saved);

  /// No description provided for @statusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get statusPaused;

  /// No description provided for @pausedScans.
  ///
  /// In en, this message translates to:
  /// **'Paused · {count}'**
  String pausedScans(int count);

  /// No description provided for @pausedToast.
  ///
  /// In en, this message translates to:
  /// **'Paused: {count, plural, =1{1 scan is} other{{count} scans are}} kept on this device'**
  String pausedToast(int count);

  /// No description provided for @statusNotOpenInSap.
  ///
  /// In en, this message translates to:
  /// **'Not open in SAP'**
  String get statusNotOpenInSap;

  /// No description provided for @pickOverLine.
  ///
  /// In en, this message translates to:
  /// **'{qty} too much'**
  String pickOverLine(String qty);

  /// No description provided for @pickBinShort.
  ///
  /// In en, this message translates to:
  /// **'Not enough in bin'**
  String get pickBinShort;

  /// No description provided for @pickNotInBin.
  ///
  /// In en, this message translates to:
  /// **'Not in this bin'**
  String get pickNotInBin;

  /// No description provided for @scanNotPicked.
  ///
  /// In en, this message translates to:
  /// **'More than picked'**
  String get scanNotPicked;

  /// No description provided for @scansGoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Lines no longer on this pick list'**
  String get scansGoneTitle;

  /// No description provided for @scansGoneMessage.
  ///
  /// In en, this message translates to:
  /// **'SAP removed or changed the lines of these scans. They can\'t be saved and are removed here.'**
  String get scansGoneMessage;

  /// No description provided for @scansUnsureTitle.
  ///
  /// In en, this message translates to:
  /// **'Are these scans in SAP?'**
  String get scansUnsureTitle;

  /// No description provided for @scansUnsureMessage.
  ///
  /// In en, this message translates to:
  /// **'SAP did not answer when they were saved, and somebody changed the same lines since. Check the pick list in SAP.'**
  String get scansUnsureMessage;

  /// No description provided for @scansNotInSap.
  ///
  /// In en, this message translates to:
  /// **'Not in SAP: keep them'**
  String get scansNotInSap;

  /// No description provided for @scansAreInSap.
  ///
  /// In en, this message translates to:
  /// **'In SAP: remove them here'**
  String get scansAreInSap;

  /// No description provided for @inSapNow.
  ///
  /// In en, this message translates to:
  /// **'SAP now: {qty} of {total}'**
  String inSapNow(String qty, String total);

  /// No description provided for @pausedClosedMessage.
  ///
  /// In en, this message translates to:
  /// **'SAP has nothing left to pick on this pick list: it was completed, closed or removed, or its sales order or transfer request was changed. These scans are only on this device.'**
  String get pausedClosedMessage;

  /// No description provided for @openPickList.
  ///
  /// In en, this message translates to:
  /// **'Open pick list'**
  String get openPickList;

  /// No description provided for @deleteScans.
  ///
  /// In en, this message translates to:
  /// **'Delete scans'**
  String get deleteScans;

  /// No description provided for @noPausedLists.
  ///
  /// In en, this message translates to:
  /// **'No paused pick lists'**
  String get noPausedLists;

  /// No description provided for @noPausedListsHint.
  ///
  /// In en, this message translates to:
  /// **'Scans you leave a pick list with are kept on this device and shown here until they are saved in SAP.'**
  String get noPausedListsHint;

  /// No description provided for @overPickedTitle.
  ///
  /// In en, this message translates to:
  /// **'Too much picked'**
  String get overPickedTitle;

  /// No description provided for @overPickedMessage.
  ///
  /// In en, this message translates to:
  /// **'The sales order or transfer request was lowered after these items were picked. The pick has to be corrected in SAP Business One.'**
  String get overPickedMessage;

  /// No description provided for @overPickedLine.
  ///
  /// In en, this message translates to:
  /// **'{item}: {picked} picked, {required} needed'**
  String overPickedLine(String item, String picked, String required);

  /// No description provided for @issueOverPicked.
  ///
  /// In en, this message translates to:
  /// **'{item}: {picked} are picked in SAP, but only {required} are needed now. Correct the pick in SAP Business One.'**
  String issueOverPicked(String item, String picked, String required);

  /// No description provided for @docScansGoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Lines no longer on this document'**
  String get docScansGoneTitle;

  /// No description provided for @docScansUnsureMessage.
  ///
  /// In en, this message translates to:
  /// **'SAP did not answer when they were posted, and somebody changed the same lines since. Check the document in SAP.'**
  String get docScansUnsureMessage;

  /// No description provided for @openInSapNow.
  ///
  /// In en, this message translates to:
  /// **'Open in SAP now: {qty} of {total}'**
  String openInSapNow(String qty, String total);

  /// No description provided for @alreadyInSap.
  ///
  /// In en, this message translates to:
  /// **'SAP had saved this already. Nothing was sent again.'**
  String get alreadyInSap;

  /// No description provided for @pausedOrderClosedMessage.
  ///
  /// In en, this message translates to:
  /// **'This purchase order is not open in SAP any more: it was received in full, closed or cancelled. These scans are only on this device.'**
  String get pausedOrderClosedMessage;

  /// No description provided for @openOrder.
  ///
  /// In en, this message translates to:
  /// **'Open order'**
  String get openOrder;

  /// No description provided for @pausedTransferClosedMessage.
  ///
  /// In en, this message translates to:
  /// **'SAP has nothing left to transfer on this pick list: its goods were transferred, or the pick list or its transfer request was closed or changed. These scans are only on this device.'**
  String get pausedTransferClosedMessage;

  /// No description provided for @noPausedDocs.
  ///
  /// In en, this message translates to:
  /// **'Nothing paused'**
  String get noPausedDocs;

  /// No description provided for @noPausedDocsHint.
  ///
  /// In en, this message translates to:
  /// **'Scans you leave a document with are kept on this device and shown here until they are posted in SAP.'**
  String get noPausedDocsHint;

  /// No description provided for @leaveScansTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave without saving?'**
  String get leaveScansTitle;

  /// No description provided for @leaveScansMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 scanned line is not in SAP yet. It} other{{count} scanned lines are not in SAP yet. They}} will be lost if you leave now.'**
  String leaveScansMessage(int count);

  /// No description provided for @leaveScans.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leaveScans;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en', 'hu'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'hu':
      return AppLocalizationsHu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

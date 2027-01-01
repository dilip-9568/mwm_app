// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String batteryLevel(int level) {
    return 'Akku $level %';
  }

  @override
  String batteryCharging(int level) {
    return 'Lädt · $level %';
  }

  @override
  String get networkWifi => 'Verbunden über WLAN';

  @override
  String get networkMobile => 'Verbunden über Mobilfunk';

  @override
  String get networkEthernet => 'Verbunden über Ethernet';

  @override
  String get networkOther => 'Verbunden';

  @override
  String get networkOffline => 'Keine Netzwerkverbindung';

  @override
  String get splashTagline => 'Lagerprozesse für SAP Business One';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get save => 'Speichern';

  @override
  String get apply => 'Übernehmen';

  @override
  String get remove => 'Entfernen';

  @override
  String get retry => 'Erneut versuchen';

  @override
  String get back => 'Zurück';

  @override
  String get clear => 'Leeren';

  @override
  String get submit => 'Senden';

  @override
  String get review => 'Prüfen';

  @override
  String get post => 'Buchen';

  @override
  String get max => 'Max.';

  @override
  String get menu => 'Menü';

  @override
  String get moreActions => 'Weitere Aktionen';

  @override
  String get increase => 'Erhöhen';

  @override
  String get decrease => 'Verringern';

  @override
  String get sortBy => 'Sortieren nach';

  @override
  String get viewAll => 'Alle anzeigen';

  @override
  String get fieldRequired => 'Pflichtfeld';

  @override
  String get invalidUrl => 'Gültige http(s)-URL eingeben';

  @override
  String get errorTitle => 'Etwas ist schiefgelaufen';

  @override
  String get errorMessage =>
      'Die Daten konnten nicht geladen werden. Bitte erneut versuchen.';

  @override
  String get noPermissionTitle => 'Keine Berechtigung in SAP';

  @override
  String get noPermissionMessage =>
      'Ihr SAP-Benutzer ist dafür nicht berechtigt. Bitten Sie Ihren SAP-Administrator, die Berechtigung unter Allgemeine Berechtigungen zu erteilen.';

  @override
  String get noStockRight =>
      'Der Bestand kann nicht geprüft werden. Bitten Sie Ihren SAP-Administrator um die volle Berechtigung für „Service Layer SQL Query“ unter Allgemeine Berechtigungen und melden Sie sich dann neu an.';

  @override
  String noPermissionForDocumentData(String document) {
    return 'SAP hat diesen Beleg „$document“ für Ihren SAP-Benutzer abgelehnt (SAP -1: Failed to initialize object data). Ihr Benutzer darf ihn buchen, also fehlt ihm in SAP etwas anderes, etwa eine weitere Berechtigung oder eine Lizenz. Bitten Sie Ihren SAP-Administrator, den Benutzer unter Allgemeine Berechtigungen und Lizenzverwaltung zu prüfen.';
  }

  @override
  String noPermissionToPost(String document) {
    return 'Ihr SAP-Benutzer darf keinen Beleg „$document“ buchen. Bitten Sie Ihren SAP-Administrator um die volle Berechtigung für „$document“ unter Allgemeine Berechtigungen.';
  }

  @override
  String get noResultsHint => 'Anderen Suchbegriff oder Filter versuchen.';

  @override
  String get justNow => 'gerade eben';

  @override
  String minutesAgo(int minutes) {
    return 'vor $minutes Min.';
  }

  @override
  String hoursAgo(int hours) {
    return 'vor $hours Std.';
  }

  @override
  String get dueToday => 'heute fällig';

  @override
  String get dueTomorrow => 'morgen fällig';

  @override
  String dueInDays(int days) {
    return 'fällig in $days Tagen';
  }

  @override
  String overdueDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage überfällig',
      one: '1 Tag überfällig',
    );
    return '$_temp0';
  }

  @override
  String daysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: '1 Tag',
    );
    return '$_temp0';
  }

  @override
  String get sectionGoodsIn => 'Wareneingang';

  @override
  String get sectionPicking => 'Kommissionierung';

  @override
  String get sectionGoodsOut => 'Warenausgang';

  @override
  String get sectionStockMovement => 'Bestandsbewegung';

  @override
  String get sectionInformation => 'Information';

  @override
  String get mainMenu => 'Hauptmenü';

  @override
  String get sectionSettings => 'Einstellungen';

  @override
  String get dashboard => 'Übersicht';

  @override
  String get moduleGoodsReceipt => 'Wareneingang';

  @override
  String get moduleGoodsReceiptSub => 'Artikel auf einen Lagerplatz buchen';

  @override
  String get moduleGoodsReceiptPo => 'Wareneingang aus Bestellung';

  @override
  String get moduleGoodsReceiptPoSub => 'Wareneingang zu Bestellungen';

  @override
  String get modulePicking => 'Kommissionieren';

  @override
  String get modulePickingSub => 'Freigegebene Picklisten';

  @override
  String get moduleDelivery => 'Lieferung aus Kommissionierliste';

  @override
  String get moduleDeliverySub => 'Lieferung aus Pickliste';

  @override
  String get moduleGoodsIssue => 'Warenausgang';

  @override
  String get moduleGoodsIssueSub => 'Bestand von einem Platz ausbuchen';

  @override
  String get moduleStockTransfer => 'Bestandsumlagerung';

  @override
  String get moduleStockTransferSub => 'Bestand von Platz zu Platz';

  @override
  String get moduleTransferRequest => 'Anfrage zur Bestandsumlagerung';

  @override
  String get moduleTransferRequestSub => 'Bestand zwischen Lagern anfordern';

  @override
  String get moduleTransferFromRequest => 'Umlagerung aus Kommissionierliste';

  @override
  String get moduleTransferFromRequestSub => 'Gepickte Ware umlagern';

  @override
  String get moduleStockTake => 'Bestandszählung';

  @override
  String get moduleStockTakeSub => 'Lagerplätze von Inventurzählungen zählen';

  @override
  String get moduleBarcodeInfo => 'Barcode Info';

  @override
  String get moduleBarcodeInfoSub => 'Jeden Barcode erkennen und entschlüsseln';

  @override
  String get moduleStockInfo => 'Bestandsdaten';

  @override
  String get moduleStockInfoSub => 'Bestand nach Lager, Platz und Charge';

  @override
  String get docPurchaseOrder => 'Bestellung';

  @override
  String get docGoodsReceiptPo => 'Wareneingang zur Bestellung';

  @override
  String get docGoodsReceipt => 'Wareneingang';

  @override
  String get docGoodsIssue => 'Warenausgang';

  @override
  String get docSalesOrder => 'Kundenauftrag';

  @override
  String get docReserveInvoice => 'Reserverechnung';

  @override
  String get docPickList => 'Pickliste';

  @override
  String get docDelivery => 'Lieferung';

  @override
  String get docStockTransfer => 'Bestandsumlagerung';

  @override
  String get docTransferRequest => 'Umlagerungsanforderung';

  @override
  String get docInventoryCounting => 'Inventurzählung';

  @override
  String get objectType => 'Objekt';

  @override
  String get statusOpen => 'Offen';

  @override
  String get statusPartiallyReceived => 'Teilweise erhalten';

  @override
  String get statusReceived => 'Erhalten';

  @override
  String get statusReleased => 'Freigegeben';

  @override
  String get statusPartiallyPicked => 'Teilweise gepickt';

  @override
  String get statusPicked => 'Gepickt';

  @override
  String get statusDelivered => 'Geliefert';

  @override
  String get statusPartiallyTransferred => 'Teilweise umgelagert';

  @override
  String get statusClosed => 'Geschlossen';

  @override
  String get statusInProgress => 'In Bearbeitung';

  @override
  String get statusCompleted => 'Abgeschlossen';

  @override
  String get priorityHigh => 'Hohe Priorität';

  @override
  String get priorityNormal => 'Normal';

  @override
  String get priorityLow => 'Niedrige Priorität';

  @override
  String get mgmtNone => 'Standard';

  @override
  String get mgmtBatch => 'Charge';

  @override
  String get mgmtSerial => 'Serie';

  @override
  String get filterAll => 'Alle';

  @override
  String get filterOpen => 'Offen';

  @override
  String get filterClosed => 'Geschlossen';

  @override
  String get filterDue => 'Fällig / überfällig';

  @override
  String get filterCreatedHere => 'Hier erstellt';

  @override
  String get sortDueDate => 'Fälligkeitsdatum';

  @override
  String get sortVendor => 'Lieferant';

  @override
  String get sortDocNumber => 'Belegnummer';

  @override
  String get sortItemCode => 'Artikelnummer';

  @override
  String get sortDescription => 'Bezeichnung';

  @override
  String get sortQuantity => 'Menge';

  @override
  String get sortBin => 'Lagerplatz';

  @override
  String get setupTitle => 'Server-Einrichtung';

  @override
  String get setupSubtitle => 'CIT_EWS-Verbindung konfigurieren';

  @override
  String get welcomeTitle => 'Willkommen bei Hubergroup';

  @override
  String get welcomeSubtitle =>
      'Prüfen Sie Verbindung und Geräteeinstellungen, um zu starten.';

  @override
  String get settingsTitle => 'Einstellungen';

  @override
  String get settingsSubtitle => 'Server, Scanner und Gerät';

  @override
  String get settingsConnection => 'EWS-Verbindung';

  @override
  String get settingsAppearance => 'Sprache & Darstellung';

  @override
  String get settingsScanner => 'Scanner & Rückmeldung';

  @override
  String get settingsBarcode => 'Barcode-Verarbeitung';

  @override
  String get settingsAbout => 'Info';

  @override
  String get settingsSaved => 'Einstellungen gespeichert';

  @override
  String get saveAndContinue => 'Speichern und weiter';

  @override
  String get serverHost => 'Server-Hostname';

  @override
  String get serviceUrl => 'Service-URL';

  @override
  String get sapServer => 'SAP-Business-One-Server';

  @override
  String get testConnection => 'Verbindung testen';

  @override
  String get testingConnection => 'Wird getestet…';

  @override
  String get latency => 'Latenz';

  @override
  String get language => 'Sprache';

  @override
  String get theme => 'Design';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Hell';

  @override
  String get themeDark => 'Dunkel';

  @override
  String get switchToLight => 'Helles Design';

  @override
  String get switchToDark => 'Dunkles Design';

  @override
  String get scannerWedge => 'Tastatur-Wedge';

  @override
  String get scannerWedgeHint =>
      'Der Scanner tippt in das fokussierte Scanfeld, gefolgt von Enter';

  @override
  String get scannerHoneywell => 'Honeywell';

  @override
  String get scannerHardwareHint =>
      'Integrierter Scanner. Seitentasten und F2 lösen den Scanner direkt aus – ohne Kamera.';

  @override
  String get audibleFeedback => 'Akustische Rückmeldung';

  @override
  String get hapticFeedback => 'Haptische Rückmeldung';

  @override
  String get testSuccessFeedback => 'Erfolg testen';

  @override
  String get testErrorFeedback => 'Fehler testen';

  @override
  String get barcodePrefix => 'Präfix';

  @override
  String get barcodeSuffix => 'Suffix';

  @override
  String get fnc1Replacement => 'FNC1-Ersatz';

  @override
  String get fnc1Hint =>
      'Zeichen, die Ihr Scanner für das GS1-FNC1-Trennzeichen sendet';

  @override
  String get parserPreview => 'Parser-Vorschau';

  @override
  String get parserPreviewHint => 'Barcode eingeben oder einfügen';

  @override
  String get checkDigitOk => 'Prüfziffer OK';

  @override
  String get checkDigitBad => 'Prüfziffer ungültig';

  @override
  String get appVersion => 'App-Version';

  @override
  String get serviceVersion => 'Service-Version';

  @override
  String get dataSource => 'Datenquelle';

  @override
  String get signInTitle => 'Anmelden';

  @override
  String get signInSubtitle => 'Mit Ihrem SAP-Business-One-Benutzer';

  @override
  String get company => 'Firma';

  @override
  String get username => 'Benutzername';

  @override
  String get password => 'Passwort';

  @override
  String get rememberMe => 'Angemeldet bleiben';

  @override
  String get rememberMeHint =>
      'Speichert Benutzername und Firma. Das Passwort wird nie gespeichert.';

  @override
  String get signIn => 'Anmelden';

  @override
  String get signingIn => 'Anmeldung läuft…';

  @override
  String get invalidCredentials => 'Benutzername oder Passwort ist falsch.';

  @override
  String get signOut => 'Abmelden';

  @override
  String get signOutTitle => 'Abmelden?';

  @override
  String get signOutMessage =>
      'Nicht gespeicherte Scans in offenen Vorgängen gehen verloren.';

  @override
  String get kpiLowStock => 'Niedriger Bestand';

  @override
  String get todayActivity => 'Letzte Aktivitäten';

  @override
  String postingsLastHours(int hours) {
    return 'Buchungen in den letzten $hours Stunden';
  }

  @override
  String get activityTitle => 'Aktivitäten';

  @override
  String get activitySubtitle => 'Auf diesem Gerät gebuchte Belege';

  @override
  String get noActivity => 'Noch keine Aktivitäten';

  @override
  String get noActivityHint => 'Gebuchte Belege erscheinen hier.';

  @override
  String get scan => 'Scannen';

  @override
  String get scanReady => 'Scanbereit';

  @override
  String get scanReadyInfo => 'Infomodus – es wird nichts gebucht';

  @override
  String get scanProcessing => 'Wird verarbeitet…';

  @override
  String get scanHint => 'Barcode scannen oder eingeben';

  @override
  String get infoMode => 'Info';

  @override
  String get showKeyboard => 'Tastatur anzeigen';

  @override
  String get hideKeyboard => 'Tastatur ausblenden';

  @override
  String get scannerUnavailable =>
      'Kein Scanner auf diesem Gerät verfügbar. Bitte den Scannertyp in den Einstellungen prüfen.';

  @override
  String get cameraScanTooltip => 'Barcode mit der Kamera scannen (F2)';

  @override
  String get cameraScanHint =>
      '15–20 cm Abstand halten · zum Fokussieren tippen';

  @override
  String get closeCamera => 'Kamera schließen';

  @override
  String get torch => 'Taschenlampe';

  @override
  String get cameraPermissionDenied =>
      'Kamerazugriff ist gesperrt. Bitte die Kamera für diese App in den Android-Einstellungen erlauben.';

  @override
  String get cameraUnavailable => 'Die Kamera konnte nicht gestartet werden.';

  @override
  String get scanInformation => 'Scan-Information';

  @override
  String get scanOrSelect => 'Scannen oder wählen';

  @override
  String get lockLocation => 'Platz sperren';

  @override
  String get unlockLocation => 'Platz entsperren';

  @override
  String get selectSource => 'Quelle wählen';

  @override
  String get selectTarget => 'Ziel wählen';

  @override
  String get changeSourceBin => 'Quellplatz ändern';

  @override
  String get changeBin => 'Platz ändern';

  @override
  String get searchBins => 'Lagerplätze suchen';

  @override
  String get noBinsFound => 'Keine passenden Plätze';

  @override
  String get binlessWarehouseHint =>
      'Dieses Lager hat keine Lagerplätze. Der Bestand wird direkt auf das Lager gebucht.';

  @override
  String get zoneReceiving => 'Wareneingang';

  @override
  String get zoneShipping => 'Versand';

  @override
  String zoneLabel(String zone) {
    return 'Zone $zone';
  }

  @override
  String get binEmpty => 'leer';

  @override
  String binItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel',
      one: '1 Artikel',
    );
    return '$_temp0';
  }

  @override
  String get fnLocation => 'Platz';

  @override
  String get fnPrint => 'Drucken';

  @override
  String get fnScan => 'Scan';

  @override
  String get fnReview => 'Prüfen';

  @override
  String get fnPreview => 'Vorschau';

  @override
  String get fnRemove => 'Entfernen';

  @override
  String get fnNext => 'Weiter';

  @override
  String get fnSave => 'Speichern';

  @override
  String get fnSkip => 'Überspringen';

  @override
  String get fnClearLine => 'Zeile leeren';

  @override
  String get fnChangeBin => 'Platz';

  @override
  String get fnVerifyAll => 'Alle prüfen';

  @override
  String get noticeReady => 'Bereit. Platz oder Artikel scannen.';

  @override
  String noticeItemAdded(String item) {
    return '$item hinzugefügt';
  }

  @override
  String noticeQtyIncreased(String item, String qty) {
    return '$item Menge jetzt $qty';
  }

  @override
  String noticeSourceSet(String location) {
    return 'Quelle gesperrt: $location';
  }

  @override
  String noticeTargetSet(String location) {
    return 'Ziel gesperrt: $location';
  }

  @override
  String noticePalletAdded(String sscc, String lines) {
    return 'NVE $sscc: $lines Zeilen hinzugefügt';
  }

  @override
  String noticePalletItemUnknown(String sscc, String item) {
    return 'NVE $sscc nicht übernommen – Artikel $item ist nicht in SAP';
  }

  @override
  String noticeNveNotFound(String code) {
    return 'NVE $code ist nicht in der SAP-NVE-Tabelle';
  }

  @override
  String noticeItemNotInSap(String code) {
    return 'Artikel $code nicht in SAP gefunden';
  }

  @override
  String noticeUnknownBarcode(String code) {
    return 'Unbekannter Barcode: $code';
  }

  @override
  String noticeBinInactive(String code) {
    return 'Lagerplatz $code ist in SAP inaktiv – zuerst in SAP Business One aktivieren';
  }

  @override
  String noticeDuplicateSerial(String serial) {
    return 'Seriennummer $serial wurde bereits gescannt oder ist im Bestand';
  }

  @override
  String noticeDuplicateBarcode(String code) {
    return '$code wurde bereits gescannt';
  }

  @override
  String get noticeScanSourceFirst =>
      'Zuerst den Quellplatz scannen oder wählen';

  @override
  String get noticeScanTargetFirst => 'Zuerst das Ziel scannen oder wählen';

  @override
  String get lineScanBin => 'Platz scannen';

  @override
  String get lineScanWarehouse => 'Lager scannen';

  @override
  String noticeScanBinFirst(String item) {
    return '$item nicht übernommen – zuerst den Lagerplatz scannen, dann den Artikel';
  }

  @override
  String noticeNoItemCost(String item, String warehouse) {
    return '$item nicht übernommen – kein Artikelpreis im Lager $warehouse. Preis in SAP pflegen, dann erneut scannen.';
  }

  @override
  String noticeNoUnitPrice(String item, String order) {
    return '$item nicht übernommen – kein Einzelpreis in Bestellung $order. Preis in SAP pflegen, dann erneut scannen.';
  }

  @override
  String noticeSaveSourceBinMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel',
      one: 'Artikel $items',
    );
    return 'Quell-Lagerplatz fehlt für $_temp0. Quell-Lagerplatz scannen, dann speichern.';
  }

  @override
  String noticeSaveTargetBinMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel',
      one: 'Artikel $items',
    );
    return 'Ziel-Lagerplatz fehlt für $_temp0. Ziel-Lagerplatz scannen, dann speichern.';
  }

  @override
  String noticeSaveSourceWhsMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel',
      one: 'Artikel $items',
    );
    return 'Quelllager fehlt für $_temp0. Quelllager scannen, dann speichern.';
  }

  @override
  String noticeSaveTargetWhsMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel',
      one: 'Artikel $items',
    );
    return 'Ziellager fehlt für $_temp0. Ziellager scannen, dann speichern.';
  }

  @override
  String noticeSaveBatchMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel',
      one: 'Artikel $items',
    );
    return 'Charge fehlt für $_temp0. Charge in der Zeile eingeben, dann speichern.';
  }

  @override
  String noticeSerialNotInSource(String serial, String location) {
    return 'Seriennummer $serial liegt nicht auf $location';
  }

  @override
  String noticeNotInStock(String item, String location) {
    return '$item ist auf $location nicht vorrätig';
  }

  @override
  String noticeInsufficientStock(String item, String available) {
    return 'Nicht genug $item – nur $available verfügbar';
  }

  @override
  String noticeBatchRequired(String item) {
    return '$item ist chargengeführt – Charge scannen oder eingeben';
  }

  @override
  String noticeSerialRequired(String item) {
    return '$item ist seriennummerngeführt – Seriennummer scannen';
  }

  @override
  String noticeSerialAssigned(String serial) {
    return 'Seriennummer $serial zugeordnet';
  }

  @override
  String noticeLocationUnlocked(String location) {
    return 'Entsperrt: $location';
  }

  @override
  String get infoScanTooltip =>
      'Info-Scan: Tippen – nächster Scan zeigt nur Barcode-Info · Halten öffnet Barcode-Info';

  @override
  String get infoScanArmed =>
      'Nächster Scan zeigt nur Barcode-Info – zum Abbrechen tippen';

  @override
  String noticeNotPicked(String item) {
    return '$item wurde auf dieser Pickliste nicht gepickt';
  }

  @override
  String noticeItemNotOnDocument(String item) {
    return '$item gehört nicht zu diesem Beleg';
  }

  @override
  String noticeExceedsOpen(String item, String open) {
    return '$item: nur $open offen';
  }

  @override
  String noticeScanSplit(String item, String qty, String count) {
    return '$item: $qty auf $count Zeilen verteilt';
  }

  @override
  String noticeLineComplete(String item) {
    return '$item vollständig';
  }

  @override
  String get noticeAllComplete => 'Alle Zeilen vollständig';

  @override
  String noticeBinConfirmed(String bin) {
    return 'Platz $bin bestätigt';
  }

  @override
  String noticeWrongBin(String expected) {
    return 'Falscher Platz – erwartet $expected';
  }

  @override
  String noticeBinCounted(String bin) {
    return 'Platz $bin ist bereits gezählt. Um ihn erneut zu zählen, setzen Sie alle seine gezählten Mengen in SAP Business One auf null.';
  }

  @override
  String noticeWrongBatch(String expected) {
    return 'Falsche Charge – erwartet $expected';
  }

  @override
  String noticeLineVerified(String item) {
    return '$item geprüft';
  }

  @override
  String noticeAlreadyVerified(String item) {
    return '$item ist bereits geprüft';
  }

  @override
  String noticeCounted(String item, String qty) {
    return '$item gezählt: $qty';
  }

  @override
  String noticeUnexpectedItem(String item) {
    return '$item war auf diesem Platz nicht erwartet – hinzugefügt';
  }

  @override
  String noticeWrongWarehouse(String warehouse) {
    return 'Platz muss in Lager $warehouse liegen';
  }

  @override
  String noticeNoDefaultBin(String warehouse) {
    return 'Sie haben Lager $warehouse gescannt, aber in SAP B1 ist dafür kein Standard-Lagerplatz hinterlegt. Bitte einen Lagerplatz scannen.';
  }

  @override
  String noticeInfoResult(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'item': 'Artikel',
      'bin': 'Lagerplatz',
      'warehouse': 'Lager',
      'pallet': 'Palette / NVE',
      'serial': 'Seriennummer',
      'other': 'Barcode',
    });
    return '$_temp0 erkannt – nur Information';
  }

  @override
  String noticeLineRemoved(String item) {
    return '$item entfernt';
  }

  @override
  String get noticeListCleared => 'Liste geleert';

  @override
  String get issuesBlocking => 'Vor dem Buchen beheben';

  @override
  String get issuesWarnings => 'Bitte prüfen';

  @override
  String get issueNoLines => 'Es gibt keine Zeilen zum Buchen.';

  @override
  String get issueMissingSource => 'Quellplatz wählen.';

  @override
  String get issueMissingTarget => 'Ziel wählen.';

  @override
  String get issueMissingSourceBin => 'Quell-Lagerplatz wählen.';

  @override
  String get issueMissingTargetBin => 'Ziel-Lagerplatz wählen.';

  @override
  String get issueSameLocation => 'Quelle und Ziel müssen sich unterscheiden.';

  @override
  String issueQtyNotPositive(String item) {
    return '$item: Menge muss größer als null sein.';
  }

  @override
  String issueBatchRequired(String item) {
    return '$item: Charge erforderlich.';
  }

  @override
  String issueSerialRequired(String item) {
    return '$item: Seriennummer erforderlich.';
  }

  @override
  String issueSerialQtyOne(String item) {
    return '$item: Seriennummernzeilen müssen Menge 1 haben.';
  }

  @override
  String issueDuplicateSerial(String serial) {
    return 'Seriennummer $serial kommt mehrfach vor.';
  }

  @override
  String issueInsufficientStock(String item, String available) {
    return '$item: nur $available am Quellplatz verfügbar.';
  }

  @override
  String issueExceedsOpen(String item, String open) {
    return '$item: Menge übersteigt die offene Menge ($open).';
  }

  @override
  String issueNoUnitPrice(String item) {
    return '$item: kein Einzelpreis in der Bestellung – der Wareneingang kann nicht angelegt werden.';
  }

  @override
  String issueSerialCountMismatch(String item, String count, String qty) {
    return '$item: $count Seriennummern für Menge $qty.';
  }

  @override
  String issueNotVerified(String count) {
    return '$count Zeilen sind noch nicht geprüft.';
  }

  @override
  String get issuePartialDelivery =>
      'Einige Zeilen sind nur teilweise gepickt – es wird eine Teillieferung erstellt.';

  @override
  String issueIncompleteLines(String count) {
    return '$count Zeilen sind nicht vollständig gepickt – der Pick wird als Teilpick gespeichert.';
  }

  @override
  String get lines => 'Zeilen';

  @override
  String linesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zeilen',
      one: '1 Zeile',
      zero: 'Keine Zeilen',
    );
    return '$_temp0';
  }

  @override
  String linesDone(int done, int total) {
    return '$done/$total Zeilen';
  }

  @override
  String itemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel',
      one: '1 Artikel',
    );
    return '$_temp0';
  }

  @override
  String totalUnits(String qty) {
    return '$qty Einheiten gesamt';
  }

  @override
  String get totalQuantity => 'Gesamtmenge';

  @override
  String get quantity => 'Menge';

  @override
  String get batch => 'Charge';

  @override
  String get batchHint => 'z. B. B2410-017';

  @override
  String get batchMissing => 'Charge fehlt';

  @override
  String get serial => 'Seriennummer';

  @override
  String get serialHint => 'z. B. SN-HYD3010-0101';

  @override
  String get serialMissing => 'Seriennr. fehlt';

  @override
  String get addSerial => 'Seriennummer hinzufügen';

  @override
  String get expiry => 'Verfall';

  @override
  String get setExpiry => 'Verfallsdatum setzen';

  @override
  String expiresOn(String date) {
    return 'Verfällt $date';
  }

  @override
  String get from => 'Von';

  @override
  String get to => 'Nach';

  @override
  String get destination => 'Ziel';

  @override
  String get warehouse => 'Lager';

  @override
  String get uom => 'Einheit';

  @override
  String get itemGroup => 'Artikelgruppe';

  @override
  String availableAtSource(String qty) {
    return 'Verfügbar am Quellplatz: $qty';
  }

  @override
  String availableShort(String qty) {
    return 'Verf. $qty';
  }

  @override
  String get noBatchesAtSource => 'Keine Chargen am Quellplatz';

  @override
  String get noSerialsAtSource => 'Keine Seriennummern am Quellplatz';

  @override
  String get emptyLinesTitle => 'Noch keine Zeilen';

  @override
  String get emptyHintScanSource =>
      'Zuerst den Quellplatz scannen, dann die Artikel.';

  @override
  String get emptyHintScanTarget =>
      'Zuerst den Zielplatz scannen, dann die Artikel.';

  @override
  String get emptyHintScanItem =>
      'Artikel-Barcode, GS1-Etikett oder Palette scannen, um Zeilen hinzuzufügen.';

  @override
  String get clearList => 'Liste leeren';

  @override
  String get clearListTitle => 'Alle Zeilen löschen?';

  @override
  String get clearListMessage =>
      'Alle gescannten Zeilen dieses Vorgangs werden entfernt.';

  @override
  String get removeAll => 'Alle entfernen';

  @override
  String get removeSelected => 'Ausgewählte Zeile entfernen';

  @override
  String get removeAllTitle => 'Alle Zeilen löschen?';

  @override
  String get removeAllMessage =>
      'Sind Sie sicher, dass Sie alle Zeilen löschen möchten?';

  @override
  String get removeSelectedTitle => 'Ausgewählte Zeile löschen?';

  @override
  String removeSelectedMessage(String item) {
    return 'Sind Sie sicher, dass Sie die ausgewählte Zeile ($item) löschen möchten?';
  }

  @override
  String noticeRowLocationSet(String location, String item) {
    return '$location für $item gesetzt';
  }

  @override
  String noticeRowLocationMissing(String item) {
    return '$item: Lagerplatz fehlt – Platz für diese Zeile scannen';
  }

  @override
  String noticeScanRowBin(String item, String location) {
    return 'Richtigen Platz für $item scannen (jetzt $location)';
  }

  @override
  String noticeRowsTargetSet(String location, String count) {
    return 'Ziel $location für $count Zeilen gesetzt';
  }

  @override
  String get aiContainer => 'Gebinde';

  @override
  String get aiContainerSerial => 'Gebinde-Seriennr.';

  @override
  String get itemIdentifier => 'Artikelkennung (240)';

  @override
  String containerRemovedBy(String prefix) {
    return 'Gebinde entfernt durch $prefix';
  }

  @override
  String get confirmQuantity => 'Menge bestätigen';

  @override
  String qtyExceedsMax(String max) {
    return 'Überschreitet das Maximum von $max';
  }

  @override
  String qtyMaxHint(String max) {
    return 'Maximal $max';
  }

  @override
  String get newTransferRequest => 'Neue Anforderung';

  @override
  String get createRequest => 'Anforderung erstellen';

  @override
  String get documentDetails => 'Belegdetails';

  @override
  String get referenceDeliveryNote => 'Lieferschein des Lieferanten';

  @override
  String get issueReason => 'Grund';

  @override
  String get reasonProduction => 'Produktionsverbrauch';

  @override
  String get reasonScrap => 'Ausschuss / Schaden';

  @override
  String get reasonSample => 'Muster';

  @override
  String get reasonInternal => 'Eigenverbrauch';

  @override
  String get reasonCorrection => 'Bestandskorrektur';

  @override
  String dueDateValue(String date) {
    return 'Fällig $date';
  }

  @override
  String get remarks => 'Bemerkungen';

  @override
  String get reviewTitle => 'Prüfen';

  @override
  String get confirmPostTitle => 'Beleg buchen?';

  @override
  String confirmPostMessage(String document) {
    return '$document wird mit den angezeigten Zeilen gebucht.';
  }

  @override
  String get postDocument => 'Beleg buchen';

  @override
  String get resolveIssuesFirst => 'Zuerst Probleme beheben';

  @override
  String get postingInProgress => 'Beleg wird gebucht…';

  @override
  String get postingFailed => 'Buchung fehlgeschlagen. Bitte erneut versuchen.';

  @override
  String get postedTitle => 'Erfolgreich gebucht';

  @override
  String postedDeliveryMessage(String number) {
    return 'Lieferschein Nr. $number erfolgreich erstellt';
  }

  @override
  String postedPickListMessage(String number) {
    return 'Pickliste Nr. $number erfolgreich gespeichert';
  }

  @override
  String postedPickListPartialMessage(String number) {
    return 'Pickliste Nr. $number erfolgreich teilweise gespeichert';
  }

  @override
  String postedDocMessage(String document, String number) {
    return '$document Nr. $number erfolgreich erstellt';
  }

  @override
  String get postedBy => 'Benutzer';

  @override
  String get postingDate => 'Buchungsdatum';

  @override
  String get baseDocument => 'Basisbeleg';

  @override
  String get vendor => 'Lieferant';

  @override
  String get vendorRef => 'Lief.-Ref.';

  @override
  String get customer => 'Kunde';

  @override
  String get shipTo => 'Lieferadresse';

  @override
  String get salesOrder => 'Kundenauftrag';

  @override
  String salesOrderRef(int number) {
    return 'KA $number';
  }

  @override
  String transferRequestRef(int number) {
    return 'Anforderung $number';
  }

  @override
  String get requester => 'Anforderer';

  @override
  String get documentDate => 'Belegdatum';

  @override
  String get dueDate => 'Fälligkeit';

  @override
  String get progress => 'Fortschritt';

  @override
  String get picker => 'Kommissionierer';

  @override
  String get selectPurchaseOrder => 'Bestellung wählen';

  @override
  String get searchPurchaseOrders =>
      'Lieferant, Bestellnummer oder Artikel suchen';

  @override
  String get noPurchaseOrders => 'Keine offenen Bestellungen';

  @override
  String get orderLines => 'Bestellzeilen';

  @override
  String receivingNow(String qty) {
    return 'Eingang $qty';
  }

  @override
  String get previewPosting => 'Buchungsvorschau';

  @override
  String openQty(String qty) {
    return 'Offen $qty';
  }

  @override
  String get ordered => 'Bestellt';

  @override
  String get previouslyReceived => 'Erhalten';

  @override
  String get open => 'Offen';

  @override
  String get receiveNow => 'Jetzt erfassen';

  @override
  String get receiveFullOpen => 'Gesamte offene Menge erfassen';

  @override
  String get resetLine => 'Zeile zurücksetzen';

  @override
  String get selectPickList => 'Pickliste wählen';

  @override
  String get searchPickLists => 'Kunde, Auftrag oder Artikel suchen';

  @override
  String get noPickLists => 'Keine offenen Picklisten';

  @override
  String get noPickListsHint =>
      'Alle Picklisten sind gepickt. Neue Listen erscheinen, sobald Aufträge oder Umlagerungsanforderungen freigegeben werden.';

  @override
  String get scannedRows => 'Gescannt';

  @override
  String get pickLines => 'Pickzeilen';

  @override
  String get savePick => 'Pick speichern';

  @override
  String get confirmSavePick =>
      'Gepickte Mengen werden in der Pickliste gespeichert.';

  @override
  String get scanItemHint => 'Artikel-Barcode scannen';

  @override
  String get allPickedTitle => 'Alles gepickt';

  @override
  String get allPickedMessage =>
      'Alle Zeilen sind vollständig. Pick speichern, um abzuschließen.';

  @override
  String get searchDeliveries => 'Kunde, Auftrag oder Rechnung suchen';

  @override
  String get noDeliveries => 'Nichts lieferbereit';

  @override
  String get noDeliveriesHint =>
      'Picklisten erscheinen hier, sobald Artikel gepickt wurden.';

  @override
  String get deliveryLines => 'Lieferzeilen';

  @override
  String get verifyAll => 'Alle prüfen';

  @override
  String get scanToVerify => 'Artikel zum Prüfen scannen';

  @override
  String verifiedCount(int done, int total) {
    return '$done/$total geprüft';
  }

  @override
  String get reviewDelivery => 'Lieferung prüfen';

  @override
  String get postDelivery => 'Lieferung buchen';

  @override
  String get verifyBeforePosting => 'Vor dem Buchen alle Zeilen prüfen';

  @override
  String get partialDeliveryHint =>
      'Diese Pickliste ist nur teilweise gepickt. Es werden nur die gepickten Mengen geliefert.';

  @override
  String get deliveredTitle => 'Geliefert';

  @override
  String deliveredMessage(String doc) {
    return 'Lieferung $doc wurde in SAP gebucht.';
  }

  @override
  String get searchRequests => 'Anforderungen suchen';

  @override
  String get noRequests => 'Keine Umlagerungsanforderungen';

  @override
  String get noRequestsHint =>
      'Erstellen Sie eine Anforderung, um Bestand zwischen Lagern zu bewegen.';

  @override
  String get createdHere => 'Dieses Gerät';

  @override
  String get searchPickedTransfers =>
      'Pickliste, Anforderung oder Artikel suchen';

  @override
  String get noPickedTransfers => 'Nichts zum Umlagern gepickt';

  @override
  String get noPickedTransfersHint =>
      'Eine Pickliste zu einer Umlagerungsanforderung erscheint hier, sobald sie gepickt und gespeichert wurde.';

  @override
  String get pickedItems => 'Gepickte Artikel';

  @override
  String get fillAvailable => 'Verfügbare übernehmen';

  @override
  String transferringNow(String qty) {
    return 'Umlagerung $qty';
  }

  @override
  String get previewTransfer => 'Umlagerungsvorschau';

  @override
  String get noStock => 'Kein Bestand';

  @override
  String get noStockHint => 'Dieser Artikel hat in keinem Lager Bestand.';

  @override
  String get selectCounting => 'Inventurzählung wählen';

  @override
  String get noCountings => 'Keine Inventurzählungen';

  @override
  String get binsLabel => 'Lagerplätze';

  @override
  String binsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Plätze',
      one: '1 Platz',
    );
    return '$_temp0';
  }

  @override
  String binsCounted(int counted, int total) {
    return '$counted/$total Plätze gezählt';
  }

  @override
  String get counted => 'Gezählt';

  @override
  String get notCounted => 'Nicht gezählt';

  @override
  String get expected => 'Soll';

  @override
  String expectedQty(String qty) {
    return 'Soll $qty';
  }

  @override
  String varianceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Differenzen',
      one: '1 Differenz',
    );
    return '$_temp0';
  }

  @override
  String get countingCompletedHint =>
      'Diese Inventurzählung ist abgeschlossen.';

  @override
  String get scanBinToCount => 'Platz scannen, um mit dem Zählen zu beginnen';

  @override
  String get binContents => 'Platzinhalt';

  @override
  String get blindCount => 'Blindzählung';

  @override
  String get showExpected => 'Soll anzeigen';

  @override
  String get blindCountActive => 'Blindzählung – Sollmengen ausgeblendet';

  @override
  String get expectedVisible => 'Sollmengen sichtbar';

  @override
  String itemsCountedOf(int counted, int total) {
    return '$counted von $total Artikeln gezählt';
  }

  @override
  String get unexpected => 'Unerwartet';

  @override
  String unexpectedCount(int count) {
    return '$count unerwartet';
  }

  @override
  String get saveCount => 'Zählung speichern';

  @override
  String get saveCountTitle => 'Platzzählung speichern?';

  @override
  String saveCountMessage(String bin) {
    return 'Alle Artikel auf $bin sind gezählt.';
  }

  @override
  String get saveCountLocks =>
      'Nach dem Speichern ist der Platz gesperrt. Er kann erst wieder gezählt werden, wenn alle seine gezählten Mengen in SAP Business One auf null gesetzt sind.';

  @override
  String get countZeroTitle => 'Artikel nicht vorhanden?';

  @override
  String countZeroMessage(String item, String bin) {
    return '$item auf $bin mit 0 zählen? Wenn der Artikel auf dem Platz liegt, abbrechen und sein Etikett scannen.';
  }

  @override
  String get countZeroConfirm => 'Mit 0 zählen';

  @override
  String saveCountUncounted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel sind noch nicht gezählt und bleiben offen.',
      one: '1 Artikel ist noch nicht gezählt und bleibt offen.',
    );
    return '$_temp0 Nur gezählte Artikel werden gespeichert.';
  }

  @override
  String countedTotal(String total) {
    return 'Gesamt gezählt: $total';
  }

  @override
  String scanThisBinFirst(String bin) {
    return 'Zuerst Platz $bin scannen, dann die Artikel';
  }

  @override
  String get binCountedTitle => 'Platz bereits gezählt';

  @override
  String get binPartCountedTitle => 'Dieser Platz ist teilweise gezählt';

  @override
  String binPartCountedMessage(String bin) {
    return 'Die gespeicherte Zählung von $bin steht unten. Neue Scans werden dazugezählt – scannen Sie nur, was noch nicht gezählt ist.';
  }

  @override
  String get countNotSavedCounted =>
      'Dieser Platz wurde inzwischen von jemand anderem gezählt. Ihre Zählung wurde nicht gespeichert.';

  @override
  String get recountItem => 'Artikel neu zählen';

  @override
  String get recountItemTitle => 'Diesen Artikel neu zählen?';

  @override
  String recountItemMessage(String item, String bin) {
    return 'Die Zählung von $item auf $bin wird entfernt, damit Sie neu zählen können.';
  }

  @override
  String get leaveCountTitle => 'Diesen Platz zuerst speichern?';

  @override
  String leaveCountMessage(String bin) {
    return 'Die Zählung von $bin ist noch nicht gespeichert.';
  }

  @override
  String get leaveUnsaved => 'Nicht speichern';

  @override
  String get savedEarlier => 'Früher gespeichert';

  @override
  String get typedCount => 'Eingegeben';

  @override
  String binSaved(String bin) {
    return 'Platz $bin gespeichert';
  }

  @override
  String get barcodeInfoHint => 'Beliebigen Barcode zur Erkennung scannen';

  @override
  String get barcodeInfoEmptyTitle => 'Noch nichts gescannt';

  @override
  String get barcodeInfoEmptyMessage =>
      'Artikel, GS1-Etikett, Palette (SSCC/NVE), Lagerplatz oder Seriennummer scannen, um den Inhalt zu sehen.';

  @override
  String get identifiedAs => 'Erkannt als';

  @override
  String get targetItem => 'Artikel';

  @override
  String get targetBin => 'Lagerplatz';

  @override
  String get targetWarehouse => 'Lager';

  @override
  String get targetPallet => 'Palette (SSCC / NVE)';

  @override
  String get targetSerial => 'Seriennummer';

  @override
  String get targetUnknown => 'Unbekannt';

  @override
  String get notInMasterData => 'Nicht in den Stammdaten';

  @override
  String get decodedGs1 => 'Entschlüsselte GS1-Daten';

  @override
  String aiElementCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Datenbezeichner',
      one: '1 Datenbezeichner',
    );
    return '$_temp0';
  }

  @override
  String get aiSscc => 'SSCC / NVE';

  @override
  String get aiGtin => 'GTIN';

  @override
  String get aiContentGtin => 'GTIN des Inhalts';

  @override
  String get aiBatch => 'Charge / Los';

  @override
  String get aiProductionDate => 'Herstelldatum';

  @override
  String get aiBestBefore => 'Mindesthaltbarkeit';

  @override
  String get aiExpiry => 'Verfallsdatum';

  @override
  String get aiSerial => 'Seriennummer';

  @override
  String get aiCount => 'Anzahl';

  @override
  String get aiNetWeight => 'Nettogewicht (kg)';

  @override
  String get aiAdditionalId => 'Zusätzliche Artikel-ID';

  @override
  String get aiCustomerPo => 'Bestellnummer des Kunden';

  @override
  String get currentLocation => 'Aktueller Lagerort';

  @override
  String get viewStockDetails => 'Bestandsdetails';

  @override
  String get palletNve => 'Palette NVE / SSCC';

  @override
  String get boxNve => 'Karton NVE / SSCC';

  @override
  String palletContents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Inhalt · $count Zeilen',
      one: 'Inhalt · 1 Zeile',
    );
    return '$_temp0';
  }

  @override
  String get locationEmpty => 'Dieser Lagerort ist leer.';

  @override
  String locationContents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel gelagert',
      one: '1 Artikel gelagert',
    );
    return '$_temp0';
  }

  @override
  String get stockOverview => 'Bestandsübersicht';

  @override
  String get onHand => 'Lagerbestand';

  @override
  String get committed => 'Reserviert';

  @override
  String get available => 'Verfügbar';

  @override
  String moreLocations(int count) {
    return '+$count weitere Lagerorte';
  }

  @override
  String get searchItems => 'Artikelnummer, Bezeichnung oder GTIN suchen';

  @override
  String get allWarehouses => 'Alle Lager';

  @override
  String get noItemsFound => 'Keine Artikel gefunden';

  @override
  String lowStockCount(int count) {
    return '$count niedriger Bestand';
  }

  @override
  String get locations => 'Lagerorte';

  @override
  String get byWarehouse => 'Nach Lager';

  @override
  String get reorderLevel => 'Meldebestand';

  @override
  String get unitPrice => 'Stückpreis';

  @override
  String get shelfLife => 'Haltbarkeit';

  @override
  String belowReorder(String qty) {
    return 'Bestand liegt unter dem Meldebestand von $qty.';
  }

  @override
  String get sectionPrinting => 'Drucken';

  @override
  String get moduleLabelPrint => 'Etikettendruck';

  @override
  String get moduleLabelPrintSub => 'Artikeletiketten mit Charge und Verfall';

  @override
  String get labelPrintHint =>
      'Artikel oder Etikett scannen, um die Felder zu füllen';

  @override
  String get labelData => 'Etikettendaten';

  @override
  String get labelItem => 'Artikel';

  @override
  String get labelSelectItem => 'Artikel wählen';

  @override
  String get labelBatchMaster => 'Chargenstamm';

  @override
  String labelBatchMasterOf(String item) {
    return 'Chargen von $item';
  }

  @override
  String get labelNoBatches =>
      'Keine Chargen dieses Artikels auf Lager. Neue Charge eintippen.';

  @override
  String get labelNotBatchManaged => 'Nicht chargengeführt';

  @override
  String get labelExpiryField => 'Verfall (JJMMTT)';

  @override
  String get labelExpiryInvalid => 'Gültiges Datum als JJMMTT eingeben';

  @override
  String get labelPickDate => 'Datum wählen';

  @override
  String labelReceivedOn(String date) {
    return 'Eingang $date';
  }

  @override
  String get labelPrinter => 'Drucker';

  @override
  String get labelSelectPrinter => 'Drucker wählen';

  @override
  String get labelNoPrinter => 'Kein Drucker eingerichtet';

  @override
  String get labelNoPrinterHint =>
      'Drucker hinzufügen, um Etiketten zu drucken.';

  @override
  String get labelCopies => 'Kopien';

  @override
  String get labelPreview => 'Etikettvorschau';

  @override
  String get labelPreviewEmpty =>
      'Artikel scannen oder wählen, um das Etikett zu sehen.';

  @override
  String labelPrintAction(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Etiketten drucken',
      one: 'Etikett drucken',
    );
    return '$_temp0';
  }

  @override
  String labelPrinted(int count, String printer) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Etiketten',
      one: '1 Etikett',
    );
    return '$_temp0 an $printer gesendet';
  }

  @override
  String labelPrintFailed(String printer) {
    return '$printer ist nicht erreichbar. Prüfen, ob er eingeschaltet und mit dem Netzwerk verbunden ist.';
  }

  @override
  String labelPrintInterrupted(String printer) {
    return 'Die Verbindung zu $printer brach beim Senden ab. Vor dem nächsten Druck prüfen, was gedruckt wurde.';
  }

  @override
  String labelLastJob(String printer, String time) {
    return 'Letzter Druck · $printer · $time';
  }

  @override
  String get labelAddPrinter => 'Drucker hinzufügen';

  @override
  String get labelEditPrinter => 'Drucker bearbeiten';

  @override
  String get labelPrinterName => 'Name';

  @override
  String get labelPrinterHost => 'IP-Adresse oder Hostname';

  @override
  String get labelPrinterPort => 'Port';

  @override
  String get labelPrinterResolution => 'Auflösung';

  @override
  String get labelStock => 'Etiketten im Drucker';

  @override
  String get labelWidth => 'Breite';

  @override
  String get labelHeight => 'Höhe';

  @override
  String labelRangeError(String min, String max) {
    return '$min bis $max';
  }

  @override
  String labelPrinterReached(String address) {
    return 'Verbunden mit $address';
  }

  @override
  String get labelRemovePrinterTitle => 'Drucker entfernen?';

  @override
  String labelRemovePrinterMessage(String printer) {
    return '$printer wird von diesem Gerät entfernt.';
  }

  @override
  String get labelIssueItemMissing => 'Zuerst einen Artikel wählen.';

  @override
  String get labelIssueItemCodeTooLong =>
      'Der Artikelcode ist länger als 30 Zeichen.';

  @override
  String labelIssueBatchRequired(String item) {
    return '$item ist chargengeführt. Charge eingeben.';
  }

  @override
  String get labelIssueBatchTooLong => 'Die Charge ist länger als 20 Zeichen.';

  @override
  String get labelIssueQtyNotPositive => 'Menge größer als 0 eingeben.';

  @override
  String get labelIssueQtyNotWhole => 'Die Menge muss eine ganze Zahl sein.';

  @override
  String get labelIssueQtyTooLarge => 'Die Menge ist zu groß für das Etikett.';

  @override
  String noticeLabelFilled(String item) {
    return 'Etikettendaten für $item übernommen';
  }

  @override
  String get noticeScanItemLabel => 'Artikel oder Artikeletikett scannen';

  @override
  String get ok => 'OK';

  @override
  String get connectionOk => 'Service Layer ist erreichbar';

  @override
  String get connectionOkHint =>
      'Melden Sie sich an, um Firmendatenbank und Benutzer zu prüfen.';

  @override
  String get connectionFailed => 'Verbindung fehlgeschlagen';

  @override
  String get companyDatabases => 'Firmendatenbanken';

  @override
  String get companyDatabasesHint =>
      'Datenbanknamen für die Anmeldung, durch Kommas getrennt';

  @override
  String get trustCertificate => 'Selbstsigniertem Serverzertifikat vertrauen';

  @override
  String get trustCertificateHint =>
      'Nur für diesen Server. Ausschalten, sobald ein CA-signiertes Zertifikat installiert ist.';

  @override
  String sapUnreachable(String message) {
    return 'Der SAP-Business-One-Server ist nicht erreichbar. $message';
  }

  @override
  String sapLoginFailed(String message) {
    return 'SAP Business One hat die Anmeldung abgelehnt: $message';
  }

  @override
  String get countNotSavedTitle => 'Zählung nicht richtig gespeichert';

  @override
  String get postingRejectedTitle =>
      'SAP Business One hat die Buchung abgelehnt';

  @override
  String get notSavedTitle => 'Nicht in SAP gespeichert';

  @override
  String get notSavedMessage =>
      'SAP hat nicht geantwortet, und der Beleg ist nicht in SAP. Verbindung prüfen und erneut buchen.';

  @override
  String get noAnswerTitle => 'Keine Antwort von SAP';

  @override
  String get noAnswerMessage =>
      'SAP hat dies vielleicht gespeichert, vielleicht nicht. Bleiben Sie auf dieser Seite und buchen Sie erneut, sobald die Verbindung wieder steht: Die App sieht zuerst in SAP nach, damit nichts doppelt gespeichert wird.';

  @override
  String get noAnswerCheckSapMessage =>
      'SAP hat diesen Beleg vielleicht gespeichert. Sehen Sie in SAP nach, bevor Sie erneut buchen.';

  @override
  String get savedBeforeTitle => 'Die letzte Buchung ist in SAP';

  @override
  String savedBeforeMessage(String document, String number) {
    return 'SAP hat auf die letzte Buchung nicht geantwortet, sie aber gespeichert: $document Nr. $number. Jetzt wurde nichts gesendet. Ihre Zeilen wurden aus der Liste entfernt, außer sie wurden erneut gescannt: Prüfen Sie den Rest und buchen Sie nur Ware, die nicht in diesem Beleg steht.';
  }

  @override
  String scanLookupFailed(String message) {
    return 'Der Scan konnte in SAP nicht geprüft werden. Bitte erneut scannen. $message';
  }

  @override
  String searchLimited(int count) {
    return 'Die ersten $count werden angezeigt. Für weniger Treffer genauer suchen.';
  }

  @override
  String get loadingCacheData => 'Cache-Daten werden geladen…';

  @override
  String get cacheDataLoaded => 'Daten aus dem Cache geladen';

  @override
  String noticeScansRestored(int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Scans',
      one: '1 Scan',
    );
    return '$_temp0 von $time wiederhergestellt';
  }

  @override
  String noticeScansMisfit(int count, int misfits) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Scans',
      one: '1 Scan',
    );
    String _temp1 = intl.Intl.pluralLogic(
      misfits,
      locale: localeName,
      other: '$misfits passen nicht mehr zu SAP: markierte Zeilen prüfen.',
      one: '1 passt nicht mehr zu SAP: markierte Zeile prüfen.',
    );
    return '$_temp0 wiederhergestellt. $_temp1';
  }

  @override
  String noticeScansPartInSap(int count, int saved) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Scans',
      one: '1 Scan',
    );
    String _temp1 = intl.Intl.pluralLogic(
      saved,
      locale: localeName,
      other: '$saved waren bereits in SAP gespeichert.',
      one: '1 war bereits in SAP gespeichert.',
    );
    return '$_temp0 wiederhergestellt. $_temp1';
  }

  @override
  String noticeScansInSap(int saved) {
    String _temp0 = intl.Intl.pluralLogic(
      saved,
      locale: localeName,
      other: 'Alle $saved pausierten Scans sind',
      one: 'Der pausierte Scan ist',
    );
    return '$_temp0 bereits in SAP gespeichert';
  }

  @override
  String get statusPaused => 'Pausiert';

  @override
  String pausedScans(int count) {
    return 'Pausiert · $count';
  }

  @override
  String pausedToast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Scans bleiben',
      one: '1 Scan bleibt',
    );
    return 'Pausiert: $_temp0 auf diesem Gerät gespeichert';
  }

  @override
  String get statusNotOpenInSap => 'Nicht offen in SAP';

  @override
  String pickOverLine(String qty) {
    return '$qty zu viel';
  }

  @override
  String get pickBinShort => 'Zu wenig am Platz';

  @override
  String get pickNotInBin => 'Nicht auf dem Platz';

  @override
  String get scanNotPicked => 'Mehr als gepickt';

  @override
  String get scansGoneTitle => 'Zeilen nicht mehr auf der Pickliste';

  @override
  String get scansGoneMessage =>
      'SAP hat die Zeilen dieser Scans entfernt oder geändert. Sie können nicht gespeichert werden und werden hier entfernt.';

  @override
  String get scansUnsureTitle => 'Sind diese Scans in SAP?';

  @override
  String get scansUnsureMessage =>
      'SAP hat beim Speichern nicht geantwortet, und dieselben Zeilen wurden seitdem geändert. Bitte die Pickliste in SAP prüfen.';

  @override
  String get scansNotInSap => 'Nicht in SAP: behalten';

  @override
  String get scansAreInSap => 'In SAP: hier entfernen';

  @override
  String inSapNow(String qty, String total) {
    return 'Jetzt in SAP: $qty von $total';
  }

  @override
  String get pausedClosedMessage =>
      'Auf dieser Pickliste ist in SAP nichts mehr zu picken: Sie wurde abgeschlossen, geschlossen oder entfernt, oder ihr Kundenauftrag oder ihre Umlagerungsanforderung wurde geändert. Diese Scans sind nur auf diesem Gerät.';

  @override
  String get openPickList => 'Pickliste öffnen';

  @override
  String get deleteScans => 'Scans löschen';

  @override
  String get noPausedLists => 'Keine pausierten Picklisten';

  @override
  String get noPausedListsHint =>
      'Scans, mit denen Sie eine Pickliste verlassen, bleiben auf diesem Gerät und erscheinen hier, bis sie in SAP gespeichert sind.';

  @override
  String get overPickedTitle => 'Zu viel gepickt';

  @override
  String get overPickedMessage =>
      'Der Kundenauftrag oder die Umlagerungsanforderung wurde verringert, nachdem diese Artikel gepickt wurden. Der Pick muss in SAP Business One korrigiert werden.';

  @override
  String overPickedLine(String item, String picked, String required) {
    return '$item: $picked gepickt, $required benötigt';
  }

  @override
  String issueOverPicked(String item, String picked, String required) {
    return '$item: In SAP sind $picked gepickt, benötigt werden aber nur noch $required. Bitte den Pick in SAP Business One korrigieren.';
  }

  @override
  String get docScansGoneTitle => 'Zeilen nicht mehr auf dem Beleg';

  @override
  String get docScansUnsureMessage =>
      'SAP hat beim Buchen nicht geantwortet, und dieselben Zeilen wurden seitdem geändert. Bitte den Beleg in SAP prüfen.';

  @override
  String openInSapNow(String qty, String total) {
    return 'In SAP jetzt offen: $qty von $total';
  }

  @override
  String get alreadyInSap =>
      'SAP hatte dies schon gespeichert. Es wurde nichts erneut gesendet.';

  @override
  String get pausedOrderClosedMessage =>
      'Diese Bestellung ist in SAP nicht mehr offen: Sie wurde vollständig geliefert, geschlossen oder storniert. Diese Scans sind nur auf diesem Gerät.';

  @override
  String get openOrder => 'Bestellung öffnen';

  @override
  String get pausedTransferClosedMessage =>
      'Auf dieser Pickliste ist in SAP nichts mehr umzulagern: Die Ware wurde umgelagert, oder die Pickliste oder ihre Umlagerungsanforderung wurde geschlossen oder geändert. Diese Scans sind nur auf diesem Gerät.';

  @override
  String get noPausedDocs => 'Nichts pausiert';

  @override
  String get noPausedDocsHint =>
      'Scans, mit denen Sie einen Beleg verlassen, bleiben auf diesem Gerät und erscheinen hier, bis sie in SAP gebucht sind.';

  @override
  String get leaveScansTitle => 'Ohne Speichern verlassen?';

  @override
  String leaveScansMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gescannte Zeilen sind noch nicht in SAP. Sie gehen',
      one: '1 gescannte Zeile ist noch nicht in SAP. Sie geht',
    );
    return '$_temp0 verloren, wenn Sie jetzt gehen.';
  }

  @override
  String get leaveScans => 'Verlassen';
}

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hungarian (`hu`).
class AppLocalizationsHu extends AppLocalizations {
  AppLocalizationsHu([String locale = 'hu']) : super(locale);

  @override
  String batteryLevel(int level) {
    return 'Akkumulátor $level%';
  }

  @override
  String batteryCharging(int level) {
    return 'Töltés · $level%';
  }

  @override
  String get networkWifi => 'Wi-Fi-kapcsolat';

  @override
  String get networkMobile => 'Mobiladat-kapcsolat';

  @override
  String get networkEthernet => 'Ethernet-kapcsolat';

  @override
  String get networkOther => 'Csatlakozva';

  @override
  String get networkOffline => 'Nincs hálózati kapcsolat';

  @override
  String get splashTagline => 'Raktári folyamatok SAP Business One-hoz';

  @override
  String get cancel => 'Mégse';

  @override
  String get save => 'Mentés';

  @override
  String get apply => 'Alkalmaz';

  @override
  String get remove => 'Eltávolítás';

  @override
  String get retry => 'Újra';

  @override
  String get back => 'Vissza';

  @override
  String get clear => 'Törlés';

  @override
  String get submit => 'Küldés';

  @override
  String get review => 'Ellenőrzés';

  @override
  String get post => 'Könyvelés';

  @override
  String get max => 'Max.';

  @override
  String get menu => 'Menü';

  @override
  String get moreActions => 'További műveletek';

  @override
  String get increase => 'Növelés';

  @override
  String get decrease => 'Csökkentés';

  @override
  String get sortBy => 'Rendezés';

  @override
  String get viewAll => 'Összes';

  @override
  String get fieldRequired => 'Kötelező';

  @override
  String get invalidUrl => 'Adjon meg érvényes http(s) URL-t';

  @override
  String get errorTitle => 'Hiba történt';

  @override
  String get errorMessage => 'Az adatok nem tölthetők be. Próbálja újra.';

  @override
  String get noPermissionTitle => 'Nincs jogosultság az SAP-ban';

  @override
  String get noPermissionMessage =>
      'Az SAP-felhasználója ehhez nem jogosult. Kérje meg az SAP-rendszergazdát, hogy adja meg az Általános jogosultságok között.';

  @override
  String get noStockRight =>
      'A készlet nem ellenőrizhető. Kérjen teljes jogosultságot az SAP-rendszergazdától a „Service Layer SQL Query” elemre az Általános jogosultságok között, majd jelentkezzen be újra.';

  @override
  String noPermissionForDocumentData(String document) {
    return 'Az SAP elutasította ezt a(z) „$document” bizonylatot az SAP-felhasználója számára (SAP -1: Failed to initialize object data). A felhasználója könyvelheti, tehát valami más hiányzik az SAP-ban, például egy további jogosultság vagy licenc. Kérje meg az SAP-rendszergazdát, hogy ellenőrizze a felhasználót az Általános jogosultságok és a Licenckezelés között.';
  }

  @override
  String noPermissionToPost(String document) {
    return 'Az SAP-felhasználója nem könyvelhet „$document” bizonylatot. Kérjen teljes jogosultságot az SAP-rendszergazdától a(z) „$document” bizonylatra az Általános jogosultságok között.';
  }

  @override
  String get noResultsHint => 'Próbáljon más keresőszót vagy szűrőt.';

  @override
  String get justNow => 'épp most';

  @override
  String minutesAgo(int minutes) {
    return '$minutes perce';
  }

  @override
  String hoursAgo(int hours) {
    return '$hours órája';
  }

  @override
  String get dueToday => 'ma esedékes';

  @override
  String get dueTomorrow => 'holnap esedékes';

  @override
  String dueInDays(int days) {
    return '$days nap múlva esedékes';
  }

  @override
  String overdueDays(int days) {
    return '$days nap késés';
  }

  @override
  String daysCount(int count) {
    return '$count nap';
  }

  @override
  String get sectionGoodsIn => 'Beérkezés';

  @override
  String get sectionPicking => 'Komissiózás';

  @override
  String get sectionGoodsOut => 'Kiadás';

  @override
  String get sectionStockMovement => 'Készletmozgás';

  @override
  String get sectionInformation => 'Információ';

  @override
  String get mainMenu => 'Főmenü';

  @override
  String get sectionSettings => 'Beállítások';

  @override
  String get dashboard => 'Áttekintés';

  @override
  String get moduleGoodsReceipt => 'Áru beérkezés';

  @override
  String get moduleGoodsReceiptSub => 'Tételek bevételezése tárhelyre';

  @override
  String get moduleGoodsReceiptPo => 'Beérkezés rendelésből';

  @override
  String get moduleGoodsReceiptPoSub => 'Bevételezés beszerzési rendelésre';

  @override
  String get modulePicking => 'Komissiózás';

  @override
  String get modulePickingSub => 'Kiadott szedési listák';

  @override
  String get moduleDelivery => 'Szállítás';

  @override
  String get moduleDeliverySub => 'Szállítás szedési listából';

  @override
  String get moduleGoodsIssue => 'Árukiadás';

  @override
  String get moduleGoodsIssueSub => 'Készlet kiadása tárhelyről';

  @override
  String get moduleStockTransfer => 'Áttárolás';

  @override
  String get moduleStockTransferSub => 'Készlet tárhelyek között';

  @override
  String get moduleTransferRequest => 'Áttárolási igény';

  @override
  String get moduleTransferRequestSub => 'Készlet igénylése raktárak között';

  @override
  String get moduleTransferFromRequest => 'Áttárolás szedési listából';

  @override
  String get moduleTransferFromRequestSub => 'Kiszedett áru áttárolása';

  @override
  String get moduleStockTake => 'Leltár';

  @override
  String get moduleStockTakeSub => 'Leltárszámlálás tárhelyenként';

  @override
  String get moduleBarcodeInfo => 'Vonalkód-infó';

  @override
  String get moduleBarcodeInfoSub => 'Bármely vonalkód azonosítása';

  @override
  String get moduleStockInfo => 'Készletinformáció';

  @override
  String get moduleStockInfoSub => 'Készlet raktár, tárhely és tétel szerint';

  @override
  String get docPurchaseOrder => 'Beszerzési rendelés';

  @override
  String get docGoodsReceiptPo => 'Beérkezés rendelésre';

  @override
  String get docGoodsReceipt => 'Áru beérkezés';

  @override
  String get docGoodsIssue => 'Árukiadás';

  @override
  String get docSalesOrder => 'Vevői rendelés';

  @override
  String get docReserveInvoice => 'Előlegszámla';

  @override
  String get docPickList => 'Szedési lista';

  @override
  String get docDelivery => 'Szállítólevél';

  @override
  String get docStockTransfer => 'Készletáttárolás';

  @override
  String get docTransferRequest => 'Áttárolási igény';

  @override
  String get docInventoryCounting => 'Leltárszámlálás';

  @override
  String get objectType => 'Objektum';

  @override
  String get statusOpen => 'Nyitott';

  @override
  String get statusPartiallyReceived => 'Részben beérkezett';

  @override
  String get statusReceived => 'Beérkezett';

  @override
  String get statusReleased => 'Kiadva';

  @override
  String get statusPartiallyPicked => 'Részben kiszedve';

  @override
  String get statusPicked => 'Kiszedve';

  @override
  String get statusDelivered => 'Leszállítva';

  @override
  String get statusPartiallyTransferred => 'Részben áttárolva';

  @override
  String get statusClosed => 'Lezárva';

  @override
  String get statusInProgress => 'Folyamatban';

  @override
  String get statusCompleted => 'Befejezve';

  @override
  String get priorityHigh => 'Magas prioritás';

  @override
  String get priorityNormal => 'Normál';

  @override
  String get priorityLow => 'Alacsony prioritás';

  @override
  String get mgmtNone => 'Standard';

  @override
  String get mgmtBatch => 'Sarzs';

  @override
  String get mgmtSerial => 'Sorozatszám';

  @override
  String get filterAll => 'Összes';

  @override
  String get filterOpen => 'Nyitott';

  @override
  String get filterClosed => 'Lezárt';

  @override
  String get filterDue => 'Esedékes / késő';

  @override
  String get filterCreatedHere => 'Itt létrehozott';

  @override
  String get sortDueDate => 'Esedékesség';

  @override
  String get sortVendor => 'Szállító';

  @override
  String get sortDocNumber => 'Bizonylatszám';

  @override
  String get sortItemCode => 'Cikkszám';

  @override
  String get sortDescription => 'Megnevezés';

  @override
  String get sortQuantity => 'Mennyiség';

  @override
  String get sortBin => 'Tárhely';

  @override
  String get setupTitle => 'Szerver beállítása';

  @override
  String get setupSubtitle => 'CIT_EWS kapcsolat konfigurálása';

  @override
  String get welcomeTitle => 'Üdvözli a Hubergroup';

  @override
  String get welcomeSubtitle =>
      'Az induláshoz ellenőrizze a kapcsolatot és az eszközbeállításokat.';

  @override
  String get settingsTitle => 'Beállítások';

  @override
  String get settingsSubtitle => 'Szerver, szkenner és eszköz';

  @override
  String get settingsConnection => 'EWS kapcsolat';

  @override
  String get settingsAppearance => 'Nyelv és megjelenés';

  @override
  String get settingsScanner => 'Szkenner és visszajelzés';

  @override
  String get settingsBarcode => 'Vonalkód-feldolgozás';

  @override
  String get settingsAbout => 'Névjegy';

  @override
  String get settingsSaved => 'Beállítások mentve';

  @override
  String get saveAndContinue => 'Mentés és tovább';

  @override
  String get serverHost => 'Szerver hosztnév';

  @override
  String get serviceUrl => 'Szolgáltatás URL';

  @override
  String get sapServer => 'SAP Business One szerver';

  @override
  String get testConnection => 'Kapcsolat tesztelése';

  @override
  String get testingConnection => 'Tesztelés…';

  @override
  String get latency => 'Késleltetés';

  @override
  String get language => 'Nyelv';

  @override
  String get theme => 'Téma';

  @override
  String get themeSystem => 'Rendszer';

  @override
  String get themeLight => 'Világos';

  @override
  String get themeDark => 'Sötét';

  @override
  String get switchToLight => 'Világos téma';

  @override
  String get switchToDark => 'Sötét téma';

  @override
  String get scannerWedge => 'Billentyűzet-emuláció';

  @override
  String get scannerWedgeHint =>
      'A szkenner a fókuszban lévő mezőbe ír, majd Entert küld';

  @override
  String get scannerHoneywell => 'Honeywell';

  @override
  String get scannerHardwareHint =>
      'Beépített szkenner. Az oldalsó gombok és az F2 közvetlenül indítják a szkennert – kamera nélkül.';

  @override
  String get audibleFeedback => 'Hangjelzés';

  @override
  String get hapticFeedback => 'Rezgés';

  @override
  String get testSuccessFeedback => 'Siker teszt';

  @override
  String get testErrorFeedback => 'Hiba teszt';

  @override
  String get barcodePrefix => 'Előtag';

  @override
  String get barcodeSuffix => 'Utótag';

  @override
  String get fnc1Replacement => 'FNC1 helyettesítő';

  @override
  String get fnc1Hint =>
      'A szkenner által a GS1 FNC1 elválasztó helyett küldött karakter(ek)';

  @override
  String get parserPreview => 'Elemző előnézet';

  @override
  String get parserPreviewHint => 'Írjon be vagy illesszen be egy vonalkódot';

  @override
  String get checkDigitOk => 'Ellenőrző szám rendben';

  @override
  String get checkDigitBad => 'Hibás ellenőrző szám';

  @override
  String get appVersion => 'Alkalmazás verzió';

  @override
  String get serviceVersion => 'Szolgáltatás verzió';

  @override
  String get dataSource => 'Adatforrás';

  @override
  String get signInTitle => 'Bejelentkezés';

  @override
  String get signInSubtitle => 'SAP Business One felhasználóval';

  @override
  String get company => 'Vállalat';

  @override
  String get username => 'Felhasználónév';

  @override
  String get password => 'Jelszó';

  @override
  String get rememberMe => 'Emlékezzen rám';

  @override
  String get rememberMeHint =>
      'Felhasználónevet és vállalatot ment. A jelszót soha nem tárolja.';

  @override
  String get signIn => 'Bejelentkezés';

  @override
  String get signingIn => 'Bejelentkezés…';

  @override
  String get invalidCredentials => 'Hibás felhasználónév vagy jelszó.';

  @override
  String get signOut => 'Kijelentkezés';

  @override
  String get signOutTitle => 'Kijelentkezik?';

  @override
  String get signOutMessage =>
      'A nyitott folyamatok nem mentett szkennelései elvesznek.';

  @override
  String get kpiLowStock => 'Alacsony készlet';

  @override
  String get todayActivity => 'Legutóbbi tevékenység';

  @override
  String postingsLastHours(int hours) {
    return 'könyvelés az utolsó $hours órában';
  }

  @override
  String get activityTitle => 'Tevékenység';

  @override
  String get activitySubtitle => 'Ezen az eszközön könyvelt bizonylatok';

  @override
  String get noActivity => 'Még nincs tevékenység';

  @override
  String get noActivityHint => 'A könyvelt bizonylatok itt jelennek meg.';

  @override
  String get scan => 'Szkennelés';

  @override
  String get scanReady => 'Szkennelésre kész';

  @override
  String get scanReadyInfo => 'Infó mód – nincs könyvelés';

  @override
  String get scanProcessing => 'Feldolgozás…';

  @override
  String get scanHint => 'Vonalkód szkennelése vagy beírása';

  @override
  String get infoMode => 'Infó';

  @override
  String get showKeyboard => 'Billentyűzet megjelenítése';

  @override
  String get hideKeyboard => 'Billentyűzet elrejtése';

  @override
  String get scannerUnavailable =>
      'Ezen az eszközön nem érhető el szkenner. Ellenőrizze a szkenner típusát a Beállításokban.';

  @override
  String get cameraScanTooltip => 'Vonalkód beolvasása kamerával (F2)';

  @override
  String get cameraScanHint =>
      'Tartsa 15–20 cm-re · koppintson a fókuszáláshoz';

  @override
  String get closeCamera => 'Kamera bezárása';

  @override
  String get torch => 'Zseblámpa';

  @override
  String get cameraPermissionDenied =>
      'A kamera hozzáférés tiltva. Engedélyezze a kamerát az alkalmazásnak az Android beállításokban.';

  @override
  String get cameraUnavailable => 'A kamerát nem sikerült elindítani.';

  @override
  String get scanInformation => 'Szkennelési információ';

  @override
  String get scanOrSelect => 'Szkennelés vagy választás';

  @override
  String get lockLocation => 'Hely zárolása';

  @override
  String get unlockLocation => 'Hely feloldása';

  @override
  String get selectSource => 'Forrás választása';

  @override
  String get selectTarget => 'Cél választása';

  @override
  String get changeSourceBin => 'Forrás tárhely módosítása';

  @override
  String get changeBin => 'Tárhelycsere';

  @override
  String get searchBins => 'Tárhelyek keresése';

  @override
  String get noBinsFound => 'Nincs egyező tárhely';

  @override
  String get binlessWarehouseHint =>
      'Ebben a raktárban nincsenek tárhelyek. A készlet közvetlenül a raktárra könyvelődik.';

  @override
  String get zoneReceiving => 'Beérkezés';

  @override
  String get zoneShipping => 'Kiszállítás';

  @override
  String zoneLabel(String zone) {
    return '$zone zóna';
  }

  @override
  String get binEmpty => 'üres';

  @override
  String binItems(int count) {
    return '$count cikk';
  }

  @override
  String get fnLocation => 'Hely';

  @override
  String get fnPrint => 'Nyomtatás';

  @override
  String get fnScan => 'Szkennel';

  @override
  String get fnReview => 'Ellenőriz';

  @override
  String get fnPreview => 'Előnézet';

  @override
  String get fnRemove => 'Töröl';

  @override
  String get fnNext => 'Következő';

  @override
  String get fnSave => 'Mentés';

  @override
  String get fnSkip => 'Kihagy';

  @override
  String get fnClearLine => 'Sor törlése';

  @override
  String get fnChangeBin => 'Tárhely';

  @override
  String get fnVerifyAll => 'Mind ellenőriz';

  @override
  String get noticeReady => 'Kész. Szkenneljen helyet vagy cikket.';

  @override
  String noticeItemAdded(String item) {
    return '$item hozzáadva';
  }

  @override
  String noticeQtyIncreased(String item, String qty) {
    return '$item mennyisége most $qty';
  }

  @override
  String noticeSourceSet(String location) {
    return 'Forrás zárolva: $location';
  }

  @override
  String noticeTargetSet(String location) {
    return 'Cél zárolva: $location';
  }

  @override
  String noticePalletAdded(String sscc, String lines) {
    return '$sscc NVE: $lines sor hozzáadva';
  }

  @override
  String noticePalletItemUnknown(String sscc, String item) {
    return '$sscc NVE nincs hozzáadva – a(z) $item cikk nincs az SAP-ban';
  }

  @override
  String noticeNveNotFound(String code) {
    return 'A(z) $code NVE nincs az SAP NVE-táblában';
  }

  @override
  String noticeItemNotInSap(String code) {
    return 'A(z) $code cikk nem található az SAP-ban';
  }

  @override
  String noticeUnknownBarcode(String code) {
    return 'Ismeretlen vonalkód: $code';
  }

  @override
  String noticeBinInactive(String code) {
    return 'A(z) $code tárolóhely inaktív az SAP-ban – előbb aktiválja az SAP Business One-ban';
  }

  @override
  String noticeDuplicateSerial(String serial) {
    return 'A(z) $serial sorozatszám már szkennelve van vagy készleten van';
  }

  @override
  String noticeDuplicateBarcode(String code) {
    return '$code már szkennelve';
  }

  @override
  String get noticeScanSourceFirst =>
      'Először szkennelje vagy válassza ki a forrást';

  @override
  String get noticeScanTargetFirst =>
      'Először szkennelje vagy válassza ki a célt';

  @override
  String get lineScanBin => 'Tárhely szkennelése';

  @override
  String get lineScanWarehouse => 'Raktár szkennelése';

  @override
  String noticeScanBinFirst(String item) {
    return '$item nincs hozzáadva – először a tárhelyet szkennelje, utána a cikket';
  }

  @override
  String noticeNoItemCost(String item, String warehouse) {
    return '$item nincs hozzáadva – nincs cikkár a(z) $warehouse raktárban. Adjon meg árat az SAP-ban, majd szkennelje újra.';
  }

  @override
  String noticeNoUnitPrice(String item, String order) {
    return '$item nincs hozzáadva – nincs egységár a(z) $order beszerzési rendelésben. Adja meg az árat az SAP-ban, majd szkennelje újra.';
  }

  @override
  String noticeSaveSourceBinMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cikk',
      one: 'cikk: $items',
    );
    return 'Hiányzik a forrás tárhely – $_temp0. Szkennelje a forrás tárhelyet, majd mentsen.';
  }

  @override
  String noticeSaveTargetBinMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cikk',
      one: 'cikk: $items',
    );
    return 'Hiányzik a cél tárhely – $_temp0. Szkennelje a cél tárhelyet, majd mentsen.';
  }

  @override
  String noticeSaveSourceWhsMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cikk',
      one: 'cikk: $items',
    );
    return 'Hiányzik a forrás raktár – $_temp0. Szkennelje a forrás raktárt, majd mentsen.';
  }

  @override
  String noticeSaveTargetWhsMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cikk',
      one: 'cikk: $items',
    );
    return 'Hiányzik a cél raktár – $_temp0. Szkennelje a cél raktárt, majd mentsen.';
  }

  @override
  String noticeSaveBatchMissing(int count, String items) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cikk',
      one: 'cikk: $items',
    );
    return 'Hiányzik a sarzs – $_temp0. Adja meg a sarzsot a sorban, majd mentsen.';
  }

  @override
  String noticeSerialNotInSource(String serial, String location) {
    return 'A(z) $serial sorozatszám nincs a(z) $location helyen';
  }

  @override
  String noticeNotInStock(String item, String location) {
    return '$item nincs készleten itt: $location';
  }

  @override
  String noticeInsufficientStock(String item, String available) {
    return 'Nincs elég $item – csak $available elérhető';
  }

  @override
  String noticeBatchRequired(String item) {
    return '$item sarzskezelt – szkennelje vagy adja meg a sarzsot';
  }

  @override
  String noticeSerialRequired(String item) {
    return '$item sorozatszám-kezelt – szkennelje a sorozatszámot';
  }

  @override
  String noticeSerialAssigned(String serial) {
    return '$serial sorozatszám hozzárendelve';
  }

  @override
  String noticeLocationUnlocked(String location) {
    return 'Feloldva: $location';
  }

  @override
  String get infoScanTooltip =>
      'Infó beolvasás: koppintás – a következő beolvasás csak vonalkód-infót mutat · nyomva tartás: Vonalkód infó';

  @override
  String get infoScanArmed =>
      'A következő beolvasás csak vonalkód-infót mutat – koppintson a megszakításhoz';

  @override
  String noticeNotPicked(String item) {
    return '$item nincs kiszedve ezen a szedési listán';
  }

  @override
  String noticeItemNotOnDocument(String item) {
    return '$item nem része ennek a bizonylatnak';
  }

  @override
  String noticeExceedsOpen(String item, String open) {
    return '$item: csak $open nyitott';
  }

  @override
  String noticeScanSplit(String item, String qty, String count) {
    return '$item: $qty elosztva $count sorra';
  }

  @override
  String noticeLineComplete(String item) {
    return '$item kész';
  }

  @override
  String get noticeAllComplete => 'Minden sor kész';

  @override
  String noticeBinConfirmed(String bin) {
    return '$bin tárhely megerősítve';
  }

  @override
  String noticeWrongBin(String expected) {
    return 'Hibás hely – várt: $expected';
  }

  @override
  String noticeBinCounted(String bin) {
    return 'A(z) $bin tárhely már meg van számolva. Az újraszámláláshoz állítsa nullára az összes számolt mennyiségét az SAP Business One-ban.';
  }

  @override
  String noticeWrongBatch(String expected) {
    return 'Hibás sarzs – várt: $expected';
  }

  @override
  String noticeLineVerified(String item) {
    return '$item ellenőrizve';
  }

  @override
  String noticeAlreadyVerified(String item) {
    return '$item már ellenőrizve';
  }

  @override
  String noticeCounted(String item, String qty) {
    return '$item megszámolva: $qty';
  }

  @override
  String noticeUnexpectedItem(String item) {
    return '$item nem várt ezen a tárhelyen – hozzáadva';
  }

  @override
  String noticeWrongWarehouse(String warehouse) {
    return 'A helynek a(z) $warehouse raktárban kell lennie';
  }

  @override
  String noticeNoDefaultBin(String warehouse) {
    return 'A(z) $warehouse raktárt olvasta be, de az SAP B1-ben nincs hozzá alapértelmezett tárhely. Olvasson be egy tárhelyet.';
  }

  @override
  String noticeInfoResult(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'item': 'Cikk',
      'bin': 'Tárhely',
      'warehouse': 'Raktár',
      'pallet': 'Raklap / NVE',
      'serial': 'Sorozatszám',
      'other': 'Vonalkód',
    });
    return '$_temp0 azonosítva – csak információ';
  }

  @override
  String noticeLineRemoved(String item) {
    return '$item eltávolítva';
  }

  @override
  String get noticeListCleared => 'Lista törölve';

  @override
  String get issuesBlocking => 'Könyvelés előtt javítandó';

  @override
  String get issuesWarnings => 'Kérjük, ellenőrizze';

  @override
  String get issueNoLines => 'Nincs könyvelhető sor.';

  @override
  String get issueMissingSource => 'Válasszon forráshelyet.';

  @override
  String get issueMissingTarget => 'Válasszon célt.';

  @override
  String get issueMissingSourceBin => 'Válasszon forrás tárhelyet.';

  @override
  String get issueMissingTargetBin => 'Válasszon cél tárhelyet.';

  @override
  String get issueSameLocation => 'A forrás és a cél nem lehet azonos.';

  @override
  String issueQtyNotPositive(String item) {
    return '$item: a mennyiségnek nullánál nagyobbnak kell lennie.';
  }

  @override
  String issueBatchRequired(String item) {
    return '$item: sarzs megadása kötelező.';
  }

  @override
  String issueSerialRequired(String item) {
    return '$item: sorozatszám megadása kötelező.';
  }

  @override
  String issueSerialQtyOne(String item) {
    return '$item: sorozatszámos sor mennyisége csak 1 lehet.';
  }

  @override
  String issueDuplicateSerial(String serial) {
    return 'A(z) $serial sorozatszám többször szerepel.';
  }

  @override
  String issueInsufficientStock(String item, String available) {
    return '$item: csak $available érhető el a forráson.';
  }

  @override
  String issueExceedsOpen(String item, String open) {
    return '$item: a mennyiség meghaladja a nyitott mennyiséget ($open).';
  }

  @override
  String issueNoUnitPrice(String item) {
    return '$item: nincs egységár a beszerzési rendelésben – a bevételezés nem hozható létre.';
  }

  @override
  String issueSerialCountMismatch(String item, String count, String qty) {
    return '$item: $count sorozatszám $qty mennyiséghez.';
  }

  @override
  String issueNotVerified(String count) {
    return '$count sor még nincs ellenőrizve.';
  }

  @override
  String get issuePartialDelivery =>
      'Néhány sor csak részben van kiszedve – részszállítás jön létre.';

  @override
  String issueIncompleteLines(String count) {
    return '$count sor nincs teljesen kiszedve – a szedés részlegesként mentődik.';
  }

  @override
  String get lines => 'Sorok';

  @override
  String linesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sor',
      zero: 'Nincs sor',
    );
    return '$_temp0';
  }

  @override
  String linesDone(int done, int total) {
    return '$done/$total sor';
  }

  @override
  String itemsCount(int count) {
    return '$count cikk';
  }

  @override
  String totalUnits(String qty) {
    return 'összesen $qty egység';
  }

  @override
  String get totalQuantity => 'Teljes mennyiség';

  @override
  String get quantity => 'Mennyiség';

  @override
  String get batch => 'Sarzs';

  @override
  String get batchHint => 'pl. B2410-017';

  @override
  String get batchMissing => 'Hiányzó sarzs';

  @override
  String get serial => 'Sorozatszám';

  @override
  String get serialHint => 'pl. SN-HYD3010-0101';

  @override
  String get serialMissing => 'Hiányzó sorozatszám';

  @override
  String get addSerial => 'Sorozatszám hozzáadása';

  @override
  String get expiry => 'Lejárat';

  @override
  String get setExpiry => 'Lejárati dátum megadása';

  @override
  String expiresOn(String date) {
    return 'Lejár: $date';
  }

  @override
  String get from => 'Honnan';

  @override
  String get to => 'Hová';

  @override
  String get destination => 'Cél';

  @override
  String get warehouse => 'Raktár';

  @override
  String get uom => 'Egység';

  @override
  String get itemGroup => 'Cikkcsoport';

  @override
  String availableAtSource(String qty) {
    return 'Elérhető a forráson: $qty';
  }

  @override
  String availableShort(String qty) {
    return 'Elérh. $qty';
  }

  @override
  String get noBatchesAtSource => 'Nincs sarzs a forráson';

  @override
  String get noSerialsAtSource => 'Nincs sorozatszám a forráson';

  @override
  String get emptyLinesTitle => 'Még nincs sor';

  @override
  String get emptyHintScanSource =>
      'Először a forrás tárhelyet szkennelje, majd a cikkeket.';

  @override
  String get emptyHintScanTarget =>
      'Először a cél tárhelyet szkennelje, majd a cikkeket.';

  @override
  String get emptyHintScanItem =>
      'Sorok hozzáadásához szkenneljen cikk vonalkódot, GS1 címkét vagy raklapot.';

  @override
  String get clearList => 'Lista törlése';

  @override
  String get clearListTitle => 'Minden sort töröl?';

  @override
  String get clearListMessage => 'A folyamat összes szkennelt sora törlődik.';

  @override
  String get removeAll => 'Összes eltávolítása';

  @override
  String get removeSelected => 'Kijelölt sor eltávolítása';

  @override
  String get removeAllTitle => 'Eltávolítja az összes sort?';

  @override
  String get removeAllMessage =>
      'Biztosan eltávolítja az összes sort, és törli a képernyőt?';

  @override
  String get removeSelectedTitle => 'Eltávolítja a kijelölt sort?';

  @override
  String removeSelectedMessage(String item) {
    return 'Biztosan eltávolítja a kijelölt sort ($item)?';
  }

  @override
  String noticeRowLocationSet(String location, String item) {
    return '$location beállítva: $item';
  }

  @override
  String noticeRowLocationMissing(String item) {
    return '$item: hiányzó tárhely – szkennelje a sor tárhelyét';
  }

  @override
  String noticeScanRowBin(String item, String location) {
    return 'Szkennelje a megfelelő tárhelyet: $item (most $location)';
  }

  @override
  String noticeRowsTargetSet(String location, String count) {
    return 'Cél $location beállítva $count sorra';
  }

  @override
  String get aiContainer => 'Göngyöleg';

  @override
  String get aiContainerSerial => 'Göngyöleg sorozatszám';

  @override
  String get itemIdentifier => 'Cikkazonosító (240)';

  @override
  String containerRemovedBy(String prefix) {
    return 'Göngyöleg elhagyva: $prefix';
  }

  @override
  String get confirmQuantity => 'Mennyiség megerősítése';

  @override
  String qtyExceedsMax(String max) {
    return 'Meghaladja a maximumot ($max)';
  }

  @override
  String qtyMaxHint(String max) {
    return 'Maximum $max';
  }

  @override
  String get newTransferRequest => 'Új igény';

  @override
  String get createRequest => 'Igény létrehozása';

  @override
  String get documentDetails => 'Bizonylat adatai';

  @override
  String get referenceDeliveryNote => 'Szállítói szállítólevél';

  @override
  String get issueReason => 'Ok';

  @override
  String get reasonProduction => 'Gyártási felhasználás';

  @override
  String get reasonScrap => 'Selejt / sérülés';

  @override
  String get reasonSample => 'Minta';

  @override
  String get reasonInternal => 'Belső felhasználás';

  @override
  String get reasonCorrection => 'Készletkorrekció';

  @override
  String dueDateValue(String date) {
    return 'Esedékes: $date';
  }

  @override
  String get remarks => 'Megjegyzés';

  @override
  String get reviewTitle => 'Ellenőrzés';

  @override
  String get confirmPostTitle => 'Könyveli a bizonylatot?';

  @override
  String confirmPostMessage(String document) {
    return 'A(z) $document a megjelenített sorokkal kerül könyvelésre.';
  }

  @override
  String get postDocument => 'Bizonylat könyvelése';

  @override
  String get resolveIssuesFirst => 'Előbb javítsa a hibákat';

  @override
  String get postingInProgress => 'Bizonylat könyvelése…';

  @override
  String get postingFailed => 'A könyvelés sikertelen. Próbálja újra.';

  @override
  String get postedTitle => 'Sikeres könyvelés';

  @override
  String postedDeliveryMessage(String number) {
    return 'A(z) $number. sz. szállítólevél sikeresen létrehozva';
  }

  @override
  String postedPickListMessage(String number) {
    return 'A(z) $number. sz. szedési lista sikeresen mentve';
  }

  @override
  String postedPickListPartialMessage(String number) {
    return 'A(z) $number. sz. szedési lista részlegesen, sikeresen mentve';
  }

  @override
  String postedDocMessage(String document, String number) {
    return '$document $number. sz. sikeresen létrehozva';
  }

  @override
  String get postedBy => 'Felhasználó';

  @override
  String get postingDate => 'Könyvelési dátum';

  @override
  String get baseDocument => 'Alapbizonylat';

  @override
  String get vendor => 'Szállító';

  @override
  String get vendorRef => 'Szállítói hiv.';

  @override
  String get customer => 'Vevő';

  @override
  String get shipTo => 'Szállítási cím';

  @override
  String get salesOrder => 'Vevői rendelés';

  @override
  String salesOrderRef(int number) {
    return 'VR $number';
  }

  @override
  String transferRequestRef(int number) {
    return 'Igény $number';
  }

  @override
  String get requester => 'Igénylő';

  @override
  String get documentDate => 'Bizonylat dátuma';

  @override
  String get dueDate => 'Esedékesség';

  @override
  String get progress => 'Haladás';

  @override
  String get picker => 'Komissiózó';

  @override
  String get selectPurchaseOrder => 'Beszerzési rendelés választása';

  @override
  String get searchPurchaseOrders =>
      'Szállító, rendelésszám vagy cikk keresése';

  @override
  String get noPurchaseOrders => 'Nincs nyitott beszerzési rendelés';

  @override
  String get orderLines => 'Rendelési sorok';

  @override
  String receivingNow(String qty) {
    return 'Bevételezés: $qty';
  }

  @override
  String get previewPosting => 'Könyvelési előnézet';

  @override
  String openQty(String qty) {
    return 'Nyitott $qty';
  }

  @override
  String get ordered => 'Rendelt';

  @override
  String get previouslyReceived => 'Beérkezett';

  @override
  String get open => 'Nyitott';

  @override
  String get receiveNow => 'Bevételezés most';

  @override
  String get receiveFullOpen => 'Teljes nyitott mennyiség bevételezése';

  @override
  String get resetLine => 'Sor visszaállítása';

  @override
  String get selectPickList => 'Szedési lista választása';

  @override
  String get searchPickLists => 'Vevő, rendelés vagy cikk keresése';

  @override
  String get noPickLists => 'Nincs nyitott szedési lista';

  @override
  String get noPickListsHint =>
      'Minden lista kiszedve. Új listák a vevői rendelések vagy áttárolási igények kiadásával jelennek meg.';

  @override
  String get scannedRows => 'Szkennelve';

  @override
  String get pickLines => 'Szedési sorok';

  @override
  String get savePick => 'Szedés mentése';

  @override
  String get confirmSavePick =>
      'A kiszedett mennyiségek a szedési listába mentődnek.';

  @override
  String get scanItemHint => 'Szkennelje a cikk vonalkódját';

  @override
  String get allPickedTitle => 'Minden kiszedve';

  @override
  String get allPickedMessage =>
      'Minden sor kész. A befejezéshez mentse a szedést.';

  @override
  String get searchDeliveries => 'Vevő, rendelés vagy számla keresése';

  @override
  String get noDeliveries => 'Nincs szállításra kész tétel';

  @override
  String get noDeliveriesHint =>
      'A szedési listák a kiszedés után jelennek meg itt.';

  @override
  String get deliveryLines => 'Szállítási sorok';

  @override
  String get verifyAll => 'Mind ellenőrzése';

  @override
  String get scanToVerify => 'Szkennelje a cikkeket az ellenőrzéshez';

  @override
  String verifiedCount(int done, int total) {
    return '$done/$total ellenőrizve';
  }

  @override
  String get reviewDelivery => 'Szállítás ellenőrzése';

  @override
  String get postDelivery => 'Szállítás könyvelése';

  @override
  String get verifyBeforePosting =>
      'Könyvelés előtt ellenőrizze az összes sort';

  @override
  String get partialDeliveryHint =>
      'Ez a szedési lista csak részben van kiszedve. Csak a kiszedett mennyiségek kerülnek szállításra.';

  @override
  String get deliveredTitle => 'Leszállítva';

  @override
  String deliveredMessage(String doc) {
    return 'A(z) $doc szállítólevél könyvelve az SAP-ban.';
  }

  @override
  String get searchRequests => 'Igények keresése';

  @override
  String get noRequests => 'Nincs áttárolási igény';

  @override
  String get noRequestsHint =>
      'Hozzon létre igényt a raktárak közötti készletmozgatáshoz.';

  @override
  String get createdHere => 'Ez az eszköz';

  @override
  String get searchPickedTransfers => 'Lista, igény vagy cikk keresése';

  @override
  String get noPickedTransfers => 'Nincs áttárolásra kiszedett áru';

  @override
  String get noPickedTransfersHint =>
      'Az áttárolási igényhez tartozó szedési lista a kiszedés és mentés után jelenik meg itt.';

  @override
  String get pickedItems => 'Kiszedett tételek';

  @override
  String get fillAvailable => 'Elérhető kitöltése';

  @override
  String transferringNow(String qty) {
    return 'Áttárolás: $qty';
  }

  @override
  String get previewTransfer => 'Áttárolás előnézet';

  @override
  String get noStock => 'Nincs készlet';

  @override
  String get noStockHint => 'Ebből a cikkből egyik raktárban sincs készlet.';

  @override
  String get selectCounting => 'Leltárszámlálás választása';

  @override
  String get noCountings => 'Nincs leltárszámlálás';

  @override
  String get binsLabel => 'Tárhelyek';

  @override
  String binsCount(int count) {
    return '$count tárhely';
  }

  @override
  String binsCounted(int counted, int total) {
    return '$counted/$total tárhely megszámolva';
  }

  @override
  String get counted => 'Számolt';

  @override
  String get notCounted => 'Nem számolt';

  @override
  String get expected => 'Várt';

  @override
  String expectedQty(String qty) {
    return 'Várt $qty';
  }

  @override
  String varianceCount(int count) {
    return '$count eltérés';
  }

  @override
  String get countingCompletedHint => 'Ez a leltárszámlálás lezárva.';

  @override
  String get scanBinToCount => 'A számláláshoz szkenneljen egy tárhelyet';

  @override
  String get binContents => 'Tárhely tartalma';

  @override
  String get blindCount => 'Vak számlálás';

  @override
  String get showExpected => 'Várt mutatása';

  @override
  String get blindCountActive => 'Vak számlálás – a várt mennyiségek rejtve';

  @override
  String get expectedVisible => 'Várt mennyiségek láthatók';

  @override
  String itemsCountedOf(int counted, int total) {
    return '$total cikkből $counted megszámolva';
  }

  @override
  String get unexpected => 'Nem várt';

  @override
  String unexpectedCount(int count) {
    return '$count nem várt';
  }

  @override
  String get saveCount => 'Számlálás mentése';

  @override
  String get saveCountTitle => 'Menti a tárhely számlálását?';

  @override
  String saveCountMessage(String bin) {
    return 'A(z) $bin összes cikke megszámolva.';
  }

  @override
  String get saveCountLocks =>
      'Mentés után a tárhely zárolva lesz. Csak akkor számolható újra, ha az összes számolt mennyiségét az SAP Business One-ban nullára állítják.';

  @override
  String get countZeroTitle => 'Nincs itt ez a cikk?';

  @override
  String countZeroMessage(String item, String bin) {
    return 'A(z) $item számlálása 0 legyen itt: $bin? Ha a cikk a tárhelyen van, lépjen vissza, és olvassa be a címkéjét.';
  }

  @override
  String get countZeroConfirm => 'Számlálás 0-val';

  @override
  String saveCountUncounted(int count) {
    return '$count cikk még nincs megszámolva, ezek nyitva maradnak. Csak a megszámolt cikkek mentődnek.';
  }

  @override
  String countedTotal(String total) {
    return 'Összesen számolt: $total';
  }

  @override
  String scanThisBinFirst(String bin) {
    return 'Először a(z) $bin tárhelyet szkennelje, utána a cikkeket';
  }

  @override
  String get binCountedTitle => 'A tárhely már meg van számolva';

  @override
  String get binPartCountedTitle => 'A tárhely egy része már meg van számolva';

  @override
  String binPartCountedMessage(String bin) {
    return 'A(z) $bin mentett számlálása lent látható. Az új szkennelések ehhez adódnak, ezért csak azt szkennelje, ami még nincs megszámolva.';
  }

  @override
  String get countNotSavedCounted =>
      'Ezt a tárhelyet időközben valaki más megszámolta. Az Ön számlálása nem lett elmentve.';

  @override
  String get recountItem => 'Cikk újraszámlálása';

  @override
  String get recountItemTitle => 'Újraszámolja ezt a cikket?';

  @override
  String recountItemMessage(String item, String bin) {
    return 'A(z) $item számlálása itt: $bin törlődik, így újra megszámolhatja.';
  }

  @override
  String get leaveCountTitle => 'Előbb menti ezt a tárhelyet?';

  @override
  String leaveCountMessage(String bin) {
    return 'A(z) $bin számlálása még nincs mentve.';
  }

  @override
  String get leaveUnsaved => 'Mentés nélkül';

  @override
  String get savedEarlier => 'Korábban mentve';

  @override
  String get typedCount => 'Beírva';

  @override
  String binSaved(String bin) {
    return '$bin tárhely mentve';
  }

  @override
  String get barcodeInfoHint =>
      'Szkenneljen bármilyen vonalkódot az azonosításhoz';

  @override
  String get barcodeInfoEmptyTitle => 'Még nincs szkennelés';

  @override
  String get barcodeInfoEmptyMessage =>
      'Szkenneljen cikket, GS1 címkét, raklapot (SSCC/NVE), tárhelyet vagy sorozatszámot a tartalom megtekintéséhez.';

  @override
  String get identifiedAs => 'Azonosítva mint';

  @override
  String get targetItem => 'Cikk';

  @override
  String get targetBin => 'Tárhely';

  @override
  String get targetWarehouse => 'Raktár';

  @override
  String get targetPallet => 'Raklap (SSCC / NVE)';

  @override
  String get targetSerial => 'Sorozatszám';

  @override
  String get targetUnknown => 'Ismeretlen';

  @override
  String get notInMasterData => 'Nincs a törzsadatokban';

  @override
  String get decodedGs1 => 'Dekódolt GS1 adatok';

  @override
  String aiElementCount(int count) {
    return '$count alkalmazásazonosító';
  }

  @override
  String get aiSscc => 'SSCC / NVE';

  @override
  String get aiGtin => 'GTIN';

  @override
  String get aiContentGtin => 'Tartalom GTIN';

  @override
  String get aiBatch => 'Sarzs / tétel';

  @override
  String get aiProductionDate => 'Gyártási dátum';

  @override
  String get aiBestBefore => 'Minőségmegőrzés';

  @override
  String get aiExpiry => 'Lejárati dátum';

  @override
  String get aiSerial => 'Sorozatszám';

  @override
  String get aiCount => 'Darabszám';

  @override
  String get aiNetWeight => 'Nettó tömeg (kg)';

  @override
  String get aiAdditionalId => 'További cikkazonosító';

  @override
  String get aiCustomerPo => 'Vevői rendelésszám';

  @override
  String get currentLocation => 'Jelenlegi hely';

  @override
  String get viewStockDetails => 'Készlet részletei';

  @override
  String get palletNve => 'Raklap NVE / SSCC';

  @override
  String get boxNve => 'Doboz NVE / SSCC';

  @override
  String palletContents(int count) {
    return 'Tartalom · $count sor';
  }

  @override
  String get locationEmpty => 'Ez a hely üres.';

  @override
  String locationContents(int count) {
    return '$count cikk tárolva';
  }

  @override
  String get stockOverview => 'Készletáttekintés';

  @override
  String get onHand => 'Készleten';

  @override
  String get committed => 'Lekötött';

  @override
  String get available => 'Elérhető';

  @override
  String moreLocations(int count) {
    return '+$count további hely';
  }

  @override
  String get searchItems => 'Cikkszám, megnevezés vagy GTIN keresése';

  @override
  String get allWarehouses => 'Minden raktár';

  @override
  String get noItemsFound => 'Nincs találat';

  @override
  String lowStockCount(int count) {
    return '$count alacsony készlet';
  }

  @override
  String get locations => 'Helyek';

  @override
  String get byWarehouse => 'Raktáranként';

  @override
  String get reorderLevel => 'Újrarendelési szint';

  @override
  String get unitPrice => 'Egységár';

  @override
  String get shelfLife => 'Eltarthatóság';

  @override
  String belowReorder(String qty) {
    return 'A készlet az újrarendelési szint ($qty) alatt van.';
  }

  @override
  String get sectionPrinting => 'Nyomtatás';

  @override
  String get moduleLabelPrint => 'Címkenyomtatás';

  @override
  String get moduleLabelPrintSub => 'Cikkcímkék tétellel és lejárattal';

  @override
  String get labelPrintHint =>
      'Olvasson be cikket vagy címkét a mezők kitöltéséhez';

  @override
  String get labelData => 'Címkeadatok';

  @override
  String get labelItem => 'Cikk';

  @override
  String get labelSelectItem => 'Cikk kiválasztása';

  @override
  String get labelBatchMaster => 'Tételtörzs';

  @override
  String labelBatchMasterOf(String item) {
    return '$item tételei';
  }

  @override
  String get labelNoBatches =>
      'Ennek a cikknek nincs készleten lévő tétele. Írjon be új tételt.';

  @override
  String get labelNotBatchManaged => 'Nem tételkezelt';

  @override
  String get labelExpiryField => 'Lejárat (ÉÉHHNN)';

  @override
  String get labelExpiryInvalid => 'Érvényes dátumot adjon meg ÉÉHHNN formában';

  @override
  String get labelPickDate => 'Dátum választása';

  @override
  String labelReceivedOn(String date) {
    return 'Beérkezett: $date';
  }

  @override
  String get labelPrinter => 'Nyomtató';

  @override
  String get labelSelectPrinter => 'Nyomtató kiválasztása';

  @override
  String get labelNoPrinter => 'Nincs beállított nyomtató';

  @override
  String get labelNoPrinterHint =>
      'Adja hozzá a nyomtatót a címkenyomtatáshoz.';

  @override
  String get labelCopies => 'Példányszám';

  @override
  String get labelPreview => 'Címke előnézet';

  @override
  String get labelPreviewEmpty =>
      'Olvasson be vagy válasszon cikket a címke megtekintéséhez.';

  @override
  String labelPrintAction(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count címke nyomtatása',
      one: 'Címke nyomtatása',
    );
    return '$_temp0';
  }

  @override
  String labelPrinted(int count, String printer) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count címke',
      one: '1 címke',
    );
    return '$_temp0 elküldve: $printer';
  }

  @override
  String labelPrintFailed(String printer) {
    return '$printer nem érhető el. Ellenőrizze, hogy be van-e kapcsolva és csatlakozik-e a hálózathoz.';
  }

  @override
  String labelPrintInterrupted(String printer) {
    return 'A kapcsolat megszakadt küldés közben: $printer. Újabb nyomtatás előtt ellenőrizze, mi készült el.';
  }

  @override
  String labelLastJob(String printer, String time) {
    return 'Utolsó nyomtatás · $printer · $time';
  }

  @override
  String get labelAddPrinter => 'Nyomtató hozzáadása';

  @override
  String get labelEditPrinter => 'Nyomtató szerkesztése';

  @override
  String get labelPrinterName => 'Név';

  @override
  String get labelPrinterHost => 'IP-cím vagy gépnév';

  @override
  String get labelPrinterPort => 'Port';

  @override
  String get labelPrinterResolution => 'Felbontás';

  @override
  String get labelStock => 'Címkék a nyomtatóban';

  @override
  String get labelWidth => 'Szélesség';

  @override
  String get labelHeight => 'Magasság';

  @override
  String labelRangeError(String min, String max) {
    return '$min és $max között';
  }

  @override
  String labelPrinterReached(String address) {
    return 'Kapcsolódva: $address';
  }

  @override
  String get labelRemovePrinterTitle => 'Eltávolítja a nyomtatót?';

  @override
  String labelRemovePrinterMessage(String printer) {
    return '$printer törlődik erről az eszközről.';
  }

  @override
  String get labelIssueItemMissing => 'Először válasszon cikket.';

  @override
  String get labelIssueItemCodeTooLong => 'A cikkszám hosszabb 30 karakternél.';

  @override
  String labelIssueBatchRequired(String item) {
    return '$item tételkezelt. Adjon meg tételt.';
  }

  @override
  String get labelIssueBatchTooLong => 'A tétel hosszabb 20 karakternél.';

  @override
  String get labelIssueQtyNotPositive => '0-nál nagyobb mennyiséget adjon meg.';

  @override
  String get labelIssueQtyNotWhole =>
      'A mennyiségnek egész számnak kell lennie.';

  @override
  String get labelIssueQtyTooLarge => 'A mennyiség túl nagy a címkéhez.';

  @override
  String noticeLabelFilled(String item) {
    return 'Címkeadatok betöltve: $item';
  }

  @override
  String get noticeScanItemLabel => 'Olvasson be cikket vagy cikkcímkét';

  @override
  String get ok => 'OK';

  @override
  String get connectionOk => 'A Service Layer elérhető';

  @override
  String get connectionOkHint =>
      'Jelentkezzen be a cégadatbázis és a felhasználó ellenőrzéséhez.';

  @override
  String get connectionFailed => 'A kapcsolat sikertelen';

  @override
  String get companyDatabases => 'Cégadatbázisok';

  @override
  String get companyDatabasesHint =>
      'A bejelentkezéskor felkínált adatbázisnevek, vesszővel elválasztva';

  @override
  String get trustCertificate =>
      'A szerver saját aláírású tanúsítványának elfogadása';

  @override
  String get trustCertificateHint =>
      'Csak ehhez a szerverhez. Kapcsolja ki, ha CA által aláírt tanúsítvány van telepítve.';

  @override
  String sapUnreachable(String message) {
    return 'Az SAP Business One szerver nem érhető el. $message';
  }

  @override
  String sapLoginFailed(String message) {
    return 'Az SAP Business One elutasította a bejelentkezést: $message';
  }

  @override
  String get countNotSavedTitle =>
      'A számlálás mentése nem sikerült megfelelően';

  @override
  String get postingRejectedTitle =>
      'Az SAP Business One elutasította a könyvelést';

  @override
  String get notSavedTitle => 'Nincs elmentve az SAP-ban';

  @override
  String get notSavedMessage =>
      'Az SAP nem válaszolt, és a bizonylat nincs az SAP-ban. Ellenőrizze a kapcsolatot, majd könyvelje újra.';

  @override
  String get noAnswerTitle => 'Az SAP nem válaszolt';

  @override
  String get noAnswerMessage =>
      'Lehet, hogy az SAP elmentette, lehet, hogy nem. Maradjon ezen az oldalon, és könyvelje újra, amint a kapcsolat helyreállt: az alkalmazás előbb megnézi az SAP-ban, így semmi nem lesz kétszer elmentve.';

  @override
  String get noAnswerCheckSapMessage =>
      'Lehet, hogy az SAP elmentette ezt a bizonylatot. Nézze meg az SAP-ban, mielőtt újra könyveli.';

  @override
  String get savedBeforeTitle => 'Az utolsó könyvelés az SAP-ban van';

  @override
  String savedBeforeMessage(String document, String number) {
    return 'Az SAP nem válaszolt az utolsó könyvelésre, de elmentette: $document $number. sz. Most semmi nem lett elküldve. A sorai lekerültek a listáról, kivéve, ha újra beolvasták őket: ellenőrizze a maradékot, és csak olyan árut könyveljen, amely nincs ebben a bizonylatban.';
  }

  @override
  String scanLookupFailed(String message) {
    return 'A szkennelést nem sikerült ellenőrizni az SAP-ban. Szkennelje újra. $message';
  }

  @override
  String searchLimited(int count) {
    return 'Az első $count találat látható. Pontosítsa a keresést.';
  }

  @override
  String get loadingCacheData => 'Gyorsítótár adatainak betöltése…';

  @override
  String get cacheDataLoaded => 'Adatok betöltve a gyorsítótárból';

  @override
  String noticeScansRestored(int count, String time) {
    return '$count beolvasás visszaállítva ($time)';
  }

  @override
  String noticeScansMisfit(int count, int misfits) {
    return '$count beolvasás visszaállítva. $misfits már nem egyezik az SAP-val: ellenőrizze a megjelölt sorokat.';
  }

  @override
  String noticeScansPartInSap(int count, int saved) {
    return '$count beolvasás visszaállítva. $saved már mentve volt az SAP-ban.';
  }

  @override
  String noticeScansInSap(int saved) {
    String _temp0 = intl.Intl.pluralLogic(
      saved,
      locale: localeName,
      other: 'Mind a(z) $saved szüneteltetett beolvasás',
      one: 'A szüneteltetett beolvasás',
    );
    return '$_temp0 már mentve van az SAP-ban';
  }

  @override
  String get statusPaused => 'Szünetel';

  @override
  String pausedScans(int count) {
    return 'Szünetel · $count';
  }

  @override
  String pausedToast(int count) {
    return 'Szünetel: $count beolvasás ezen az eszközön marad';
  }

  @override
  String get statusNotOpenInSap => 'Nincs nyitva az SAP-ban';

  @override
  String pickOverLine(String qty) {
    return '$qty többlet';
  }

  @override
  String get pickBinShort => 'Kevés a tárhelyen';

  @override
  String get pickNotInBin => 'Nincs a tárhelyen';

  @override
  String get scanNotPicked => 'Több a kiszedettnél';

  @override
  String get scansGoneTitle => 'Sorok, amelyek már nincsenek a listán';

  @override
  String get scansGoneMessage =>
      'Az SAP eltávolította vagy módosította e beolvasások sorait. Nem menthetők, ezért innen törlődnek.';

  @override
  String get scansUnsureTitle => 'Benne vannak ezek a beolvasások az SAP-ban?';

  @override
  String get scansUnsureMessage =>
      'Az SAP nem válaszolt a mentéskor, és ugyanezeket a sorokat azóta módosították. Ellenőrizze a szedési listát az SAP-ban.';

  @override
  String get scansNotInSap => 'Nincsenek: megtartás';

  @override
  String get scansAreInSap => 'Benne vannak: törlés innen';

  @override
  String inSapNow(String qty, String total) {
    return 'Most az SAP-ban: $qty / $total';
  }

  @override
  String get pausedClosedMessage =>
      'Ezen a szedési listán az SAP-ban már nincs mit kiszedni: befejezték, lezárták vagy törölték, vagy módosították a vevői rendelését vagy áttárolási igényét. Ezek a beolvasások csak ezen az eszközön vannak.';

  @override
  String get openPickList => 'Lista megnyitása';

  @override
  String get deleteScans => 'Beolvasások törlése';

  @override
  String get noPausedLists => 'Nincs szüneteltetett szedési lista';

  @override
  String get noPausedListsHint =>
      'Ha elhagy egy szedési listát, a beolvasások ezen az eszközön maradnak, és itt láthatók, amíg nincsenek mentve az SAP-ban.';

  @override
  String get overPickedTitle => 'Túl sok kiszedve';

  @override
  String get overPickedMessage =>
      'A vevői rendelést vagy áttárolási igényt csökkentették, miután ezeket a cikkeket kiszedték. A szedést az SAP Business One-ban kell javítani.';

  @override
  String overPickedLine(String item, String picked, String required) {
    return '$item: $picked kiszedve, $required szükséges';
  }

  @override
  String issueOverPicked(String item, String picked, String required) {
    return '$item: az SAP-ban $picked van kiszedve, de már csak $required kell. Javítsa a szedést az SAP Business One-ban.';
  }

  @override
  String get docScansGoneTitle => 'Sorok, amelyek már nincsenek a bizonylaton';

  @override
  String get docScansUnsureMessage =>
      'Az SAP nem válaszolt a könyveléskor, és ugyanezeket a sorokat azóta módosították. Ellenőrizze a bizonylatot az SAP-ban.';

  @override
  String openInSapNow(String qty, String total) {
    return 'Most nyitott az SAP-ban: $qty / $total';
  }

  @override
  String get alreadyInSap =>
      'Az SAP ezt már korábban elmentette. Semmi nem lett újra elküldve.';

  @override
  String get pausedOrderClosedMessage =>
      'Ez a beszerzési rendelés az SAP-ban már nem nyitott: teljesen bevételezték, lezárták vagy törölték. Ezek a beolvasások csak ezen az eszközön vannak.';

  @override
  String get openOrder => 'Rendelés megnyitása';

  @override
  String get pausedTransferClosedMessage =>
      'Ezen a szedési listán az SAP-ban már nincs mit áttárolni: az árut áttárolták, vagy a listát, illetve az áttárolási igényét lezárták vagy módosították. Ezek a beolvasások csak ezen az eszközön vannak.';

  @override
  String get noPausedDocs => 'Nincs szüneteltetett bizonylat';

  @override
  String get noPausedDocsHint =>
      'Ha elhagy egy bizonylatot, a beolvasások ezen az eszközön maradnak, és itt láthatók, amíg nincsenek könyvelve az SAP-ban.';

  @override
  String get leaveScansTitle => 'Kilép mentés nélkül?';

  @override
  String leaveScansMessage(int count) {
    return '$count beolvasott sor még nincs az SAP-ban. Ha most kilép, elvesznek.';
  }

  @override
  String get leaveScans => 'Kilépés';
}

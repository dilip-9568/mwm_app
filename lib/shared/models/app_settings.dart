import 'package:flutter/material.dart';

import 'label_printing.dart';

enum ScannerType { keyboardWedge, honeywell }

/// Device configuration. Only non-sensitive values – no passwords.
@immutable
class AppSettings {
  const AppSettings({
    this.configured = false,
    this.serverHost = '103.30.154.175',
    this.serviceUrl = 'https://103.30.154.175:50000/b1s/v1',
    this.sapServer = 'SAP Business One Service Layer',
    this.companyDbs = const ['SBODEMO'],
    this.trustServerCertificate = true,
    this.languageCode = 'en',
    this.themeMode = ThemeMode.system,
    this.scannerType = ScannerType.keyboardWedge,
    this.audibleFeedback = true,
    this.hapticFeedback = true,
    this.barcodePrefix = '',
    this.barcodeSuffix = '',
    this.fnc1Replacement = '',
    this.rememberedUser,
    this.rememberedCompany,
    this.labelPrinters = const [],
    this.labelPrinterId,
  });

  final bool configured;
  final String serverHost;
  final String serviceUrl;
  final String sapServer;

  /// Company databases offered at login (Service Layer cannot list them).
  final List<String> companyDbs;

  /// Accept the self-signed certificate Service Layer is installed with,
  /// for the configured host only. Turn off once a CA-signed certificate
  /// is in place.
  final bool trustServerCertificate;
  final String languageCode;
  final ThemeMode themeMode;
  final ScannerType scannerType;
  final bool audibleFeedback;
  final bool hapticFeedback;
  final String barcodePrefix;
  final String barcodeSuffix;

  /// Character(s) the scanner sends instead of the GS1 FNC1 / GS separator.
  final String fnc1Replacement;
  final String? rememberedUser;
  final String? rememberedCompany;

  /// Label printers set up on this device.
  final List<LabelPrinter> labelPrinters;

  /// Last printer used for labels on this device.
  final String? labelPrinterId;

  AppSettings copyWith({
    bool? configured,
    String? serverHost,
    String? serviceUrl,
    String? sapServer,
    List<String>? companyDbs,
    bool? trustServerCertificate,
    String? languageCode,
    ThemeMode? themeMode,
    ScannerType? scannerType,
    bool? audibleFeedback,
    bool? hapticFeedback,
    String? barcodePrefix,
    String? barcodeSuffix,
    String? fnc1Replacement,
    String? rememberedUser,
    String? rememberedCompany,
    List<LabelPrinter>? labelPrinters,
    String? labelPrinterId,
    bool clearRemembered = false,
  }) =>
      AppSettings(
        configured: configured ?? this.configured,
        serverHost: serverHost ?? this.serverHost,
        serviceUrl: serviceUrl ?? this.serviceUrl,
        sapServer: sapServer ?? this.sapServer,
        companyDbs: companyDbs ?? this.companyDbs,
        trustServerCertificate: trustServerCertificate ?? this.trustServerCertificate,
        languageCode: languageCode ?? this.languageCode,
        themeMode: themeMode ?? this.themeMode,
        scannerType: scannerType ?? this.scannerType,
        audibleFeedback: audibleFeedback ?? this.audibleFeedback,
        hapticFeedback: hapticFeedback ?? this.hapticFeedback,
        barcodePrefix: barcodePrefix ?? this.barcodePrefix,
        barcodeSuffix: barcodeSuffix ?? this.barcodeSuffix,
        fnc1Replacement: fnc1Replacement ?? this.fnc1Replacement,
        rememberedUser: clearRemembered ? null : (rememberedUser ?? this.rememberedUser),
        rememberedCompany: clearRemembered ? null : (rememberedCompany ?? this.rememberedCompany),
        labelPrinters: labelPrinters ?? this.labelPrinters,
        labelPrinterId: labelPrinterId ?? this.labelPrinterId,
      );

  Map<String, Object?> toJson() => {
        'configured': configured,
        'serverHost': serverHost,
        'serviceUrl': serviceUrl,
        'sapServer': sapServer,
        'companyDbs': companyDbs,
        'trustServerCertificate': trustServerCertificate,
        'languageCode': languageCode,
        'themeMode': themeMode.name,
        'scannerType': scannerType.name,
        'audibleFeedback': audibleFeedback,
        'hapticFeedback': hapticFeedback,
        'barcodePrefix': barcodePrefix,
        'barcodeSuffix': barcodeSuffix,
        'fnc1Replacement': fnc1Replacement,
        'rememberedUser': rememberedUser,
        'rememberedCompany': rememberedCompany,
        'labelPrinters': [for (final p in labelPrinters) p.toJson()],
        'labelPrinterId': labelPrinterId,
      };

  factory AppSettings.fromJson(Map<String, Object?> j) {
    const d = AppSettings();
    // Settings saved before the Service Layer switch pointed at the retired
    // CIT_EWS demo service; fall back to the Service Layer defaults.
    if ('${j['serviceUrl']}'.contains('CIT_EWS')) {
      j = {...j}..remove('serviceUrl')..remove('serverHost')..remove('sapServer');
    }
    // SBODEMOGB was the default before the client's SBODEMO company; a list
    // that was never edited moves to the new default.
    if (j['companyDbs'] case [final only] when only == 'SBODEMOGB') {
      j = {...j}..remove('companyDbs');
    }
    T pick<T>(String k, T fallback) => j[k] is T ? j[k] as T : fallback;
    return AppSettings(
      configured: pick('configured', d.configured),
      serverHost: pick('serverHost', d.serverHost),
      serviceUrl: pick('serviceUrl', d.serviceUrl),
      sapServer: pick('sapServer', d.sapServer),
      companyDbs: j['companyDbs'] is List ? [for (final c in j['companyDbs']! as List) '$c'] : d.companyDbs,
      trustServerCertificate: pick('trustServerCertificate', d.trustServerCertificate),
      languageCode: pick('languageCode', d.languageCode),
      themeMode: ThemeMode.values.asNameMap()[j['themeMode']] ?? d.themeMode,
      scannerType: ScannerType.values.asNameMap()[j['scannerType']] ?? d.scannerType,
      audibleFeedback: pick('audibleFeedback', d.audibleFeedback),
      hapticFeedback: pick('hapticFeedback', d.hapticFeedback),
      barcodePrefix: pick('barcodePrefix', d.barcodePrefix),
      barcodeSuffix: pick('barcodeSuffix', d.barcodeSuffix),
      fnc1Replacement: pick('fnc1Replacement', d.fnc1Replacement),
      rememberedUser: j['rememberedUser'] as String?,
      rememberedCompany: j['rememberedCompany'] as String?,
      labelPrinters: j['labelPrinters'] is List
          ? [for (final p in j['labelPrinters']! as List) ?LabelPrinter.fromJson(p)]
          : d.labelPrinters,
      labelPrinterId: j['labelPrinterId'] as String?,
    );
  }
}

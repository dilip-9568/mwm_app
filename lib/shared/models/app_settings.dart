import 'package:flutter/material.dart';

enum ScannerType { simulated, keyboardWedge, honeywell, zebra }

/// Device configuration. Only non-sensitive values – no passwords.
@immutable
class AppSettings {
  const AppSettings({
    this.configured = false,
    this.serverHost = 'cit-ews.demo.local',
    this.serviceUrl = 'https://cit-ews.demo.local/CIT_EWS/Service.svc',
    this.sapServer = 'SAPB1-HANA-PROD',
    this.languageCode = 'en',
    this.themeMode = ThemeMode.system,
    this.scannerType = ScannerType.simulated,
    this.audibleFeedback = true,
    this.hapticFeedback = true,
    this.barcodePrefix = '',
    this.barcodeSuffix = '',
    this.fnc1Replacement = '',
    this.rememberedUser,
    this.rememberedCompany,
    this.labelPrinterId,
  });

  final bool configured;
  final String serverHost;
  final String serviceUrl;
  final String sapServer;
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

  /// Last printer used for labels on this device.
  final String? labelPrinterId;

  AppSettings copyWith({
    bool? configured,
    String? serverHost,
    String? serviceUrl,
    String? sapServer,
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
    String? labelPrinterId,
    bool clearRemembered = false,
  }) =>
      AppSettings(
        configured: configured ?? this.configured,
        serverHost: serverHost ?? this.serverHost,
        serviceUrl: serviceUrl ?? this.serviceUrl,
        sapServer: sapServer ?? this.sapServer,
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
        labelPrinterId: labelPrinterId ?? this.labelPrinterId,
      );

  Map<String, Object?> toJson() => {
        'configured': configured,
        'serverHost': serverHost,
        'serviceUrl': serviceUrl,
        'sapServer': sapServer,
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
        'labelPrinterId': labelPrinterId,
      };

  factory AppSettings.fromJson(Map<String, Object?> j) {
    const d = AppSettings();
    T pick<T>(String k, T fallback) => j[k] is T ? j[k] as T : fallback;
    return AppSettings(
      configured: pick('configured', d.configured),
      serverHost: pick('serverHost', d.serverHost),
      serviceUrl: pick('serviceUrl', d.serviceUrl),
      sapServer: pick('sapServer', d.sapServer),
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
      labelPrinterId: j['labelPrinterId'] as String?,
    );
  }
}
